import Foundation

/// 远程应用公告模型
public struct AppNotification: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let body: String
    public let active: Bool

    public init(id: String, title: String, body: String, active: Bool = true) {
        self.id = id
        self.title = title
        self.body = body
        self.active = active
    }
}

/// Supabase 远程通知拉取与本地已读管理服务
public actor SupabaseNotificationService {
    public static let shared = SupabaseNotificationService()

    private let endpoint = "https://ccggidebxekvqbpjktxl.supabase.co/rest/v1/notifications"
    private let apiKey = "sb_publishable_c6vmYxJAeY8mqXvitlb3Pw_WkrzsRqg"
    private let dismissedIdsKey = "dismissed_notification_ids"
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// 获取第一条尚未被用户确认关闭的有效公告
    public func fetchActiveNotification() async -> AppNotification? {
        guard let url = URL(string: "\(endpoint)?select=*&active=eq.true") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 12

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                return nil
            }
            let notifications = try JSONDecoder().decode([AppNotification].self, from: data)
            let dismissed = dismissedIds()
            return notifications.first { !dismissed.contains($0.id) }
        } catch {
            return nil
        }
    }

    /// 标记指定公告为已读
    public func dismiss(id: String) {
        var ids = dismissedIds()
        ids.insert(id)
        UserDefaults.standard.set(Array(ids), forKey: dismissedIdsKey)
    }

    private func dismissedIds() -> Set<String> {
        let saved = UserDefaults.standard.stringArray(forKey: dismissedIdsKey) ?? []
        return Set(saved)
    }
}
