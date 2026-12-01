import Foundation

/// 内容报错网络提交错误枚举
public enum ContentReportError: LocalizedError, Sendable {
    case duplicateReport
    case networkError
    case serverError(String)

    public var errorDescription: String? {
        switch self {
        case .duplicateReport:
            return "您已反馈过该条目，感谢您的热心帮助"
        case .networkError:
            return "网络连接异常，请检查网络后重试"
        case .serverError(let detail):
            return "提交反馈失败: \(detail)"
        }
    }
}

/// Supabase 内容纠错报告提交服务
public actor SupabaseContentReportService {
    public static let shared = SupabaseContentReportService()

    private let endpoint = "https://ccggidebxekvqbpjktxl.supabase.co/rest/v1/content_reports"
    private let apiKey = "sb_publishable_c6vmYxJAeY8mqXvitlb3Pw_WkrzsRqg"
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    private struct ContentReportPayload: Encodable {
        let item_id: Int
        let item_type: String
        let user_id: String?
        let status: String
        let error_type: String
        let description: String?
    }

    /// 向 Supabase 提交或更新单条内容报错记录
    public func submitReport(
        itemId: Int,
        itemType: String,
        errorType: String,
        description: String?
    ) async throws {
        guard let url = URL(string: endpoint) else {
            throw ContentReportError.serverError("无效的接口地址")
        }

        let authSession = await AuthLocalStorage.shared.loadSession()
        let payload = ContentReportPayload(
            item_id: itemId,
            item_type: itemType,
            user_id: authSession?.user.id,
            status: "pending",
            error_type: errorType,
            description: description?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? description : nil
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(authSession?.accessToken ?? apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        request.timeoutInterval = 15
        request.httpBody = try JSONEncoder().encode(payload)

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw ContentReportError.networkError
            }
            if (200...299).contains(httpResponse.statusCode) {
                return
            }

            let rawBody = String(data: data, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
            if rawBody.contains("unique_user_item_report") {
                throw ContentReportError.duplicateReport
            }
            throw ContentReportError.serverError(rawBody)
        } catch let error as ContentReportError {
            throw error
        } catch is URLError {
            throw ContentReportError.networkError
        } catch {
            throw ContentReportError.serverError(error.localizedDescription)
        }
    }
}
