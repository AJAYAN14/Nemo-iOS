import Foundation

/// 词库本地沙盒离线持久化存储管理器。
public actor DictionaryLocalStorage {
    public static let shared = DictionaryLocalStorage()

    private let fileManager = FileManager.default
    private let customDirectoryURL: URL?
    private var cachedWords: [Word]?
    private var cachedGrammars: [Grammar]?

    public init(directoryURL: URL? = nil) {
        self.customDirectoryURL = directoryURL
    }

    private var storageDirectory: URL {
        let dir = customDirectoryURL ?? fileManager
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NemoDictionary", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var wordsFileURL: URL {
        storageDirectory.appendingPathComponent("words_cache.json")
    }

    private var grammarsFileURL: URL {
        storageDirectory.appendingPathComponent("grammars_cache.json")
    }

    /// 检查本地是否已有单词缓存
    public func hasCachedWords() -> Bool {
        fileManager.fileExists(atPath: wordsFileURL.path)
    }

    /// 检查本地是否已有语法缓存
    public func hasCachedGrammars() -> Bool {
        fileManager.fileExists(atPath: grammarsFileURL.path)
    }

    /// 获取本地已缓存的单词总数
    public func getWordCount() -> Int {
        guard let words = try? loadWords() else { return 0 }
        return words.count
    }

    /// 获取本地已缓存的语法总数
    public func getGrammarCount() -> Int {
        guard let grammars = try? loadGrammars() else { return 0 }
        return grammars.count
    }

    /// 全量更新单词并在本地将云端缺失的旧词条标记为已下架（保留供历史记录引用）
    public func applyFullWords(_ remoteWords: [Word]) throws {
        let merged = mergeFullItems(
            current: (try? loadWords()) ?? [],
            remote: remoteWords,
            id: \.id,
            isDelisted: \.isDelisted,
            markDelisted: { word in
                Word(
                    id: word.id,
                    rawId: word.rawId,
                    japanese: word.japanese,
                    hiragana: word.hiragana,
                    chinese: word.chinese,
                    level: word.level,
                    pos: word.pos,
                    example1: word.example1,
                    gloss1: word.gloss1,
                    example2: word.example2,
                    gloss2: word.gloss2,
                    example3: word.example3,
                    gloss3: word.gloss3,
                    isDelisted: true,
                    updatedAt: word.updatedAt
                )
            }
        )
        try saveWords(merged)
    }

    /// 全量更新语法并在本地将云端缺失的旧语法标记为已下架（保留供历史记录引用）
    public func applyFullGrammars(_ remoteGrammars: [Grammar]) throws {
        let merged = mergeFullItems(
            current: (try? loadGrammars()) ?? [],
            remote: remoteGrammars,
            id: \.id,
            isDelisted: \.isDelisted,
            markDelisted: { grammar in
                Grammar(
                    id: grammar.id,
                    rawId: grammar.rawId,
                    level: grammar.level,
                    title: grammar.title,
                    content: grammar.content,
                    isDelisted: true,
                    updatedAt: grammar.updatedAt
                )
            }
        )
        try saveGrammars(merged)
    }

    /// 增量更新或追加单词
    public func upsertWords(_ newWords: [Word]) throws {
        let merged = upsertItems(current: (try? loadWords()) ?? [], incoming: newWords, id: \.id)
        try saveWords(merged)
    }

    /// 增量更新或追加语法
    public func upsertGrammars(_ newGrammars: [Grammar]) throws {
        let merged = upsertItems(current: (try? loadGrammars()) ?? [], incoming: newGrammars, id: \.id)
        try saveGrammars(merged)
    }

    private func mergeFullItems<T>(
        current: [T],
        remote: [T],
        id: (T) -> Int,
        isDelisted: (T) -> Bool,
        markDelisted: (T) -> T
    ) -> [T] {
        var map = Dictionary(current.map { (id($0), $0) }, uniquingKeysWith: { _, new in new })
        let remoteIds = Set(remote.map(id))

        for (itemId, existing) in map where !remoteIds.contains(itemId) && !isDelisted(existing) {
            map[itemId] = markDelisted(existing)
        }
        for item in remote {
            map[id(item)] = item
        }
        return map.values.sorted { id($0) < id($1) }
    }

    private func upsertItems<T>(
        current: [T],
        incoming: [T],
        id: (T) -> Int
    ) -> [T] {
        var map = Dictionary(current.map { (id($0), $0) }, uniquingKeysWith: { _, new in new })
        for item in incoming {
            map[id(item)] = item
        }
        return map.values.sorted { id($0) < id($1) }
    }

    /// 持久化写入全量单词数据
    public func saveWords(_ words: [Word]) throws {
        let data = try JSONEncoder().encode(words)
        try data.write(to: wordsFileURL, options: [.atomic])
        cachedWords = words
    }

    /// 从本地沙盒读取全量单词
    public func loadWords() throws -> [Word] {
        if let cachedWords {
            return cachedWords
        }
        guard fileManager.fileExists(atPath: wordsFileURL.path) else {
            return []
        }
        let data = try Data(contentsOf: wordsFileURL)
        let decoded = try JSONDecoder().decode([Word].self, from: data)
        cachedWords = decoded
        return decoded
    }

    /// 持久化写入全量语法数据
    public func saveGrammars(_ grammars: [Grammar]) throws {
        let data = try JSONEncoder().encode(grammars)
        try data.write(to: grammarsFileURL, options: [.atomic])
        cachedGrammars = grammars
    }

    /// 从本地沙盒读取全量语法
    public func loadGrammars() throws -> [Grammar] {
        if let cachedGrammars {
            return cachedGrammars
        }
        guard fileManager.fileExists(atPath: grammarsFileURL.path) else {
            return []
        }
        let data = try Data(contentsOf: grammarsFileURL)
        let decoded = try JSONDecoder().decode([Grammar].self, from: data)
        cachedGrammars = decoded
        return decoded
    }

    /// 清空本地词库缓存
    public func clearCache() {
        cachedWords = nil
        cachedGrammars = nil
        try? fileManager.removeItem(at: wordsFileURL)
        try? fileManager.removeItem(at: grammarsFileURL)
    }
}
