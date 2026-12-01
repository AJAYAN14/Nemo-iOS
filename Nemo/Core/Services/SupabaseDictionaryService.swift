import Foundation

/// Supabase 云端词库同步服务。
public actor SupabaseDictionaryService {
    public static let shared = SupabaseDictionaryService()

    private let endpoint = "https://ccggidebxekvqbpjktxl.supabase.co/rest/v1"
    private let apiKey = "sb_publishable_c6vmYxJAeY8mqXvitlb3Pw_WkrzsRqg"
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// 获取云端词库元数据版本
    public func fetchSyncMeta() async throws -> SyncMeta? {
        guard let url = URL(string: "\(endpoint)/sync_meta?select=*&limit=1") else {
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

        let metas = try JSONDecoder().decode([SyncMeta].self, from: data)
        return metas.first
    }

    /// 分批拉取全量单词数据
    public func fetchAllWords(
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> [Word] {
        try await fetchAllPaged(
            table: "dictionary_words",
            defaultTotal: 9876,
            onProgress: onProgress
        )
    }

    /// 分批拉取全量语法数据
    public func fetchAllGrammars(
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> [Grammar] {
        try await fetchAllPaged(
            table: "dictionary_grammars",
            defaultTotal: 741,
            onProgress: onProgress
        )
    }

    /// 增量拉取自指定时间戳以来更新的单词列表
    public func fetchWordsModifiedSince(timestamp: String) async throws -> [Word] {
        try await fetchModifiedSincePaged(table: "dictionary_words", timestamp: timestamp)
    }

    /// 增量拉取自指定时间戳以来更新的语法列表
    public func fetchGrammarsModifiedSince(timestamp: String) async throws -> [Grammar] {
        try await fetchModifiedSincePaged(table: "dictionary_grammars", timestamp: timestamp)
    }

    // MARK: - 通用分页拉取实现

    private func fetchAllPaged<T: Decodable>(
        table: String,
        defaultTotal: Int,
        onProgress: (@Sendable (Int, Int) -> Void)?
    ) async throws -> [T] {
        var results: [T] = []
        var offset = 0
        let pageSize = 1000
        var totalCount = defaultTotal
        let decoder = JSONDecoder()

        guard let url = URL(string: "\(endpoint)/\(table)?select=*&is_delisted=eq.false&order=id.asc") else {
            throw URLError(.badURL)
        }

        while true {
            try Task.checkCancellation()

            var request = URLRequest(url: url)
            request.setValue(apiKey, forHTTPHeaderField: "apikey")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("\(offset)-\(offset + pageSize - 1)", forHTTPHeaderField: "Range")
            request.setValue("count=exact", forHTTPHeaderField: "Prefer")
            request.timeoutInterval = 30

            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 || httpResponse.statusCode == 206 else {
                throw URLError(.badServerResponse)
            }

            if let contentRange = httpResponse.allHeaderFields["Content-Range"] as? String ??
                httpResponse.allHeaderFields["content-range"] as? String,
               let totalPart = contentRange.split(separator: "/").last,
               let total = Int(totalPart) {
                totalCount = total
            }

            let batch = try decoder.decode([T].self, from: data)
            if batch.isEmpty {
                break
            }

            results.append(contentsOf: batch)
            onProgress?(results.count, totalCount)

            if batch.count < pageSize || results.count >= totalCount {
                break
            }
            offset += pageSize
        }

        return results
    }

    private func fetchModifiedSincePaged<T: Decodable>(
        table: String,
        timestamp: String
    ) async throws -> [T] {
        var results: [T] = []
        var offset = 0
        let pageSize = 1000
        let decoder = JSONDecoder()

        guard let url = buildModifiedSinceURL(table: table, timestamp: timestamp) else {
            throw URLError(.badURL)
        }

        while true {
            try Task.checkCancellation()

            var request = URLRequest(url: url)
            request.setValue(apiKey, forHTTPHeaderField: "apikey")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("\(offset)-\(offset + pageSize - 1)", forHTTPHeaderField: "Range")
            request.timeoutInterval = 30

            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 || httpResponse.statusCode == 206 else {
                throw URLError(.badServerResponse)
            }

            let batch = try decoder.decode([T].self, from: data)
            if batch.isEmpty {
                break
            }

            results.append(contentsOf: batch)
            if batch.count < pageSize {
                break
            }
            offset += pageSize
        }

        return results
    }

    private func buildModifiedSinceURL(table: String, timestamp: String) -> URL? {
        guard var components = URLComponents(string: "\(endpoint)/\(table)") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "updated_at", value: "gt.\(timestamp)"),
            URLQueryItem(name: "order", value: "updated_at.asc,id.asc")
        ]
        // RFC 3986 允许 query 中出现 '+'，为防止 PostgREST 将其解析为空格，显式编码为 %2B
        if let encodedQuery = components.percentEncodedQuery {
            components.percentEncodedQuery = encodedQuery.replacingOccurrences(of: "+", with: "%2B")
        }
        return components.url
    }
}
