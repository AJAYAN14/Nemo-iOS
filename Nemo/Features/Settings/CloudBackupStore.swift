import SwiftUI
import Foundation

/// 云端备份与恢复、本地导入/导出业务状态中枢
@MainActor
@Observable
public final class CloudBackupStore {
    public static let shared = CloudBackupStore()

    public var isCloudSyncing: Bool = false
    public var isRestoring: Bool = false
    public var restoringStatusText: String = ""
    public var isLocalTransferring: Bool = false
    public var isResettingProgress: Bool = false
    public var cloudBackupList: [BackupInfo] = []

    public var pendingRestoreFileName: String? = nil
    public var pendingRestoreContent: String? = nil
    public var restorePreview: ImportPreview? = nil
    public var restoreSuccessMessage: String? = nil

    public var isDictionaryReady: Bool = true
    public var isDictionarySyncing: Bool = false

    public var toastMessage: String? = nil
    public var toastStyle: NemoToastStyle = .info

    public var isBusy: Bool {
        isCloudSyncing || isRestoring
    }

    private var lastSuccessfulBackupTimeMs: Int64 = 0
    private let backupDebounceIntervalMs: Int64 = 60_000
    private var toastTask: Task<Void, Never>? = nil

    public init() {}

    // MARK: - 状态刷新

    public func refreshDictionaryStatus() async {
        let syncManager = DictionarySyncManager.shared
        let startupManager = AppStartupManager.shared
        self.isDictionarySyncing = syncManager.isSyncing || startupManager.isStartupSyncing
        let ready = await syncManager.isDictionaryReady()
        self.isDictionaryReady = ready && !self.isDictionarySyncing
    }

    // MARK: - 云端备份与列表拉取

    public func backupToCloud() async {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        if nowMs - lastSuccessfulBackupTimeMs < backupDebounceIntervalMs {
            showToast("备份过于频繁，请稍后再试", style: .warning)
            return
        }

        guard !isBusy else { return }
        isCloudSyncing = true

        do {
            _ = try await CloudBackupManager.shared.uploadBackup()
            lastSuccessfulBackupTimeMs = Int64(Date().timeIntervalSince1970 * 1000)
            showToast("已成功备份到云端", style: .success)
            isCloudSyncing = false
            await loadCloudBackups(showRefreshToast: false)
        } catch {
            isCloudSyncing = false
            showToast("备份失败: \(error.localizedDescription)", style: .error)
        }
    }

    public func loadCloudBackups(showRefreshToast: Bool = true) async {
        guard !isBusy else { return }
        isCloudSyncing = true
        await refreshDictionaryStatus()

        do {
            let backups = try await CloudBackupManager.shared.listBackups()
            self.cloudBackupList = backups
            isCloudSyncing = false
            if showRefreshToast {
                showToast("备份列表已刷新", style: .success)
            }
        } catch {
            isCloudSyncing = false
            showToast("获取备份列表失败: \(error.localizedDescription)", style: .error)
        }
    }

    // MARK: - 三段式恢复流程

    public func selectRestoreFile(_ fileName: String) async {
        guard !isBusy else { return }
        await refreshDictionaryStatus()
        guard isDictionaryReady else {
            showToast("基础词库尚未准备就绪，请稍候再试", style: .warning)
            return
        }
        pendingRestoreFileName = fileName
    }

    public func cancelRestoreStrategy() {
        pendingRestoreFileName = nil
    }

    public func previewRestore(fileName: String, strategy: ImportStrategy) async {
        guard !isBusy else { return }
        pendingRestoreFileName = nil
        isCloudSyncing = true
        isRestoring = true
        restoringStatusText = "正在下载并解析备份..."

        do {
            let (preview, content) = try await CloudBackupManager.shared.previewRestore(
                fileName: fileName,
                strategy: strategy
            )
            self.pendingRestoreContent = content
            self.restorePreview = preview
            self.isCloudSyncing = false
            self.isRestoring = false
            self.restoringStatusText = ""
        } catch {
            self.isCloudSyncing = false
            self.isRestoring = false
            self.restoringStatusText = ""
            self.pendingRestoreFileName = nil
            self.pendingRestoreContent = nil
            showToast("解析预览失败: \(error.localizedDescription)", style: .error)
        }
    }

    public func confirmRestore() async {
        guard !isBusy,
              let content = pendingRestoreContent,
              let preview = restorePreview else {
            return
        }

        await refreshDictionaryStatus()
        guard isDictionaryReady else {
            showToast("基础词库尚未准备就绪，请稍候再试", style: .warning)
            return
        }

        restorePreview = nil
        isCloudSyncing = true
        isRestoring = true
        restoringStatusText = "正在恢复学习档案..."

        do {
            let message = try await CloudBackupManager.shared.executeRestore(
                content: content,
                strategy: preview.strategy
            )
            let isSuccess = !message.contains("失败") && !message.contains("异常")
            if isSuccess && message.contains("导入成功") {
                self.restoreSuccessMessage = message
            } else {
                showToast(message, style: isSuccess ? .success : .error)
            }
        } catch {
            showToast("恢复失败: \(error.localizedDescription)", style: .error)
        }

        isCloudSyncing = false
        isRestoring = false
        restoringStatusText = ""
        pendingRestoreFileName = nil
        pendingRestoreContent = nil
    }

    public func cancelRestorePreview() {
        restorePreview = nil
        pendingRestoreContent = nil
        pendingRestoreFileName = nil
    }

    public func clearRestoreSuccess() {
        restoreSuccessMessage = nil
    }

    // MARK: - 本地导出与导入

    public func prepareLocalExport(isCompressed: Bool) async -> Data? {
        guard !isLocalTransferring else { return nil }
        isLocalTransferring = true
        defer { isLocalTransferring = false }

        do {
            let userId = (await AuthLocalStorage.shared.loadSession()?.user.id) ?? "default_user"
            return try await DataExportManager.shared.exportDataBytes(userId: userId, isCompressed: isCompressed)
        } catch {
            showToast("导出失败: \(error.localizedDescription)", style: .error)
            return nil
        }
    }

    public func handleLocalExportCompletion(_ result: Result<URL, Error>) {
        switch result {
        case .success:
            showToast("数据导出成功", style: .success)
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                return
            }
            showToast("导出失败: \(error.localizedDescription)", style: .error)
        }
    }

    public func importLocalBackup(from url: URL) async {
        guard !isLocalTransferring else { return }
        isLocalTransferring = true
        defer { isLocalTransferring = false }

        await refreshDictionaryStatus()
        guard isDictionaryReady else {
            showToast("基础词库尚未准备就绪，请等待词库下载完成后再导入", style: .warning)
            return
        }

        let hasSecurityScope = url.startAccessingSecurityScopedResource()
        defer {
            if hasSecurityScope {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let data = try Data(contentsOf: url)
            let result = await DataExportManager.shared.importData(fromFileData: data, strategy: .merge)
            showToast(result.message, style: result.success ? .success : .error)
        } catch {
            showToast("导入异常: \(error.localizedDescription)", style: .error)
        }
    }

    // MARK: - 重置学习数据

    public func resetLearningData() async {
        guard !isResettingProgress else { return }
        isResettingProgress = true
        defer { isResettingProgress = false }

        do {
            try await LearningLocalStorage.shared.clearAllData()
            await BackupSupplementalStorage.shared.clearAll()
            NotificationCenter.default.post(name: Notification.Name("NemoLearningSessionDidFinish"), object: nil)
            NotificationCenter.default.post(name: Notification.Name("NemoBackupDidRestore"), object: nil)
            showToast("学习数据已重置", style: .success)
        } catch {
            showToast("重置失败: \(error.localizedDescription)", style: .error)
        }
    }

    // MARK: - Toast 管理

    public func showToast(_ message: String, style: NemoToastStyle) {
        toastTask?.cancel()
        toastStyle = style
        toastMessage = message
        let durationNs: UInt64 = message.contains("\n") ? 3_500_000_000 : 2_400_000_000
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: durationNs)
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    public func clearToast() {
        toastTask?.cancel()
        toastMessage = nil
    }

    /// 退出登录或销毁账号时彻底重置内存态，避免跨账号状态串扰
    public func clearSessionState() {
        cloudBackupList = []
        pendingRestoreFileName = nil
        pendingRestoreContent = nil
        restorePreview = nil
        restoreSuccessMessage = nil
        lastSuccessfulBackupTimeMs = 0
        isCloudSyncing = false
        isRestoring = false
        restoringStatusText = ""
        clearToast()
    }
}
