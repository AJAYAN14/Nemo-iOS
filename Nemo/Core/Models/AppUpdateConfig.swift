import Foundation

/// 应用版本更新配置模型
public struct AppUpdateConfig: Codable, Equatable, Identifiable, Sendable {
    public var id: Int { versionCode }
    public let versionCode: Int
    public let versionName: String
    public let updateLog: String
    public let downloadUrl: String
    public let isForce: Bool
    public let canClose: Bool

    enum CodingKeys: String, CodingKey {
        case versionCode = "version_code"
        case versionName = "version_name"
        case updateLog = "update_log"
        case downloadUrl = "download_url"
        case isForce = "is_force"
        case canClose = "can_close"
    }

    public init(
        versionCode: Int,
        versionName: String,
        updateLog: String,
        downloadUrl: String,
        isForce: Bool = false,
        canClose: Bool = true
    ) {
        self.versionCode = versionCode
        self.versionName = versionName
        self.updateLog = updateLog
        self.downloadUrl = downloadUrl
        self.isForce = isForce
        self.canClose = canClose
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        versionCode = try container.decode(Int.self, forKey: .versionCode)
        versionName = try container.decode(String.self, forKey: .versionName)
        updateLog = try container.decodeIfPresent(String.self, forKey: .updateLog) ?? ""
        downloadUrl = try container.decodeIfPresent(String.self, forKey: .downloadUrl) ?? ""
        isForce = try container.decodeIfPresent(Bool.self, forKey: .isForce) ?? false
        canClose = try container.decodeIfPresent(Bool.self, forKey: .canClose) ?? true
    }

    /// 是否为强制不可关闭更新
    public var isMandatory: Bool {
        isForce || !canClose
    }

    /// 清洗后的更新日志行列表
    public var parsedLogLines: [String] {
        let normalized = updateLog
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\r\n", with: "\n")
        return normalized
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { line in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                return String(trimmed.drop(while: { $0 == "-" || $0 == "*" || $0 == "•" || $0 == " " }))
            }
            .filter { !$0.isEmpty }
    }
}

/// 本地应用版本元信息
public struct AppVersionInfo: Equatable, Sendable {
    public let versionName: String
    public let versionCode: Int

    public init(versionName: String, versionCode: Int) {
        self.versionName = versionName
        self.versionCode = versionCode
    }

    /// 从主程序包读取当前版本名称与构建号
    public nonisolated static func current(bundle: Bundle = .main) -> AppVersionInfo {
        let rawName = bundle.infoDictionary?["CFBundleShortVersionString"] as? String
        let versionName = (rawName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? rawName!
            : "1.0"
        let rawCode = bundle.infoDictionary?["CFBundleVersion"] as? String
        let versionCode = rawCode.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 1
        return AppVersionInfo(versionName: versionName, versionCode: versionCode)
    }
}
