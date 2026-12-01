import Foundation
import Network

/// 云端备份服务错误类型
public enum CloudBackupError: LocalizedError, Sendable {
    case notLoggedIn
    case dictionaryNotReady
    case fileTooLarge(Int)
    case invalidResponse
    case httpError(Int, String)

    public var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            return "请先登录账号"
        case .dictionaryNotReady:
            return "基础词库尚未准备就绪，请等待词库下载完成后再进行恢复"
        case .fileTooLarge(let megabytes):
            return "备份文件异常过大 (\(megabytes)MB)，已拒绝操作"
        case .invalidResponse:
            return "服务器返回了无效响应"
        case .httpError(let statusCode, let message):
            return message.isEmpty ? "网络请求失败 (\(statusCode))" : message
        }
    }
}

/// 网络可达性轻量监视器
private final class NetworkAvailabilityMonitor: @unchecked Sendable {
    static let shared = NetworkAvailabilityMonitor()

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.jian.nemo.network.monitor")
    private let lock = NSLock()
    private var currentSatisfied: Bool = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.lock.withLock {
                self?.currentSatisfied = (path.status == .satisfied)
            }
        }
        monitor.start(queue: queue)
    }

    var isConnected: Bool {
        lock.withLock { currentSatisfied }
    }
}

/// Supabase Storage 列表接口返回单条结构
private struct StorageListItem: Decodable {
    let name: String?
    let metadata: StorageObjectMetadata?
}

private struct StorageObjectMetadata: Decodable {
    let size: Int64?

    enum CodingKeys: String, CodingKey {
        case size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let intVal = try? container.decodeIfPresent(Int64.self, forKey: .size) {
            self.size = intVal
        } else if let strVal = try? container.decodeIfPresent(String.self, forKey: .size),
                  let parsed = Int64(strVal) {
            self.size = parsed
        } else {
            self.size = nil
        }
    }
}

/// 云端备份管理器
///
/// 负责与 Supabase Storage (`backups` 存储桶) 交互，实现备份上传、历史列表拉取、鉴权下载、Dry-Run 预览与自动备份调度。
public actor CloudBackupManager {
    public static let shared = CloudBackupManager()

    private let storageEndpoint = "https://ccggidebxekvqbpjktxl.supabase.co/storage/v1"
    private let apiKey = "sb_publishable_c6vmYxJAeY8mqXvitlb3Pw_WkrzsRqg"
    private let bucketName = "backups"
    private let requestTimeout: TimeInterval = 30
    private let maxDownloadSizeBytes = 50 * 1024 * 1024
    private static let lastAutoBackupKey = "cloud_backup_last_auto_time_ms"

    private let session: URLSession
    private let authStorage: AuthLocalStorage
    private let authService: SupabaseAuthService
    private let exportManager: DataExportManager
    private let dictionarySyncManager: DictionarySyncManager

    public init(
        session: URLSession = .shared,
        authStorage: AuthLocalStorage = .shared,
        authService: SupabaseAuthService = .shared,
        exportManager: DataExportManager = .shared,
        dictionarySyncManager: DictionarySyncManager = .shared
    ) {
        self.session = session
        self.authStorage = authStorage
        self.authService = authService
        self.exportManager = exportManager
        self.dictionarySyncManager = dictionarySyncManager
    }

    // MARK: - 凭证解析

    private func requireValidSession(forceRefresh: Bool = false) async throws -> AuthSession {
        guard let saved = await authStorage.loadSession() else {
            throw CloudBackupError.notLoggedIn
        }
        if forceRefresh || saved.isExpired {
            return try await authService.refreshToken(saved.refreshToken)
        }
        return saved
    }

    private func performAuthenticatedRequest(
        _ buildRequest: @Sendable (AuthSession) throws -> URLRequest
    ) async throws -> (Data, HTTPURLResponse) {
        var authSession = try await requireValidSession(forceRefresh: false)
        var request = try buildRequest(authSession)
        var (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw CloudBackupError.invalidResponse
        }

        if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
            authSession = try await requireValidSession(forceRefresh: true)
            request = try buildRequest(authSession)
            (data, response) = try await session.data(for: request)
            guard let retried = response as? HTTPURLResponse else {
                throw CloudBackupError.invalidResponse
            }
            return (data, retried)
        }

        return (data, httpResponse)
    }

    // MARK: - 核心云端备份与恢复 API

    /// 上传压缩备份至云端
    @discardableResult
    public func uploadBackup() async throws -> String {
        let authSession = try await requireValidSession(forceRefresh: false)
        let userId = authSession.user.id
        let epochSeconds = Int64(Date().timeIntervalSince1970)
        let fileName = "backup_\(epochSeconds).json.gz"
        let payloadData = try await exportManager.exportDataBytes(userId: userId, isCompressed: true)

        guard let url = URL(string: "\(storageEndpoint)/object/\(bucketName)/\(userId)/\(fileName)") else {
            throw URLError(.badURL)
        }

        let (data, httpResponse) = try await performAuthenticatedRequest { session in
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue(self.apiKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.setValue("true", forHTTPHeaderField: "x-upsert")
            request.timeoutInterval = self.requestTimeout
            request.httpBody = payloadData
            return request
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = parseErrorMessage(from: data) ?? "上传备份失败"
            throw CloudBackupError.httpError(httpResponse.statusCode, message)
        }

        return fileName
    }

    /// 列出云端所有备份（按创建时间倒序排列）
    public func listBackups() async throws -> [BackupInfo] {
        let authSession = try await requireValidSession(forceRefresh: false)
        let userId = authSession.user.id

        guard let url = URL(string: "\(storageEndpoint)/object/list/\(bucketName)") else {
            throw URLError(.badURL)
        }

        let bodyPayload: [String: Any] = [
            "prefix": "\(userId)/",
            "limit": 100,
            "offset": 0,
            "sortBy": [
                "column": "name",
                "order": "desc"
            ]
        ]
        let bodyData = try JSONSerialization.data(withJSONObject: bodyPayload)

        let (data, httpResponse) = try await performAuthenticatedRequest { session in
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue(self.apiKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = self.requestTimeout
            request.httpBody = bodyData
            return request
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = parseErrorMessage(from: data) ?? "获取备份列表失败"
            throw CloudBackupError.httpError(httpResponse.statusCode, message)
        }

        let items = try JSONDecoder().decode([StorageListItem].self, from: data)
        let backups: [BackupInfo] = items.compactMap { item in
            guard let name = item.name,
                  name.hasPrefix("backup_"),
                  name.hasSuffix(".json.gz") else {
                return nil
            }
            let rawTs = name
                .replacingOccurrences(of: "backup_", with: "")
                .replacingOccurrences(of: ".json.gz", with: "")
            let createdAtMillis = (Int64(rawTs) ?? 0) * 1000
            return BackupInfo(
                fileName: name,
                sizeBytes: item.metadata?.size ?? 0,
                createdAtMillis: createdAtMillis
            )
        }

        return backups.sorted { $0.createdAtMillis > $1.createdAtMillis }
    }

    /// 仅从云端下载备份内容，不执行导入
    public func downloadBackup(fileName: String) async throws -> String {
        let authSession = try await requireValidSession(forceRefresh: false)
        let userId = authSession.user.id

        guard let encodedName = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(storageEndpoint)/object/authenticated/\(bucketName)/\(userId)/\(encodedName)") else {
            throw URLError(.badURL)
        }

        let (data, httpResponse) = try await performAuthenticatedRequest { session in
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue(self.apiKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = self.requestTimeout
            return request
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = parseErrorMessage(from: data) ?? "下载备份失败"
            throw CloudBackupError.httpError(httpResponse.statusCode, message)
        }

        if data.count > maxDownloadSizeBytes {
            throw CloudBackupError.fileTooLarge(data.count / 1024 / 1024)
        }

        guard let content = String(data: data, encoding: .utf8) else {
            throw BackupCompressionError.invalidUtf8Encoding
        }
        return content
    }

    /// 预览云端备份恢复（Dry-Run 模式）
    public func previewRestore(fileName: String, strategy: ImportStrategy) async throws -> (preview: ImportPreview, content: String) {
        let content = try await downloadBackup(fileName: fileName)
        let preview = try await exportManager.previewImport(content, strategy: strategy)
        return (preview, content)
    }

    /// 执行已下载备份内容的恢复
    public func executeRestore(content: String, strategy: ImportStrategy) async throws -> String {
        let isReady = await dictionarySyncManager.isDictionaryReady()
        guard isReady else {
            throw CloudBackupError.dictionaryNotReady
        }
        let result = await exportManager.importData(content, strategy: strategy)
        if !result.success {
            throw CloudBackupError.httpError(0, result.message)
        }
        return result.message
    }

    /// 直接下载并恢复指定云端备份
    public func downloadAndRestore(fileName: String, strategy: ImportStrategy) async throws -> String {
        let content = try await downloadBackup(fileName: fileName)
        return try await executeRestore(content: content, strategy: strategy)
    }

    // MARK: - 自动备份调度

    /// 学习/复习完成时触发即时自动备份（无 2 小时防抖限制）
    public func performImmediateAutoBackup() async {
        guard NetworkAvailabilityMonitor.shared.isConnected else { return }
        guard await authStorage.loadSession() != nil else { return }

        do {
            try await uploadBackup()
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            UserDefaults.standard.set(Double(nowMs), forKey: Self.lastAutoBackupKey)
        } catch {
            // 自动备份失败静默忽略，不影响前台学习体验
        }
    }

    /// 前台激活保底自动备份（距上次自动备份不足 intervalHours 小时则跳过）
    public func tryAutoBackup(intervalHours: Int = 2) async {
        let lastMs = Int64(UserDefaults.standard.double(forKey: Self.lastAutoBackupKey))
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let intervalMs = Int64(intervalHours) * 60 * 60 * 1000

        guard nowMs - lastMs >= intervalMs else { return }
        guard NetworkAvailabilityMonitor.shared.isConnected else { return }
        guard await authStorage.loadSession() != nil else { return }

        do {
            try await uploadBackup()
            UserDefaults.standard.set(Double(nowMs), forKey: Self.lastAutoBackupKey)
        } catch {
            // 保底自动备份失败静默忽略
        }
    }

    /// 清除自动备份防抖时间锚点（退出登录或切换账号时调用）
    public func clearAutoBackupTimestamp() {
        UserDefaults.standard.removeObject(forKey: Self.lastAutoBackupKey)
    }

    // MARK: - 错误体解析

    private func parseErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let msg = json["message"] as? String, !msg.isEmpty { return msg }
        if let error = json["error"] as? String, !error.isEmpty { return error }
        if let msg = json["msg"] as? String, !msg.isEmpty { return msg }
        return nil
    }
}
