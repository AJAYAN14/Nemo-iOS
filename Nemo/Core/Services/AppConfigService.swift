import Foundation

/// 应用版本配置与更新日志缓存服务
public actor AppConfigService {
    public static let shared = AppConfigService()

    private static let cachedConfigJsonKey = "cached_update_config_json"
    private static let cachedForVersionCodeKey = "cached_for_version_code"

    private let endpoint = "https://ccggidebxekvqbpjktxl.supabase.co/rest/v1/app_config"
    private let apiKey = "sb_publishable_c6vmYxJAeY8mqXvitlb3Pw_WkrzsRqg"
    private let session: URLSession
    private let defaults: UserDefaults

    private var memoryCache: AppUpdateConfig?

    public init(session: URLSession = .shared, defaults: UserDefaults = .standard) {
        self.session = session
        self.defaults = defaults
    }

    /// 获取本地有效缓存的更新配置
    public func getCachedUpdateConfig() -> AppUpdateConfig? {
        if let memoryCache {
            return memoryCache
        }
        guard let cached = loadValidDiskCache() else {
            return nil
        }
        memoryCache = cached
        return cached
    }

    /// 获取应用最新更新配置，支持强制刷新云端数据
    public func getUpdateConfig(forceRefresh: Bool = false) async throws -> AppUpdateConfig? {
        if !forceRefresh, let memoryCache {
            return memoryCache
        }

        guard let url = URL(string: "\(endpoint)?select=*&order=version_code.desc&limit=1") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let configs = try JSONDecoder().decode([AppUpdateConfig].self, from: data)
        let latest = configs.first
        if let latest {
            memoryCache = latest
            saveDiskCache(latest)
        }
        return latest
    }

    private func saveDiskCache(_ config: AppUpdateConfig) {
        guard let data = try? JSONEncoder().encode(config),
              let jsonString = String(data: data, encoding: .utf8) else {
            return
        }
        let currentCode = AppVersionInfo.current().versionCode
        defaults.set(jsonString, forKey: Self.cachedConfigJsonKey)
        defaults.set(currentCode, forKey: Self.cachedForVersionCodeKey)
    }

    private func loadValidDiskCache() -> AppUpdateConfig? {
        guard let raw = defaults.string(forKey: Self.cachedConfigJsonKey),
              let data = raw.data(using: .utf8),
              let cached = try? JSONDecoder().decode(AppUpdateConfig.self, from: data) else {
            return nil
        }
        let currentCode = AppVersionInfo.current().versionCode
        let cachedForVersion = defaults.object(forKey: Self.cachedForVersionCodeKey) as? Int ?? -1
        if cachedForVersion == currentCode || cached.versionCode >= currentCode {
            return cached
        }
        return nil
    }
}
