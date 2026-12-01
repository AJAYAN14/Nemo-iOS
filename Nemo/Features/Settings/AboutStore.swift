import Foundation
import Observation

/// 关于界面状态管理中枢
@MainActor
@Observable
public final class AboutStore {
    public var isLoadingLog: Bool = true
    public var updateConfig: AppUpdateConfig? = nil
    public var errorMessage: String? = nil
    public var isChangelogExpanded: Bool = true

    public let versionInfo: AppVersionInfo

    private let configService: AppConfigService

    public init(
        configService: AppConfigService = .shared,
        versionInfo: AppVersionInfo = AppVersionInfo.current()
    ) {
        self.configService = configService
        self.versionInfo = versionInfo
    }

    public var versionName: String {
        versionInfo.versionName
    }

    public var versionCode: Int {
        versionInfo.versionCode
    }

    public var logLines: [String] {
        updateConfig?.parsedLogLines ?? []
    }

    /// 页面初次加载：优先命中本地有效缓存，未命中时请求云端更新日志
    public func loadInitialData() async {
        if let cached = await configService.getCachedUpdateConfig() {
            isLoadingLog = false
            updateConfig = cached
            errorMessage = nil
            return
        }
        await fetchUpdateLog(forceRefresh: false)
    }

    /// 拉取云端更新日志
    public func fetchUpdateLog(forceRefresh: Bool = false) async {
        isLoadingLog = true
        errorMessage = nil
        do {
            let config = try await configService.getUpdateConfig(forceRefresh: forceRefresh)
            isLoadingLog = false
            updateConfig = config
            errorMessage = (config == nil) ? "暂无云端更新日志" : nil
        } catch {
            isLoadingLog = false
            let msg = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            errorMessage = msg.isEmpty ? "获取更新日志失败" : msg
        }
    }
}
