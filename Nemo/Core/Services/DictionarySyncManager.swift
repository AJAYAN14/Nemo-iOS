//
//  DictionarySyncManager.swift
//  Nemo
//

import Foundation
import Combine

/// 词库同步执行结果
public struct DictionarySyncResult: Sendable {
    public let updatedWords: Int
    public let updatedGrammars: Int
    public let isFullSync: Bool
    public let localVersion: Int
    public let remoteVersion: Int

    public init(
        updatedWords: Int = 0,
        updatedGrammars: Int = 0,
        isFullSync: Bool = false,
        localVersion: Int = 0,
        remoteVersion: Int = 0
    ) {
        self.updatedWords = updatedWords
        self.updatedGrammars = updatedGrammars
        self.isFullSync = isFullSync
        self.localVersion = localVersion
        self.remoteVersion = remoteVersion
    }
}

/// 词库云端同步中枢
@MainActor
public final class DictionarySyncManager: ObservableObject {
    public static let shared = DictionarySyncManager()

    @Published public private(set) var isSyncing: Bool = false
    @Published public private(set) var syncProgress: Float = 0.0
    @Published public private(set) var lastSyncError: String? = nil
    @Published public private(set) var lastSyncResult: DictionarySyncResult? = nil

    private let supabaseService: SupabaseDictionaryService
    private let localStorage: DictionaryLocalStorage
    private let defaultsSuiteName: String?
    private var inFlightSyncTask: Task<DictionarySyncResult, Error>? = nil
    private var wordSyncFraction: Float = 0.0
    private var grammarSyncFraction: Float = 0.0

    // MARK: - UserDefaults 键名（与 Android 保持语义对齐）
    private static let keyLastContentVersion = "settings_last_content_version"
    private static let keyLastDictionarySyncTimestamp = "settings_last_dictionary_sync_timestamp"
    private static let keyLastWordSyncTimestamp = "settings_last_word_sync_timestamp"
    private static let keyLastGrammarSyncTimestamp = "settings_last_grammar_sync_timestamp"

    private var defaults: UserDefaults {
        if let defaultsSuiteName, let custom = UserDefaults(suiteName: defaultsSuiteName) {
            return custom
        }
        return .standard
    }

    public init(
        supabaseService: SupabaseDictionaryService = .shared,
        localStorage: DictionaryLocalStorage = .shared,
        defaultsSuiteName: String? = nil
    ) {
        self.supabaseService = supabaseService
        self.localStorage = localStorage
        self.defaultsSuiteName = defaultsSuiteName
    }

    /// 检查本地词库是否满足最低可用门槛
    public func isDictionaryReady() async -> Bool {
        guard !isSyncing else { return false }
        let wordCount = await localStorage.getWordCount()
        let grammarCount = await localStorage.getGrammarCount()
        return wordCount >= 1000 && grammarCount >= 200
    }

    /// 执行云端词库同步
    /// - Parameters:
    ///   - forceFullSync: 是否强制全量覆盖同步
    ///   - forceIncremental: 是否在版本号未变化时强制触发增量时间戳检查
    @discardableResult
    public func performDictionarySync(
        forceFullSync: Bool = false,
        forceIncremental: Bool = false
    ) async throws -> DictionarySyncResult {
        if !forceFullSync && !forceIncremental, let existingTask = inFlightSyncTask {
            return try await existingTask.value
        }

        while let existingTask = inFlightSyncTask {
            _ = try? await existingTask.value
        }

        let task = Task<DictionarySyncResult, Error> { @MainActor in
            try await executeSync(forceFullSync: forceFullSync, forceIncremental: forceIncremental)
        }
        inFlightSyncTask = task
        isSyncing = true
        syncProgress = 0.0
        lastSyncError = nil

        defer {
            inFlightSyncTask = nil
            isSyncing = false
        }

        return try await task.value
    }

    private func executeSync(
        forceFullSync: Bool,
        forceIncremental: Bool
    ) async throws -> DictionarySyncResult {
        do {
            let lastVersion = defaults.integer(forKey: Self.keyLastContentVersion)
            let oldGlobalSyncTimestamp = readInt64(forKey: Self.keyLastDictionarySyncTimestamp)

            var lastWordSyncTimestamp = forceFullSync ? 0 : readInt64(forKey: Self.keyLastWordSyncTimestamp)
            var lastGrammarSyncTimestamp = forceFullSync ? 0 : readInt64(forKey: Self.keyLastGrammarSyncTimestamp)

            // 平滑迁移：单表独立时间戳为 0 但旧全局时间戳 > 0 时，借用旧全局锚点避免退化全拉
            if !forceFullSync && lastWordSyncTimestamp == 0 && oldGlobalSyncTimestamp > 0 {
                lastWordSyncTimestamp = oldGlobalSyncTimestamp
            }
            if !forceFullSync && lastGrammarSyncTimestamp == 0 && oldGlobalSyncTimestamp > 0 {
                lastGrammarSyncTimestamp = oldGlobalSyncTimestamp
            }

            let wordCount = await localStorage.getWordCount()
            let grammarCount = await localStorage.getGrammarCount()
            let isDatabaseEmpty = wordCount == 0 || grammarCount == 0
            let isAnySyncRequired = lastWordSyncTimestamp == 0 || lastGrammarSyncTimestamp == 0

            guard let remoteMeta = try await supabaseService.fetchSyncMeta() else {
                if forceFullSync || forceIncremental || isDatabaseEmpty || isAnySyncRequired {
                    throw URLError(.badServerResponse)
                }
                let result = DictionarySyncResult(
                    updatedWords: 0,
                    updatedGrammars: 0,
                    isFullSync: false,
                    localVersion: lastVersion,
                    remoteVersion: lastVersion
                )
                self.lastSyncResult = result
                return result
            }

            let remoteVersion = remoteMeta.contentVersion
            let needsUpdate = forceFullSync ||
                forceIncremental ||
                remoteVersion > lastVersion ||
                isDatabaseEmpty ||
                isAnySyncRequired

            guard needsUpdate else {
                let result = DictionarySyncResult(
                    updatedWords: 0,
                    updatedGrammars: 0,
                    isFullSync: false,
                    localVersion: lastVersion,
                    remoteVersion: remoteVersion
                )
                self.lastSyncResult = result
                return result
            }

            let isFullSync = forceFullSync ||
                isDatabaseEmpty ||
                (lastWordSyncTimestamp == 0 && lastGrammarSyncTimestamp == 0)

            let shouldFullSyncWords = isFullSync || lastWordSyncTimestamp == 0
            let shouldFullSyncGrammars = isFullSync || lastGrammarSyncTimestamp == 0

            let wordTimestampStr = Self.formatIso8601(Date(timeIntervalSince1970: Double(lastWordSyncTimestamp) / 1000.0))
            let grammarTimestampStr = Self.formatIso8601(Date(timeIntervalSince1970: Double(lastGrammarSyncTimestamp) / 1000.0))
            let service = supabaseService

            wordSyncFraction = 0.0
            grammarSyncFraction = 0.0
            if !shouldFullSyncWords && !shouldFullSyncGrammars {
                self.syncProgress = 0.2
            }

            async let fetchedWordsTask: [Word] = {
                if shouldFullSyncWords {
                    return try await service.fetchAllWords { [weak self] current, total in
                        guard total > 0 else { return }
                        let fraction = min(1.0, Float(current) / Float(total))
                        Task { @MainActor [weak self] in
                            self?.updateWordProgress(fraction)
                        }
                    }
                } else {
                    let items = try await service.fetchWordsModifiedSince(timestamp: wordTimestampStr)
                    await self.updateWordProgress(1.0)
                    return items
                }
            }()

            async let fetchedGrammarsTask: [Grammar] = {
                if shouldFullSyncGrammars {
                    return try await service.fetchAllGrammars { [weak self] current, total in
                        guard total > 0 else { return }
                        let fraction = min(1.0, Float(current) / Float(total))
                        Task { @MainActor [weak self] in
                            self?.updateGrammarProgress(fraction)
                        }
                    }
                } else {
                    let items = try await service.fetchGrammarsModifiedSince(timestamp: grammarTimestampStr)
                    await self.updateGrammarProgress(1.0)
                    return items
                }
            }()

            let allWords = try await fetchedWordsTask
            let allGrammars = try await fetchedGrammarsTask

            if !allWords.isEmpty {
                if shouldFullSyncWords {
                    try await localStorage.applyFullWords(allWords)
                } else {
                    try await localStorage.upsertWords(allWords)
                }
            }

            if !allGrammars.isEmpty {
                if shouldFullSyncGrammars {
                    try await localStorage.applyFullGrammars(allGrammars)
                } else {
                    try await localStorage.upsertGrammars(allGrammars)
                }
            }

            // 计算并更新同步锚点（+1ms 避免数据库微秒精度截断为毫秒后重复匹配末条记录）
            let nowMillis = Int64(Date().timeIntervalSince1970 * 1000.0)

            let maxWordTimestamp = allWords
                .compactMap { Self.parseIso8601Millis($0.updatedAt) }
                .max()
                .map { $0 + 1 } ?? 0

            let maxGrammarTimestamp = allGrammars
                .compactMap { Self.parseIso8601Millis($0.updatedAt) }
                .max()
                .map { $0 + 1 } ?? 0

            var newWordSyncTimestamp = max(lastWordSyncTimestamp, maxWordTimestamp)
            if (shouldFullSyncWords && newWordSyncTimestamp == 0) || (!allWords.isEmpty && maxWordTimestamp == 0) {
                newWordSyncTimestamp = max(newWordSyncTimestamp, nowMillis)
            }
            if newWordSyncTimestamp > lastWordSyncTimestamp {
                writeInt64(newWordSyncTimestamp, forKey: Self.keyLastWordSyncTimestamp)
            }

            var newGrammarSyncTimestamp = max(lastGrammarSyncTimestamp, maxGrammarTimestamp)
            if (shouldFullSyncGrammars && newGrammarSyncTimestamp == 0) || (!allGrammars.isEmpty && maxGrammarTimestamp == 0) {
                newGrammarSyncTimestamp = max(newGrammarSyncTimestamp, nowMillis)
            }
            if newGrammarSyncTimestamp > lastGrammarSyncTimestamp {
                writeInt64(newGrammarSyncTimestamp, forKey: Self.keyLastGrammarSyncTimestamp)
            }

            let finalGlobalTS = max(newWordSyncTimestamp, newGrammarSyncTimestamp)
            if finalGlobalTS > oldGlobalSyncTimestamp {
                writeInt64(finalGlobalTS, forKey: Self.keyLastDictionarySyncTimestamp)
            }

            defaults.set(remoteVersion, forKey: Self.keyLastContentVersion)

            self.syncProgress = 1.0
            let result = DictionarySyncResult(
                updatedWords: allWords.count,
                updatedGrammars: allGrammars.count,
                isFullSync: isFullSync,
                localVersion: lastVersion,
                remoteVersion: remoteVersion
            )
            self.lastSyncResult = result
            return result
        } catch {
            self.lastSyncError = error.localizedDescription
            throw error
        }
    }

    private func updateWordProgress(_ fraction: Float) {
        wordSyncFraction = max(wordSyncFraction, fraction)
        syncProgress = wordSyncFraction * 0.7 + grammarSyncFraction * 0.3
    }

    private func updateGrammarProgress(_ fraction: Float) {
        grammarSyncFraction = max(grammarSyncFraction, fraction)
        syncProgress = wordSyncFraction * 0.7 + grammarSyncFraction * 0.3
    }

    // MARK: - UserDefaults 64位整数存取

    private func readInt64(forKey key: String) -> Int64 {
        (defaults.object(forKey: key) as? NSNumber)?.int64Value ?? 0
    }

    private func writeInt64(_ value: Int64, forKey key: String) {
        defaults.set(NSNumber(value: value), forKey: key)
    }

    // MARK: - ISO8601 时间戳解析与格式化辅助方法

    private nonisolated static let iso8601FormatWithMillis = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private nonisolated static let iso8601FormatStandard = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    /// 解析 ISO8601 字符串为向零截断的毫秒时间戳，严格防止微秒四舍五入导致跳过边界记录
    public nonisolated static func parseIso8601Millis(_ string: String?) -> Int64? {
        guard let raw = string?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        let normalized = normalizeIso8601ToMillis(raw)
        if let date = try? iso8601FormatWithMillis.parse(normalized) {
            return Int64((date.timeIntervalSince1970 * 1000.0).rounded(.towardZero))
        }
        if let date = try? iso8601FormatStandard.parse(normalized) {
            return Int64((date.timeIntervalSince1970 * 1000.0).rounded(.towardZero))
        }
        return nil
    }

    public nonisolated static func formatIso8601(_ date: Date) -> String {
        date.formatted(iso8601FormatWithMillis)
    }

    /// 规范化 PostgreSQL timestamptz 常见格式（空格分隔、+00 短偏移及超 3 位微秒向零截断）
    private nonisolated static func normalizeIso8601ToMillis(_ input: String) -> String {
        var result = input
        if result.count >= 11 {
            let spaceIdx = result.index(result.startIndex, offsetBy: 10)
            if result[spaceIdx] == " " {
                result.replaceSubrange(spaceIdx...spaceIdx, with: "T")
            }
        }

        // 将末尾两位偏移如 +00 规范为 +00:00
        if result.count >= 3 {
            let suffix3 = result.suffix(3)
            if (suffix3.first == "+" || suffix3.first == "-"),
               suffix3.dropFirst().allSatisfy(\.isNumber) {
                result += ":00"
            }
        }

        // 截断小数秒至最多 3 位毫秒（不四舍五入），不足 3 位补 0
        if let dotIndex = result.firstIndex(of: ".") {
            let fracStart = result.index(after: dotIndex)
            var fracEnd = fracStart
            while fracEnd < result.endIndex && result[fracEnd].isNumber {
                fracEnd = result.index(after: fracEnd)
            }
            let fracDigits = result[fracStart..<fracEnd]
            let paddedMillis = String(fracDigits.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
            result.replaceSubrange(fracStart..<fracEnd, with: paddedMillis)
        }

        return result
    }
}
