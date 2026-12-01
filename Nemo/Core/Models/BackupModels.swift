import Foundation

/// 云端备份文件元数据信息
public struct BackupInfo: Identifiable, Codable, Sendable, Hashable {
    public var id: String { fileName }
    public let fileName: String
    public let sizeBytes: Int64
    public let createdAtMillis: Int64

    public init(fileName: String, sizeBytes: Int64, createdAtMillis: Int64) {
        self.fileName = fileName
        self.sizeBytes = sizeBytes
        self.createdAtMillis = createdAtMillis
    }

    public var createdDate: Date {
        Date(timeIntervalSince1970: Double(createdAtMillis) / 1000.0)
    }
}

/// 数据导入与云端恢复策略
public enum ImportStrategy: String, Codable, Sendable, CaseIterable, Hashable {
    /// 智能合并：仅更新较新的记录
    case merge
    /// 完全覆盖：清空本地进度后全量写入
    case replace
}

/// 数据导入执行结果
public struct ImportResult: Sendable, Equatable {
    public let success: Bool
    public let message: String

    public init(success: Bool, message: String) {
        self.success = success
        self.message = message
    }
}

/// 数据导入条目统计明细
public struct ImportStats: Sendable, Equatable {
    public let wordUpdateCount: Int
    public let wordInsertCount: Int
    public let wordSkipCount: Int
    public let grammarUpdateCount: Int
    public let grammarInsertCount: Int
    public let grammarSkipCount: Int

    public init(
        wordUpdateCount: Int = 0,
        wordInsertCount: Int = 0,
        wordSkipCount: Int = 0,
        grammarUpdateCount: Int = 0,
        grammarInsertCount: Int = 0,
        grammarSkipCount: Int = 0
    ) {
        self.wordUpdateCount = wordUpdateCount
        self.wordInsertCount = wordInsertCount
        self.wordSkipCount = wordSkipCount
        self.grammarUpdateCount = grammarUpdateCount
        self.grammarInsertCount = grammarInsertCount
        self.grammarSkipCount = grammarSkipCount
    }
}

/// 数据导入 Dry-Run 预览结果
public struct ImportPreview: Identifiable, Sendable, Equatable {
    public var id: String {
        "\(strategy.rawValue)-\(wordUpdateCount)-\(wordInsertCount)-\(wordSkipCount)-\(grammarUpdateCount)-\(grammarInsertCount)-\(grammarSkipCount)"
    }

    public let strategy: ImportStrategy
    public let wordUpdateCount: Int
    public let wordInsertCount: Int
    public let wordSkipCount: Int
    public let grammarUpdateCount: Int
    public let grammarInsertCount: Int
    public let grammarSkipCount: Int
    public let wrongAnswerNewCount: Int
    public let testRecordNewCount: Int
    public let studyRecordNewCount: Int
    public let favoriteNewCount: Int
    public let localWordStateCount: Int
    public let localGrammarStateCount: Int
    public let settingsWillChange: Bool
    public let validationSummary: String

    public init(
        strategy: ImportStrategy,
        wordUpdateCount: Int = 0,
        wordInsertCount: Int = 0,
        wordSkipCount: Int = 0,
        grammarUpdateCount: Int = 0,
        grammarInsertCount: Int = 0,
        grammarSkipCount: Int = 0,
        wrongAnswerNewCount: Int = 0,
        testRecordNewCount: Int = 0,
        studyRecordNewCount: Int = 0,
        favoriteNewCount: Int = 0,
        localWordStateCount: Int = 0,
        localGrammarStateCount: Int = 0,
        settingsWillChange: Bool = false,
        validationSummary: String = ""
    ) {
        self.strategy = strategy
        self.wordUpdateCount = wordUpdateCount
        self.wordInsertCount = wordInsertCount
        self.wordSkipCount = wordSkipCount
        self.grammarUpdateCount = grammarUpdateCount
        self.grammarInsertCount = grammarInsertCount
        self.grammarSkipCount = grammarSkipCount
        self.wrongAnswerNewCount = wrongAnswerNewCount
        self.testRecordNewCount = testRecordNewCount
        self.studyRecordNewCount = studyRecordNewCount
        self.favoriteNewCount = favoriteNewCount
        self.localWordStateCount = localWordStateCount
        self.localGrammarStateCount = localGrammarStateCount
        self.settingsWillChange = settingsWillChange
        self.validationSummary = validationSummary
    }
}

// MARK: - 跨端通用备份数据结构 (Schema v2)

/// 导出文件元信息
public struct BackupExportInfo: Codable, Sendable, Equatable {
    public let appName: String
    public let version: Int
    public let exportDate: String

    public init(
        appName: String = "Nemo",
        version: Int = 2,
        exportDate: String = ISO8601DateFormatter().string(from: Date())
    ) {
        self.appName = appName
        self.version = version
        self.exportDate = exportDate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.appName = try container.decodeIfPresent(String.self, forKey: .appName) ?? "Nemo"
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 2
        self.exportDate = try container.decodeIfPresent(String.self, forKey: .exportDate) ?? ""
    }
}

/// 备份中的用户资料摘要
public struct BackupUserProfile: Codable, Sendable, Equatable {
    public let userId: String
    public let username: String
    public let email: String
    public let avatar: String?

    public init(userId: String, username: String = "User", email: String = "", avatar: String? = nil) {
        self.userId = userId
        self.username = username
        self.email = email
        self.avatar = avatar
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = try container.decodeIfPresent(String.self, forKey: .userId) ?? "default_user"
        self.username = try container.decodeIfPresent(String.self, forKey: .username) ?? "User"
        self.email = try container.decodeIfPresent(String.self, forKey: .email) ?? ""
        self.avatar = try container.decodeIfPresent(String.self, forKey: .avatar)
    }
}

/// 导出及同步的应用配置快照
public struct BackupExportSettings: Codable, Sendable, Equatable {
    public var dailyGoal: Int
    public var grammarDailyGoal: Int
    public var learningDayResetHour: Int
    public var testQuestionCount: Int
    public var testTimeLimitMinutes: Int
    public var testShuffleQuestions: Bool
    public var testShuffleOptions: Bool
    public var testAutoAdvance: Bool
    public var testPrioritizeWrong: Bool
    public var testPrioritizeNew: Bool
    public var testQuestionSource: String
    public var testWrongAnswerRemovalThreshold: Int
    public var testContentType: String
    public var testSelectedWordLevels: Set<String>
    public var testSelectedGrammarLevels: Set<String>
    public var learningSteps: String
    public var learnAheadLimit: Int
    public var relearningSteps: String
    public var isRandomNewContentEnabled: Bool
    public var targetRetention: Double
    public var aiWorkshopDifficulty: String
    public var aiReadingTheme: String
    public var aiReadingDifficulty: String

    public init(
        dailyGoal: Int = 20,
        grammarDailyGoal: Int = 10,
        learningDayResetHour: Int = 4,
        testQuestionCount: Int = 10,
        testTimeLimitMinutes: Int = 10,
        testShuffleQuestions: Bool = true,
        testShuffleOptions: Bool = true,
        testAutoAdvance: Bool = true,
        testPrioritizeWrong: Bool = false,
        testPrioritizeNew: Bool = false,
        testQuestionSource: String = "today",
        testWrongAnswerRemovalThreshold: Int = 0,
        testContentType: String = "mixed",
        testSelectedWordLevels: Set<String> = ["N5", "N4", "N3", "N2", "N1"],
        testSelectedGrammarLevels: Set<String> = ["N5", "N4", "N3", "N2", "N1"],
        learningSteps: String = "1 10",
        learnAheadLimit: Int = 20,
        relearningSteps: String = "1 10",
        isRandomNewContentEnabled: Bool = true,
        targetRetention: Double = 0.9,
        aiWorkshopDifficulty: String = "N5",
        aiReadingTheme: String = "日常生活",
        aiReadingDifficulty: String = "N5"
    ) {
        self.dailyGoal = dailyGoal
        self.grammarDailyGoal = grammarDailyGoal
        self.learningDayResetHour = learningDayResetHour
        self.testQuestionCount = testQuestionCount
        self.testTimeLimitMinutes = testTimeLimitMinutes
        self.testShuffleQuestions = testShuffleQuestions
        self.testShuffleOptions = testShuffleOptions
        self.testAutoAdvance = testAutoAdvance
        self.testPrioritizeWrong = testPrioritizeWrong
        self.testPrioritizeNew = testPrioritizeNew
        self.testQuestionSource = testQuestionSource
        self.testWrongAnswerRemovalThreshold = testWrongAnswerRemovalThreshold
        self.testContentType = testContentType
        self.testSelectedWordLevels = testSelectedWordLevels
        self.testSelectedGrammarLevels = testSelectedGrammarLevels
        self.learningSteps = learningSteps
        self.learnAheadLimit = learnAheadLimit
        self.relearningSteps = relearningSteps
        self.isRandomNewContentEnabled = isRandomNewContentEnabled
        self.targetRetention = targetRetention
        self.aiWorkshopDifficulty = aiWorkshopDifficulty
        self.aiReadingTheme = aiReadingTheme
        self.aiReadingDifficulty = aiReadingDifficulty
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.dailyGoal = try container.decodeIfPresent(Int.self, forKey: .dailyGoal) ?? 20
        self.grammarDailyGoal = try container.decodeIfPresent(Int.self, forKey: .grammarDailyGoal) ?? 10
        self.learningDayResetHour = try container.decodeIfPresent(Int.self, forKey: .learningDayResetHour) ?? 4
        self.testQuestionCount = try container.decodeIfPresent(Int.self, forKey: .testQuestionCount) ?? 10
        self.testTimeLimitMinutes = try container.decodeIfPresent(Int.self, forKey: .testTimeLimitMinutes) ?? 10
        self.testShuffleQuestions = try container.decodeIfPresent(Bool.self, forKey: .testShuffleQuestions) ?? true
        self.testShuffleOptions = try container.decodeIfPresent(Bool.self, forKey: .testShuffleOptions) ?? true
        self.testAutoAdvance = try container.decodeIfPresent(Bool.self, forKey: .testAutoAdvance) ?? true
        self.testPrioritizeWrong = try container.decodeIfPresent(Bool.self, forKey: .testPrioritizeWrong) ?? false
        self.testPrioritizeNew = try container.decodeIfPresent(Bool.self, forKey: .testPrioritizeNew) ?? false
        self.testQuestionSource = try container.decodeIfPresent(String.self, forKey: .testQuestionSource) ?? "today"
        self.testWrongAnswerRemovalThreshold = try container.decodeIfPresent(Int.self, forKey: .testWrongAnswerRemovalThreshold) ?? 0
        self.testContentType = try container.decodeIfPresent(String.self, forKey: .testContentType) ?? "mixed"
        self.testSelectedWordLevels = try container.decodeIfPresent(Set<String>.self, forKey: .testSelectedWordLevels) ?? ["N5", "N4", "N3", "N2", "N1"]
        self.testSelectedGrammarLevels = try container.decodeIfPresent(Set<String>.self, forKey: .testSelectedGrammarLevels) ?? ["N5", "N4", "N3", "N2", "N1"]
        self.learningSteps = try container.decodeIfPresent(String.self, forKey: .learningSteps) ?? "1 10"
        self.learnAheadLimit = try container.decodeIfPresent(Int.self, forKey: .learnAheadLimit) ?? 20
        self.relearningSteps = try container.decodeIfPresent(String.self, forKey: .relearningSteps) ?? "1 10"
        self.isRandomNewContentEnabled = try container.decodeIfPresent(Bool.self, forKey: .isRandomNewContentEnabled) ?? true
        self.targetRetention = try container.decodeIfPresent(Double.self, forKey: .targetRetention) ?? 0.9
        self.aiWorkshopDifficulty = try container.decodeIfPresent(String.self, forKey: .aiWorkshopDifficulty) ?? "N5"
        self.aiReadingTheme = try container.decodeIfPresent(String.self, forKey: .aiReadingTheme) ?? "日常生活"
        self.aiReadingDifficulty = try container.decodeIfPresent(String.self, forKey: .aiReadingDifficulty) ?? "N5"
    }
}

/// 单词学习进度导出模型
public struct BackupWordProgress: Codable, Sendable, Equatable {
    public let wordId: Int
    public let srsLevel: Int
    public let stability: Double
    public let difficulty: Double
    public let interval: Int
    public let nextReviewDate: Int64
    public let isFavorite: Bool
    public let isSkipped: Bool
    public let isDeleted: Bool
    public let deletedTime: Int64
    public let lastModifiedTime: Int64
    public let lastReviewedDate: Int64?
    public let firstLearnedDate: Int64?
    public let type: Int
    public let rawId: String

    public init(
        wordId: Int,
        srsLevel: Int,
        stability: Double = 0,
        difficulty: Double = 0,
        interval: Int,
        nextReviewDate: Int64,
        isFavorite: Bool,
        isSkipped: Bool,
        isDeleted: Bool = false,
        deletedTime: Int64 = 0,
        lastModifiedTime: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        lastReviewedDate: Int64? = nil,
        firstLearnedDate: Int64? = nil,
        type: Int = 0,
        rawId: String
    ) {
        self.wordId = wordId
        self.srsLevel = srsLevel
        self.stability = stability
        self.difficulty = difficulty
        self.interval = interval
        self.nextReviewDate = nextReviewDate
        self.isFavorite = isFavorite
        self.isSkipped = isSkipped
        self.isDeleted = isDeleted
        self.deletedTime = deletedTime
        self.lastModifiedTime = lastModifiedTime
        self.lastReviewedDate = lastReviewedDate
        self.firstLearnedDate = firstLearnedDate
        self.type = type
        self.rawId = rawId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.wordId = try container.decode(Int.self, forKey: .wordId)
        self.srsLevel = try container.decode(Int.self, forKey: .srsLevel)
        self.stability = try container.decodeIfPresent(Double.self, forKey: .stability) ?? 0
        self.difficulty = try container.decodeIfPresent(Double.self, forKey: .difficulty) ?? 0
        self.interval = try container.decode(Int.self, forKey: .interval)
        self.nextReviewDate = try container.decode(Int64.self, forKey: .nextReviewDate)
        self.isFavorite = try container.decode(Bool.self, forKey: .isFavorite)
        self.isSkipped = try container.decode(Bool.self, forKey: .isSkipped)
        self.isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        self.deletedTime = try container.decodeIfPresent(Int64.self, forKey: .deletedTime) ?? 0
        self.lastModifiedTime = try container.decodeIfPresent(Int64.self, forKey: .lastModifiedTime) ?? 0
        self.lastReviewedDate = try container.decodeIfPresent(Int64.self, forKey: .lastReviewedDate)
        self.firstLearnedDate = try container.decodeIfPresent(Int64.self, forKey: .firstLearnedDate)
        self.type = try container.decodeIfPresent(Int.self, forKey: .type) ?? 0
        self.rawId = try container.decode(String.self, forKey: .rawId)
    }
}

/// 语法学习进度导出模型
public struct BackupGrammarProgress: Codable, Sendable, Equatable {
    public let grammarId: Int
    public let srsLevel: Int
    public let stability: Double
    public let difficulty: Double
    public let interval: Int
    public let nextReviewDate: Int64
    public let isFavorite: Bool
    public let isSkipped: Bool
    public let isDeleted: Bool
    public let deletedTime: Int64
    public let lastModifiedTime: Int64
    public let lastReviewedDate: Int64?
    public let firstLearnedDate: Int64?
    public let type: Int
    public let uuid: String?
    public let rawId: String

    public init(
        grammarId: Int,
        srsLevel: Int,
        stability: Double = 0,
        difficulty: Double = 0,
        interval: Int,
        nextReviewDate: Int64,
        isFavorite: Bool,
        isSkipped: Bool = false,
        isDeleted: Bool = false,
        deletedTime: Int64 = 0,
        lastModifiedTime: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        lastReviewedDate: Int64? = nil,
        firstLearnedDate: Int64? = nil,
        type: Int = 0,
        uuid: String? = nil,
        rawId: String
    ) {
        self.grammarId = grammarId
        self.srsLevel = srsLevel
        self.stability = stability
        self.difficulty = difficulty
        self.interval = interval
        self.nextReviewDate = nextReviewDate
        self.isFavorite = isFavorite
        self.isSkipped = isSkipped
        self.isDeleted = isDeleted
        self.deletedTime = deletedTime
        self.lastModifiedTime = lastModifiedTime
        self.lastReviewedDate = lastReviewedDate
        self.firstLearnedDate = firstLearnedDate
        self.type = type
        self.uuid = uuid
        self.rawId = rawId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.grammarId = try container.decode(Int.self, forKey: .grammarId)
        self.srsLevel = try container.decode(Int.self, forKey: .srsLevel)
        self.stability = try container.decodeIfPresent(Double.self, forKey: .stability) ?? 0
        self.difficulty = try container.decodeIfPresent(Double.self, forKey: .difficulty) ?? 0
        self.interval = try container.decode(Int.self, forKey: .interval)
        self.nextReviewDate = try container.decode(Int64.self, forKey: .nextReviewDate)
        self.isFavorite = try container.decode(Bool.self, forKey: .isFavorite)
        self.isSkipped = try container.decodeIfPresent(Bool.self, forKey: .isSkipped) ?? false
        self.isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        self.deletedTime = try container.decodeIfPresent(Int64.self, forKey: .deletedTime) ?? 0
        self.lastModifiedTime = try container.decodeIfPresent(Int64.self, forKey: .lastModifiedTime) ?? 0
        self.lastReviewedDate = try container.decodeIfPresent(Int64.self, forKey: .lastReviewedDate)
        self.firstLearnedDate = try container.decodeIfPresent(Int64.self, forKey: .firstLearnedDate)
        self.type = try container.decodeIfPresent(Int.self, forKey: .type) ?? 0
        self.uuid = try container.decodeIfPresent(String.self, forKey: .uuid)
        self.rawId = try container.decode(String.self, forKey: .rawId)
    }
}

/// 单词错题导出条目
public struct BackupWrongAnswerItem: Codable, Sendable, Equatable {
    public let wordId: Int
    public let timestamp: Int64
    public let testMode: String?
    public let userAnswer: String?
    public let correctAnswer: String?
    public let uuid: String?
    public let isDeleted: Bool
    public let deletedTime: Int64
    public let lastModifiedTime: Int64
    public let rawId: String

    public init(
        wordId: Int,
        timestamp: Int64,
        testMode: String? = nil,
        userAnswer: String? = nil,
        correctAnswer: String? = nil,
        uuid: String? = nil,
        isDeleted: Bool = false,
        deletedTime: Int64 = 0,
        lastModifiedTime: Int64 = 0,
        rawId: String
    ) {
        self.wordId = wordId
        self.timestamp = timestamp
        self.testMode = testMode
        self.userAnswer = userAnswer
        self.correctAnswer = correctAnswer
        self.uuid = uuid
        self.isDeleted = isDeleted
        self.deletedTime = deletedTime
        self.lastModifiedTime = lastModifiedTime
        self.rawId = rawId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.wordId = try container.decode(Int.self, forKey: .wordId)
        self.timestamp = try container.decode(Int64.self, forKey: .timestamp)
        self.testMode = try container.decodeIfPresent(String.self, forKey: .testMode)
        self.userAnswer = try container.decodeIfPresent(String.self, forKey: .userAnswer)
        self.correctAnswer = try container.decodeIfPresent(String.self, forKey: .correctAnswer)
        self.uuid = try container.decodeIfPresent(String.self, forKey: .uuid)
        self.isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        self.deletedTime = try container.decodeIfPresent(Int64.self, forKey: .deletedTime) ?? 0
        self.lastModifiedTime = try container.decodeIfPresent(Int64.self, forKey: .lastModifiedTime) ?? 0
        self.rawId = try container.decode(String.self, forKey: .rawId)
    }
}

/// 语法错题导出条目
public struct BackupGrammarWrongAnswerItem: Codable, Sendable, Equatable {
    public let grammarId: Int
    public let timestamp: Int64
    public let testMode: String?
    public let userAnswer: String?
    public let correctAnswer: String?
    public let uuid: String?
    public let isDeleted: Bool
    public let deletedTime: Int64
    public let lastModifiedTime: Int64
    public let rawId: String

    public init(
        grammarId: Int,
        timestamp: Int64,
        testMode: String? = nil,
        userAnswer: String? = nil,
        correctAnswer: String? = nil,
        uuid: String? = nil,
        isDeleted: Bool = false,
        deletedTime: Int64 = 0,
        lastModifiedTime: Int64 = 0,
        rawId: String
    ) {
        self.grammarId = grammarId
        self.timestamp = timestamp
        self.testMode = testMode
        self.userAnswer = userAnswer
        self.correctAnswer = correctAnswer
        self.uuid = uuid
        self.isDeleted = isDeleted
        self.deletedTime = deletedTime
        self.lastModifiedTime = lastModifiedTime
        self.rawId = rawId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.grammarId = try container.decode(Int.self, forKey: .grammarId)
        self.timestamp = try container.decode(Int64.self, forKey: .timestamp)
        self.testMode = try container.decodeIfPresent(String.self, forKey: .testMode)
        self.userAnswer = try container.decodeIfPresent(String.self, forKey: .userAnswer)
        self.correctAnswer = try container.decodeIfPresent(String.self, forKey: .correctAnswer)
        self.uuid = try container.decodeIfPresent(String.self, forKey: .uuid)
        self.isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        self.deletedTime = try container.decodeIfPresent(Int64.self, forKey: .deletedTime) ?? 0
        self.lastModifiedTime = try container.decodeIfPresent(Int64.self, forKey: .lastModifiedTime) ?? 0
        self.rawId = try container.decode(String.self, forKey: .rawId)
    }
}

/// 错题本集合
public struct BackupWrongAnswersData: Codable, Sendable, Equatable {
    public let words: [BackupWrongAnswerItem]
    public let grammars: [BackupGrammarWrongAnswerItem]

    public init(words: [BackupWrongAnswerItem] = [], grammars: [BackupGrammarWrongAnswerItem] = []) {
        self.words = words
        self.grammars = grammars
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.words = try container.decodeIfPresent([BackupWrongAnswerItem].self, forKey: .words) ?? []
        self.grammars = try container.decodeIfPresent([BackupGrammarWrongAnswerItem].self, forKey: .grammars) ?? []
    }
}

/// 测验记录导出条目
public struct BackupTestRecordItem: Codable, Sendable, Equatable {
    public let date: Int64
    public let totalQuestions: Int
    public let correctAnswers: Int
    public let testMode: String
    public let timestamp: Int64
    public let uuid: String?
    public let isDeleted: Bool
    public let deletedTime: Int64
    public let lastModifiedTime: Int64

    public init(
        date: Int64,
        totalQuestions: Int,
        correctAnswers: Int,
        testMode: String,
        timestamp: Int64,
        uuid: String? = nil,
        isDeleted: Bool = false,
        deletedTime: Int64 = 0,
        lastModifiedTime: Int64 = 0
    ) {
        self.date = date
        self.totalQuestions = totalQuestions
        self.correctAnswers = correctAnswers
        self.testMode = testMode
        self.timestamp = timestamp
        self.uuid = uuid
        self.isDeleted = isDeleted
        self.deletedTime = deletedTime
        self.lastModifiedTime = lastModifiedTime
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.date = try container.decode(Int64.self, forKey: .date)
        self.totalQuestions = try container.decode(Int.self, forKey: .totalQuestions)
        self.correctAnswers = try container.decode(Int.self, forKey: .correctAnswers)
        self.testMode = try container.decode(String.self, forKey: .testMode)
        self.timestamp = try container.decode(Int64.self, forKey: .timestamp)
        self.uuid = try container.decodeIfPresent(String.self, forKey: .uuid)
        self.isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        self.deletedTime = try container.decodeIfPresent(Int64.self, forKey: .deletedTime) ?? 0
        self.lastModifiedTime = try container.decodeIfPresent(Int64.self, forKey: .lastModifiedTime) ?? 0
    }
}

/// 每日学习记录导出条目
public struct BackupStudyRecordItem: Codable, Sendable, Equatable {
    public let date: Int64
    public let learnedWords: Int
    public let learnedGrammars: Int
    public let reviewedWords: Int
    public let reviewedGrammars: Int
    public let skippedWords: Int
    public let skippedGrammars: Int
    public let testCount: Int
    public let timestamp: Int64
    public let isDeleted: Bool
    public let deletedTime: Int64
    public let lastModifiedTime: Int64

    public init(
        date: Int64,
        learnedWords: Int = 0,
        learnedGrammars: Int = 0,
        reviewedWords: Int = 0,
        reviewedGrammars: Int = 0,
        skippedWords: Int = 0,
        skippedGrammars: Int = 0,
        testCount: Int = 0,
        timestamp: Int64,
        isDeleted: Bool = false,
        deletedTime: Int64 = 0,
        lastModifiedTime: Int64 = 0
    ) {
        self.date = date
        self.learnedWords = learnedWords
        self.learnedGrammars = learnedGrammars
        self.reviewedWords = reviewedWords
        self.reviewedGrammars = reviewedGrammars
        self.skippedWords = skippedWords
        self.skippedGrammars = skippedGrammars
        self.testCount = testCount
        self.timestamp = timestamp
        self.isDeleted = isDeleted
        self.deletedTime = deletedTime
        self.lastModifiedTime = lastModifiedTime
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.date = try container.decode(Int64.self, forKey: .date)
        self.learnedWords = try container.decodeIfPresent(Int.self, forKey: .learnedWords) ?? 0
        self.learnedGrammars = try container.decodeIfPresent(Int.self, forKey: .learnedGrammars) ?? 0
        self.reviewedWords = try container.decodeIfPresent(Int.self, forKey: .reviewedWords) ?? 0
        self.reviewedGrammars = try container.decodeIfPresent(Int.self, forKey: .reviewedGrammars) ?? 0
        self.skippedWords = try container.decodeIfPresent(Int.self, forKey: .skippedWords) ?? 0
        self.skippedGrammars = try container.decodeIfPresent(Int.self, forKey: .skippedGrammars) ?? 0
        self.testCount = try container.decodeIfPresent(Int.self, forKey: .testCount) ?? 0
        self.timestamp = try container.decodeIfPresent(Int64.self, forKey: .timestamp) ?? 0
        self.isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        self.deletedTime = try container.decodeIfPresent(Int64.self, forKey: .deletedTime) ?? 0
        self.lastModifiedTime = try container.decodeIfPresent(Int64.self, forKey: .lastModifiedTime) ?? 0
    }
}

/// 收藏题目导出条目
public struct BackupFavoriteQuestionItem: Codable, Sendable, Equatable {
    public let id: Int
    public let grammarId: Int?
    public let jsonId: String?
    public let questionType: String
    public let questionText: String
    public let optionsJson: String
    public let correctAnswer: String
    public let explanation: String?
    public let timestamp: Int64

    public init(
        id: Int,
        grammarId: Int? = nil,
        jsonId: String? = nil,
        questionType: String,
        questionText: String,
        optionsJson: String,
        correctAnswer: String,
        explanation: String? = nil,
        timestamp: Int64
    ) {
        self.id = id
        self.grammarId = grammarId
        self.jsonId = jsonId
        self.questionType = questionType
        self.questionText = questionText
        self.optionsJson = optionsJson
        self.correctAnswer = correctAnswer
        self.explanation = explanation
        self.timestamp = timestamp
    }
}

/// 备份中的用户数据主体
public struct BackupUserData: Codable, Sendable, Equatable {
    public var profile: BackupUserProfile
    public var settings: BackupExportSettings?
    public var wordProgress: [BackupWordProgress]
    public var grammarProgress: [BackupGrammarProgress]
    public var favoriteQuestions: [BackupFavoriteQuestionItem]
    public var wrongAnswers: BackupWrongAnswersData
    public var testRecords: [BackupTestRecordItem]
    public var studyRecords: [BackupStudyRecordItem]
    public var todaySkippedWordIds: String?
    public var studyStreak: Int?
    public var testStreak: Int?
    public var lastTestDate: String?
    public var maxTestStreak: Int?
    public var totalStudyDays: Int?

    public init(
        profile: BackupUserProfile,
        settings: BackupExportSettings? = nil,
        wordProgress: [BackupWordProgress] = [],
        grammarProgress: [BackupGrammarProgress] = [],
        favoriteQuestions: [BackupFavoriteQuestionItem] = [],
        wrongAnswers: BackupWrongAnswersData = BackupWrongAnswersData(),
        testRecords: [BackupTestRecordItem] = [],
        studyRecords: [BackupStudyRecordItem] = [],
        todaySkippedWordIds: String? = nil,
        studyStreak: Int? = nil,
        testStreak: Int? = nil,
        lastTestDate: String? = nil,
        maxTestStreak: Int? = nil,
        totalStudyDays: Int? = nil
    ) {
        self.profile = profile
        self.settings = settings
        self.wordProgress = wordProgress
        self.grammarProgress = grammarProgress
        self.favoriteQuestions = favoriteQuestions
        self.wrongAnswers = wrongAnswers
        self.testRecords = testRecords
        self.studyRecords = studyRecords
        self.todaySkippedWordIds = todaySkippedWordIds
        self.studyStreak = studyStreak
        self.testStreak = testStreak
        self.lastTestDate = lastTestDate
        self.maxTestStreak = maxTestStreak
        self.totalStudyDays = totalStudyDays
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.profile = try container.decodeIfPresent(BackupUserProfile.self, forKey: .profile)
            ?? BackupUserProfile(userId: "default_user")
        self.settings = try container.decodeIfPresent(BackupExportSettings.self, forKey: .settings)
        self.wordProgress = try container.decodeIfPresent([BackupWordProgress].self, forKey: .wordProgress) ?? []
        self.grammarProgress = try container.decodeIfPresent([BackupGrammarProgress].self, forKey: .grammarProgress) ?? []
        self.favoriteQuestions = try container.decodeIfPresent([BackupFavoriteQuestionItem].self, forKey: .favoriteQuestions) ?? []
        self.wrongAnswers = try container.decodeIfPresent(BackupWrongAnswersData.self, forKey: .wrongAnswers) ?? BackupWrongAnswersData()
        self.testRecords = try container.decodeIfPresent([BackupTestRecordItem].self, forKey: .testRecords) ?? []
        self.studyRecords = try container.decodeIfPresent([BackupStudyRecordItem].self, forKey: .studyRecords) ?? []
        self.todaySkippedWordIds = try container.decodeIfPresent(String.self, forKey: .todaySkippedWordIds)
        self.studyStreak = try container.decodeIfPresent(Int.self, forKey: .studyStreak)
        self.testStreak = try container.decodeIfPresent(Int.self, forKey: .testStreak)
        self.lastTestDate = try container.decodeIfPresent(String.self, forKey: .lastTestDate)
        self.maxTestStreak = try container.decodeIfPresent(Int.self, forKey: .maxTestStreak)
        self.totalStudyDays = try container.decodeIfPresent(Int.self, forKey: .totalStudyDays)
    }
}

/// 完整的导出数据结构
public struct NemoExportData: Codable, Sendable, Equatable {
    public var exportInfo: BackupExportInfo
    public var userData: BackupUserData

    public init(exportInfo: BackupExportInfo, userData: BackupUserData) {
        self.exportInfo = exportInfo
        self.userData = userData
    }
}
