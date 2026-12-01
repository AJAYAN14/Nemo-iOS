import Foundation

/// 本地复习日志记录模型
public struct ReviewLogRecord: Codable, Sendable, Equatable {
    public let itemId: Int
    public let itemType: String
    public let reviewTimestampMillis: Int64
    public let intervalDays: Int
    public let rating: Int

    public init(
        itemId: Int,
        itemType: String,
        reviewTimestampMillis: Int64,
        intervalDays: Int,
        rating: Int
    ) {
        self.itemId = itemId
        self.itemType = itemType
        self.reviewTimestampMillis = reviewTimestampMillis
        self.intervalDays = intervalDays
        self.rating = rating
    }
}

/// 学习会话断点恢复快照
public struct LearningSessionSnapshot: Codable, Sendable, Equatable {
    public let modeKey: String
    public let learningDay: Int
    public let itemIds: [Int]
    public let queueTypesRaw: [String]
    public let currentIndex: Int
    public let learningSteps: [Int: Int]
    public let learningDueTimes: [Int: Int64]
    public let waitingUntilMillis: Int64
    public let isAnswerShown: Bool
    public let totalSessionCount: Int
    public let completedCount: Int
    public let isBonusSession: Bool
    public let updatedAtMillis: Int64

    public init(
        modeKey: String,
        learningDay: Int,
        itemIds: [Int],
        queueTypesRaw: [String],
        currentIndex: Int,
        learningSteps: [Int: Int],
        learningDueTimes: [Int: Int64],
        waitingUntilMillis: Int64,
        isAnswerShown: Bool,
        totalSessionCount: Int,
        completedCount: Int,
        isBonusSession: Bool,
        updatedAtMillis: Int64
    ) {
        self.modeKey = modeKey
        self.learningDay = learningDay
        self.itemIds = itemIds
        self.queueTypesRaw = queueTypesRaw
        self.currentIndex = currentIndex
        self.learningSteps = learningSteps
        self.learningDueTimes = learningDueTimes
        self.waitingUntilMillis = waitingUntilMillis
        self.isAnswerShown = isAnswerShown
        self.totalSessionCount = totalSessionCount
        self.completedCount = completedCount
        self.isBonusSession = isBonusSession
        self.updatedAtMillis = updatedAtMillis
    }
}

/// 当日分模式学习战报累计快照
public struct LearningDailyModeStatsSnapshot: Codable, Sendable, Equatable {
    public let learningDay: Int
    public let modeKey: String
    public var elapsedSeconds: TimeInterval
    public var currentCombo: Int
    public var maxCombo: Int
    public var newCount: Int
    public var reviewCount: Int
    public var relearnIds: [Int]

    public var storageKey: String {
        "\(learningDay)_\(modeKey)"
    }

    public init(
        learningDay: Int,
        modeKey: String,
        elapsedSeconds: TimeInterval = 0,
        currentCombo: Int = 0,
        maxCombo: Int = 0,
        newCount: Int = 0,
        reviewCount: Int = 0,
        relearnIds: [Int] = []
    ) {
        self.learningDay = learningDay
        self.modeKey = modeKey
        self.elapsedSeconds = elapsedSeconds
        self.currentCombo = currentCombo
        self.maxCombo = maxCombo
        self.newCount = newCount
        self.reviewCount = reviewCount
        self.relearnIds = relearnIds
    }
}

/// 当日测试与错题卡片追踪记录
public struct LearningTodayActivityMeta: Codable, Sendable, Equatable {
    public let learningDay: Int
    public var testedWordIds: [Int]
    public var wrongWordIds: [Int]
    public var testedGrammarIds: [Int]
    public var wrongGrammarIds: [Int]

    public init(
        learningDay: Int,
        testedWordIds: [Int] = [],
        wrongWordIds: [Int] = [],
        testedGrammarIds: [Int] = [],
        wrongGrammarIds: [Int] = []
    ) {
        self.learningDay = learningDay
        self.testedWordIds = testedWordIds
        self.wrongWordIds = wrongWordIds
        self.testedGrammarIds = testedGrammarIds
        self.wrongGrammarIds = wrongGrammarIds
    }
}

/// 本地学习进度与卡片状态持久化存储管理器（线程安全 Actor）
public actor LearningLocalStorage {
    public static let shared = LearningLocalStorage()

    private let fileManager: FileManager
    private let storageDirectory: URL

    private var statesFileURL: URL {
        storageDirectory.appendingPathComponent("study_states.json")
    }

    private var grammarStatesFileURL: URL {
        storageDirectory.appendingPathComponent("grammar_states.json")
    }

    private var recordsFileURL: URL {
        storageDirectory.appendingPathComponent("daily_records.json")
    }

    private var reviewLogsFileURL: URL {
        storageDirectory.appendingPathComponent("review_logs.json")
    }

    private var sessionSnapshotsFileURL: URL {
        storageDirectory.appendingPathComponent("active_session_snapshots.json")
    }

    private var dailyModeStatsFileURL: URL {
        storageDirectory.appendingPathComponent("daily_mode_stats.json")
    }

    private var todayActivityFileURL: URL {
        storageDirectory.appendingPathComponent("today_activity_meta.json")
    }

    // 常驻内存字典缓存，保障高频 O(1) 零 I/O 访问
    private var statesCache: [Int: WordStudyState] = [:]
    private var grammarStatesCache: [Int: GrammarStudyState] = [:]
    private var recordsCache: [Int: StudyDailyRecord] = [:]
    private var reviewLogsCache: [ReviewLogRecord] = []
    private var sessionSnapshotsCache: [String: LearningSessionSnapshot] = [:]
    private var dailyModeStatsCache: [String: LearningDailyModeStatsSnapshot] = [:]
    private var todayActivityCache: [Int: LearningTodayActivityMeta] = [:]
    private var isLoaded: Bool = false

    /// 支持外部构造注入沙盒路径（主要用于单元测试完全隔离）
    public init(storageDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let customDir = storageDirectory {
            self.storageDirectory = customDir
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.storageDirectory = appSupport.appendingPathComponent("NemoLearning", isDirectory: true)
        }
    }

    // MARK: - 逻辑学习日计算器

    /// 根据重置小时推算逻辑学习日 EpochDay
    /// - Parameters:
    ///   - date: 物理时间对象
    ///   - resetHour: 每日重置小时 (0-23，默认 4)
    ///   - timeZone: 计算本地小时与日历天所依据的时区（默认当前设备时区）
    /// - Returns: 逻辑 EpochDay（纯日历天，与设备所处时区偏移无关）
    public static func getLearningDay(
        from date: Date = Date(),
        resetHour: Int = 4,
        timeZone: TimeZone = .current
    ) -> Int {
        let clampedResetHour = min(max(resetHour, 0), 23)
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = timeZone

        var targetDate = date
        let hour = localCalendar.component(.hour, from: date)
        if hour < clampedResetHour {
            targetDate = localCalendar.date(byAdding: .day, value: -1, to: date) ?? date
        }

        let comps = localCalendar.dateComponents([.year, .month, .day], from: targetDate)
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var utcComps = DateComponents()
        utcComps.year = comps.year
        utcComps.month = comps.month
        utcComps.day = comps.day
        utcComps.hour = 0
        utcComps.minute = 0
        utcComps.second = 0

        guard let utcMidnight = utcCalendar.date(from: utcComps) else {
            return Int(floor(targetDate.timeIntervalSince1970 / 86400.0))
        }
        return Int(round(utcMidnight.timeIntervalSince1970 / 86400.0))
    }

    // MARK: - 内部冷启动与数据加载

    private func ensureDirectoryExists() throws {
        if !fileManager.fileExists(atPath: storageDirectory.path) {
            try fileManager.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        }
    }

    private func loadIfNeeded() {
        guard !isLoaded else { return }
        isLoaded = true

        // 1. 加载单词卡片学习状态
        if fileManager.fileExists(atPath: statesFileURL.path) {
            do {
                let data = try Data(contentsOf: statesFileURL)
                let states = try JSONDecoder().decode([WordStudyState].self, from: data)
                for state in states {
                    statesCache[state.wordId] = state
                }
            } catch {
                backupCorruptedFile(at: statesFileURL)
                statesCache = [:]
            }
        }

        // 2. 加载语法卡片学习状态
        if fileManager.fileExists(atPath: grammarStatesFileURL.path) {
            do {
                let data = try Data(contentsOf: grammarStatesFileURL)
                let states = try JSONDecoder().decode([GrammarStudyState].self, from: data)
                for state in states {
                    grammarStatesCache[state.grammarId] = state
                }
            } catch {
                backupCorruptedFile(at: grammarStatesFileURL)
                grammarStatesCache = [:]
            }
        }

        // 3. 加载每日打卡记录
        if fileManager.fileExists(atPath: recordsFileURL.path) {
            do {
                let data = try Data(contentsOf: recordsFileURL)
                let records = try JSONDecoder().decode([StudyDailyRecord].self, from: data)
                for record in records {
                    recordsCache[record.date] = record
                }
            } catch {
                backupCorruptedFile(at: recordsFileURL)
                recordsCache = [:]
            }
        }

        // 4. 加载复习日志、会话断点、当日战报与当日活动追踪
        reviewLogsCache = loadDecodedArray(from: reviewLogsFileURL)
        sessionSnapshotsCache = loadDecodedDictionary(from: sessionSnapshotsFileURL)
        dailyModeStatsCache = loadDecodedDictionary(from: dailyModeStatsFileURL)
        todayActivityCache = loadDecodedDictionary(from: todayActivityFileURL)
    }

    private func loadDecodedArray<T: Decodable>(from url: URL) -> [T] {
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([T].self, from: data)
        } catch {
            backupCorruptedFile(at: url)
            return []
        }
    }

    private func loadDecodedDictionary<K: Hashable & Decodable, V: Decodable>(from url: URL) -> [K: V] {
        guard fileManager.fileExists(atPath: url.path) else { return [:] }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([K: V].self, from: data)
        } catch {
            backupCorruptedFile(at: url)
            return [:]
        }
    }

    private func persistEncoded<T: Encodable>(_ value: T, to url: URL) throws {
        try ensureDirectoryExists()
        let data = try JSONEncoder().encode(value)
        try data.write(to: url, options: [.atomic])
    }

    private func backupCorruptedFile(at fileURL: URL) {
        let timestamp = Int(Date().timeIntervalSince1970)
        let backupURL = fileURL.deletingPathExtension().appendingPathExtension("corrupted_\(timestamp)")
        try? fileManager.moveItem(at: fileURL, to: backupURL)
    }

    private func persistStatesToDisk() throws {
        try ensureDirectoryExists()
        let statesArray = Array(statesCache.values).sorted(by: { $0.wordId < $1.wordId })
        let data = try JSONEncoder().encode(statesArray)
        try data.write(to: statesFileURL, options: [.atomic])
    }

    private func persistGrammarStatesToDisk() throws {
        try ensureDirectoryExists()
        let statesArray = Array(grammarStatesCache.values).sorted(by: { $0.grammarId < $1.grammarId })
        let data = try JSONEncoder().encode(statesArray)
        try data.write(to: grammarStatesFileURL, options: [.atomic])
    }

    private func persistRecordsToDisk() throws {
        try ensureDirectoryExists()
        let recordsArray = Array(recordsCache.values).sorted(by: { $0.date < $1.date })
        let data = try JSONEncoder().encode(recordsArray)
        try data.write(to: recordsFileURL, options: [.atomic])
    }

    // MARK: - 单词卡片状态存取公开 API

    /// 查询单个单词卡片的学习状态，若未学习则返回 nil
    public func getStudyState(wordId: Int) async throws -> WordStudyState? {
        loadIfNeeded()
        return statesCache[wordId]
    }

    /// 获取全部已收录单词卡片学习状态字典
    public func getAllStudyStates() async throws -> [Int: WordStudyState] {
        loadIfNeeded()
        return statesCache
    }

    /// 筛选获取待复习单词卡片（已到期或逾期、已学习或含历史重复、未跳过、未被今日埋藏）
    public func getDueStudyStates(today: Int, validWordIds: Set<Int>? = nil) async throws -> [WordStudyState] {
        loadIfNeeded()
        let filtered = statesCache.values.filter { state in
            if let validWordIds, !validWordIds.contains(state.wordId) {
                return false
            }
            return state.nextReviewDate > 0 &&
                state.nextReviewDate <= today &&
                (state.type != 0 || state.repetitionCount > 0) &&
                !state.isSkipped &&
                state.buriedUntilDay != today
        }
        return filtered.sorted(by: { $0.nextReviewDate < $1.nextReviewDate })
    }

    /// 单个单词卡片持久化保存（原子写盘）
    public func saveStudyState(_ state: WordStudyState) async throws {
        loadIfNeeded()
        statesCache[state.wordId] = state
        try persistStatesToDisk()
    }

    /// 移除单个单词学习状态（用于新卡撤销时彻底回滚首次学习记录）
    public func removeStudyState(wordId: Int) async throws {
        loadIfNeeded()
        guard statesCache.removeValue(forKey: wordId) != nil else { return }
        try persistStatesToDisk()
    }

    /// 批量单词卡片持久化保存（原子写盘）
    public func saveStudyStates(_ states: [WordStudyState]) async throws {
        loadIfNeeded()
        for state in states {
            statesCache[state.wordId] = state
        }
        try persistStatesToDisk()
    }

    /// 筛选获取已冻结/跳过的单词卡片状态（复学清单）
    public func getSkippedStudyStates() async throws -> [WordStudyState] {
        loadIfNeeded()
        return statesCache.values
            .filter { $0.isSkipped }
            .sorted { $0.wordId < $1.wordId }
    }

    /// 恢复已冻结的水蛭单词卡片（取消跳过标记并清零累计遗忘计数）
    public func recoverLeechWord(wordId: Int) async throws {
        loadIfNeeded()
        guard var state = statesCache[wordId] else { return }
        state.isSkipped = false
        state.lapseCount = 0
        statesCache[wordId] = state
        try persistStatesToDisk()
    }

    // MARK: - 语法卡片状态存取公开 API

    /// 查询单个语法卡片的学习状态，若未学习则返回 nil
    public func getGrammarStudyState(grammarId: Int) async throws -> GrammarStudyState? {
        loadIfNeeded()
        return grammarStatesCache[grammarId]
    }

    /// 获取全部已收录语法卡片学习状态字典
    public func getAllGrammarStudyStates() async throws -> [Int: GrammarStudyState] {
        loadIfNeeded()
        return grammarStatesCache
    }

    /// 筛选获取待复习语法卡片（已到期或逾期、已学习或含历史重复、未跳过、未被今日埋藏）
    public func getDueGrammarStudyStates(today: Int, validGrammarIds: Set<Int>? = nil) async throws -> [GrammarStudyState] {
        loadIfNeeded()
        let filtered = grammarStatesCache.values.filter { state in
            if let validGrammarIds, !validGrammarIds.contains(state.grammarId) {
                return false
            }
            return state.nextReviewDate > 0 &&
                state.nextReviewDate <= today &&
                (state.type != 0 || state.repetitionCount > 0) &&
                !state.isSkipped &&
                state.buriedUntilDay != today
        }
        return filtered.sorted(by: { $0.nextReviewDate < $1.nextReviewDate })
    }

    /// 单个语法卡片持久化保存（原子写盘）
    public func saveGrammarStudyState(_ state: GrammarStudyState) async throws {
        loadIfNeeded()
        grammarStatesCache[state.grammarId] = state
        try persistGrammarStatesToDisk()
    }

    /// 移除单个语法学习状态（用于新卡撤销时彻底回滚首次学习记录）
    public func removeGrammarStudyState(grammarId: Int) async throws {
        loadIfNeeded()
        guard grammarStatesCache.removeValue(forKey: grammarId) != nil else { return }
        try persistGrammarStatesToDisk()
    }

    /// 批量语法卡片持久化保存（原子写盘）
    public func saveGrammarStudyStates(_ states: [GrammarStudyState]) async throws {
        loadIfNeeded()
        for state in states {
            grammarStatesCache[state.grammarId] = state
        }
        try persistGrammarStatesToDisk()
    }

    /// 筛选获取已冻结/跳过的语法卡片状态（复学清单）
    public func getSkippedGrammarStudyStates() async throws -> [GrammarStudyState] {
        loadIfNeeded()
        return grammarStatesCache.values
            .filter { $0.isSkipped }
            .sorted { $0.grammarId < $1.grammarId }
    }

    /// 恢复已冻结的水蛭语法卡片（取消跳过标记并清零累计遗忘计数）
    public func recoverLeechGrammar(grammarId: Int) async throws {
        loadIfNeeded()
        guard var state = grammarStatesCache[grammarId] else { return }
        state.isSkipped = false
        state.lapseCount = 0
        grammarStatesCache[grammarId] = state
        try persistGrammarStatesToDisk()
    }

    // MARK: - 打卡统计与连续打卡 Streak 公开 API

    /// 记录每日学习增量并落盘（兼容旧单测调用）
    public func recordDailyStudy(learnedIncrement: Int, reviewedIncrement: Int, date: Int) async throws {
        try await recordDailyStudy(
            learnedWordsIncrement: learnedIncrement,
            reviewedWordsIncrement: reviewedIncrement,
            learnedGrammarsIncrement: 0,
            reviewedGrammarsIncrement: 0,
            date: date
        )
    }

    /// 记录每日语法学习增量并落盘
    public func recordDailyGrammarStudy(learnedIncrement: Int, reviewedIncrement: Int, date: Int) async throws {
        try await recordDailyStudy(
            learnedWordsIncrement: 0,
            reviewedWordsIncrement: 0,
            learnedGrammarsIncrement: learnedIncrement,
            reviewedGrammarsIncrement: reviewedIncrement,
            date: date
        )
    }

    /// 记录多模式每日学习综合增量并落盘
    public func recordDailyStudy(
        learnedWordsIncrement: Int,
        reviewedWordsIncrement: Int,
        learnedGrammarsIncrement: Int,
        reviewedGrammarsIncrement: Int,
        date: Int
    ) async throws {
        loadIfNeeded()
        var record = recordsCache[date] ?? StudyDailyRecord(date: date)
        record.learnedWords = max(0, record.learnedWords + learnedWordsIncrement)
        record.reviewedWords = max(0, record.reviewedWords + reviewedWordsIncrement)
        record.learnedGrammars = max(0, record.learnedGrammars + learnedGrammarsIncrement)
        record.reviewedGrammars = max(0, record.reviewedGrammars + reviewedGrammarsIncrement)
        record.updatedAt = Date()
        recordsCache[date] = record
        try persistRecordsToDisk()
    }

    /// 动态推算当前连续打卡天数（Streak，涵盖单词与语法总活动）
    public func calculateCurrentStreak(today: Int) async throws -> Int {
        loadIfNeeded()
        let validDates = Set(recordsCache.values.filter { $0.totalCount > 0 }.map { $0.date })
        if validDates.isEmpty {
            return 0
        }

        var cursor: Int
        if validDates.contains(today) {
            cursor = today
        } else if validDates.contains(today - 1) {
            cursor = today - 1
        } else {
            return 0
        }

        var streak = 0
        while validDates.contains(cursor) {
            streak += 1
            cursor -= 1
        }
        return streak
    }

    /// 获取指定日期的打卡记录
    public func getTodayRecord(today: Int) async throws -> StudyDailyRecord? {
        loadIfNeeded()
        return recordsCache[today]
    }

    /// 获取全部打卡记录
    public func getAllRecords() async throws -> [Int: StudyDailyRecord] {
        loadIfNeeded()
        return recordsCache
    }

    // MARK: - 复习日志、会话断点与当日战报存取 API

    /// 查询指定学习日到期复习单词数（用于今日待复习与明日到期预估）
    public func getDueWordCount(today: Int, validWordIds: Set<Int>? = nil) async throws -> Int {
        try await getDueStudyStates(today: today, validWordIds: validWordIds).count
    }

    /// 查询指定学习日到期复习语法数（用于今日待复习与明日到期预估）
    public func getDueGrammarCount(today: Int, validGrammarIds: Set<Int>? = nil) async throws -> Int {
        try await getDueGrammarStudyStates(today: today, validGrammarIds: validGrammarIds).count
    }

    /// 从状态表统计指定学习日已学新单词数（按 wordId 去重并过滤暂停项）
    public func getTodayLearnedWordsCount(today: Int, validWordIds: Set<Int>? = nil) async throws -> Int {
        loadIfNeeded()
        return statesCache.values.filter { state in
            if let validWordIds, !validWordIds.contains(state.wordId) {
                return false
            }
            return state.firstLearnedDate == today && !state.isSkipped
        }.count
    }

    /// 从状态表统计指定学习日已复习单词数（按 wordId 去重并排除当日新学）
    public func getTodayReviewedWordsCount(today: Int, validWordIds: Set<Int>? = nil) async throws -> Int {
        loadIfNeeded()
        return statesCache.values.filter { state in
            if let validWordIds, !validWordIds.contains(state.wordId) {
                return false
            }
            guard state.lastReviewedDate == today,
                  state.repetitionCount > 0,
                  !state.isSkipped,
                  let firstLearned = state.firstLearnedDate else {
                return false
            }
            return firstLearned < today
        }.count
    }

    /// 从状态表统计指定学习日已学新语法数（按 grammarId 去重并过滤暂停项）
    public func getTodayLearnedGrammarsCount(today: Int, validGrammarIds: Set<Int>? = nil) async throws -> Int {
        loadIfNeeded()
        return grammarStatesCache.values.filter { state in
            if let validGrammarIds, !validGrammarIds.contains(state.grammarId) {
                return false
            }
            return state.firstLearnedDate == today && !state.isSkipped
        }.count
    }

    /// 从状态表统计指定学习日已复习语法数（按 grammarId 去重并排除当日新学）
    public func getTodayReviewedGrammarsCount(today: Int, validGrammarIds: Set<Int>? = nil) async throws -> Int {
        loadIfNeeded()
        return grammarStatesCache.values.filter { state in
            if let validGrammarIds, !validGrammarIds.contains(state.grammarId) {
                return false
            }
            guard state.lastReviewedDate == today,
                  state.repetitionCount > 0,
                  !state.isSkipped,
                  let firstLearned = state.firstLearnedDate else {
                return false
            }
            return firstLearned < today
        }.count
    }

    /// 按状态表去重统计并校准指定学习日的打卡记录
    @discardableResult
    public func reconcileTodayStudyRecord(
        today: Int,
        validWordIds: Set<Int>? = nil,
        validGrammarIds: Set<Int>? = nil
    ) async throws -> StudyDailyRecord {
        loadIfNeeded()
        let learnedWords = try await getTodayLearnedWordsCount(today: today, validWordIds: validWordIds)
        let reviewedWords = try await getTodayReviewedWordsCount(today: today, validWordIds: validWordIds)
        let learnedGrammars = try await getTodayLearnedGrammarsCount(today: today, validGrammarIds: validGrammarIds)
        let reviewedGrammars = try await getTodayReviewedGrammarsCount(today: today, validGrammarIds: validGrammarIds)

        let existing = recordsCache[today]
        if existing == nil && learnedWords == 0 && reviewedWords == 0 && learnedGrammars == 0 && reviewedGrammars == 0 {
            return StudyDailyRecord(date: today)
        }

        let reconciled = StudyDailyRecord(
            date: today,
            learnedWords: learnedWords,
            reviewedWords: reviewedWords,
            learnedGrammars: learnedGrammars,
            reviewedGrammars: reviewedGrammars,
            updatedAt: existing?.updatedAt ?? Date()
        )
        if existing?.learnedWords != reconciled.learnedWords ||
            existing?.reviewedWords != reconciled.reviewedWords ||
            existing?.learnedGrammars != reconciled.learnedGrammars ||
            existing?.reviewedGrammars != reconciled.reviewedGrammars {
            var updated = reconciled
            updated.updatedAt = Date()
            recordsCache[today] = updated
            try persistRecordsToDisk()
            return updated
        }
        return existing ?? reconciled
    }

    /// 追加单条复习日志并落盘
    public func appendReviewLog(_ log: ReviewLogRecord) async throws {
        loadIfNeeded()
        reviewLogsCache.append(log)
        try persistEncoded(reviewLogsCache, to: reviewLogsFileURL)
    }

    /// 读取全部本地复习日志
    public func getReviewLogs() async throws -> [ReviewLogRecord] {
        loadIfNeeded()
        return reviewLogsCache
    }

    /// 按时间戳降序获取最近 N 条复习日志
    public func getRecentReviewLogs(limit: Int = 1500) async throws -> [ReviewLogRecord] {
        guard limit > 0 else { return [] }
        loadIfNeeded()
        guard !reviewLogsCache.isEmpty else { return [] }
        let sorted = reviewLogsCache.sorted { $0.reviewTimestampMillis > $1.reviewTimestampMillis }
        return Array(sorted.prefix(limit))
    }

    /// 记录当日已考核及答错条目 ID（按学习日去重）
    public func recordTodayActivity(itemId: Int, isWord: Bool, isWrong: Bool, day: Int) async throws {
        loadIfNeeded()
        var meta = todayActivityCache[day] ?? LearningTodayActivityMeta(learningDay: day)
        if isWord {
            if !meta.testedWordIds.contains(itemId) {
                meta.testedWordIds.append(itemId)
            }
            if isWrong && !meta.wrongWordIds.contains(itemId) {
                meta.wrongWordIds.append(itemId)
            }
        } else {
            if !meta.testedGrammarIds.contains(itemId) {
                meta.testedGrammarIds.append(itemId)
            }
            if isWrong && !meta.wrongGrammarIds.contains(itemId) {
                meta.wrongGrammarIds.append(itemId)
            }
        }
        todayActivityCache[day] = meta
        try persistEncoded(todayActivityCache, to: todayActivityFileURL)
    }

    /// 获取指定学习日的测试与错题记录
    public func getTodayActivity(day: Int) async throws -> LearningTodayActivityMeta? {
        loadIfNeeded()
        return todayActivityCache[day]
    }

    /// 保存学习会话断点快照（按模式隔离）
    public func saveSessionSnapshot(_ snapshot: LearningSessionSnapshot) async throws {
        loadIfNeeded()
        sessionSnapshotsCache[snapshot.modeKey] = snapshot
        try persistEncoded(sessionSnapshotsCache, to: sessionSnapshotsFileURL)
    }

    /// 读取指定模式的会话断点快照（跨学习日自动失效清理）
    public func loadSessionSnapshot(modeKey: String, expectedDay: Int) async throws -> LearningSessionSnapshot? {
        loadIfNeeded()
        guard let snapshot = sessionSnapshotsCache[modeKey] else { return nil }
        if snapshot.learningDay != expectedDay {
            sessionSnapshotsCache.removeValue(forKey: modeKey)
            try? persistEncoded(sessionSnapshotsCache, to: sessionSnapshotsFileURL)
            return nil
        }
        return snapshot
    }

    /// 清除指定模式的会话断点快照
    public func clearSessionSnapshot(modeKey: String) async throws {
        loadIfNeeded()
        sessionSnapshotsCache.removeValue(forKey: modeKey)
        try persistEncoded(sessionSnapshotsCache, to: sessionSnapshotsFileURL)
    }

    /// 保存当日分模式学习战报累计快照
    public func saveDailyModeStats(_ stats: LearningDailyModeStatsSnapshot) async throws {
        loadIfNeeded()
        dailyModeStatsCache[stats.storageKey] = stats
        try persistEncoded(dailyModeStatsCache, to: dailyModeStatsFileURL)
    }

    /// 读取当日分模式学习战报累计快照
    public func loadDailyModeStats(day: Int, modeKey: String) async throws -> LearningDailyModeStatsSnapshot? {
        loadIfNeeded()
        return dailyModeStatsCache["\(day)_\(modeKey)"]
    }

    // MARK: - 备份恢复批量读写

    /// 智能合并并持久化词库学习状态、语法学习状态与每日打卡记录
    public func mergeStudyData(
        wordStates: [WordStudyState],
        grammarStates: [GrammarStudyState],
        records: [StudyDailyRecord]
    ) async throws {
        loadIfNeeded()
        for state in wordStates {
            statesCache[state.wordId] = state
        }
        for state in grammarStates {
            grammarStatesCache[state.grammarId] = state
        }
        for record in records {
            recordsCache[record.date] = record
        }
        try persistStatesToDisk()
        try persistGrammarStatesToDisk()
        try persistRecordsToDisk()
    }

    /// 全量替换词库学习状态、语法学习状态与每日打卡记录（不清理基础词库）
    public func replaceAllStudyData(
        wordStates: [WordStudyState],
        grammarStates: [GrammarStudyState],
        records: [StudyDailyRecord]
    ) async throws {
        loadIfNeeded()
        statesCache.removeAll()
        for state in wordStates {
            statesCache[state.wordId] = state
        }

        grammarStatesCache.removeAll()
        for state in grammarStates {
            grammarStatesCache[state.grammarId] = state
        }

        recordsCache.removeAll()
        for record in records {
            recordsCache[record.date] = record
        }

        try persistStatesToDisk()
        try persistGrammarStatesToDisk()
        try persistRecordsToDisk()
    }

    // MARK: - 清理与重置

    /// 清空所有内存缓存及磁盘持久化文件
    public func clearAllData() async throws {
        statesCache.removeAll()
        grammarStatesCache.removeAll()
        recordsCache.removeAll()
        reviewLogsCache.removeAll()
        sessionSnapshotsCache.removeAll()
        dailyModeStatsCache.removeAll()
        todayActivityCache.removeAll()
        try? fileManager.removeItem(at: statesFileURL)
        try? fileManager.removeItem(at: grammarStatesFileURL)
        try? fileManager.removeItem(at: recordsFileURL)
        try? fileManager.removeItem(at: reviewLogsFileURL)
        try? fileManager.removeItem(at: sessionSnapshotsFileURL)
        try? fileManager.removeItem(at: dailyModeStatsFileURL)
        try? fileManager.removeItem(at: todayActivityFileURL)
        isLoaded = true
    }
}
