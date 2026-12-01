import Foundation

/// 跨端备份补充持久化快照（承载错题记录、测验记录、收藏题目及打卡连续天数元数据）
public struct BackupSupplementalSnapshot: Codable, Sendable, Equatable {
    public var wordWrongAnswers: [BackupWrongAnswerItem]
    public var grammarWrongAnswers: [BackupGrammarWrongAnswerItem]
    public var testRecords: [BackupTestRecordItem]
    public var favoriteQuestions: [BackupFavoriteQuestionItem]
    public var studyRecordExtras: [Int64: BackupStudyRecordExtra]
    public var wordDeletedMeta: [Int: BackupDeletedMeta]
    public var grammarDeletedMeta: [Int: BackupDeletedMeta]
    public var totalStudyDays: Int?
    public var studyStreak: Int?
    public var testStreak: Int?
    public var maxTestStreak: Int?

    public init(
        wordWrongAnswers: [BackupWrongAnswerItem] = [],
        grammarWrongAnswers: [BackupGrammarWrongAnswerItem] = [],
        testRecords: [BackupTestRecordItem] = [],
        favoriteQuestions: [BackupFavoriteQuestionItem] = [],
        studyRecordExtras: [Int64: BackupStudyRecordExtra] = [:],
        wordDeletedMeta: [Int: BackupDeletedMeta] = [:],
        grammarDeletedMeta: [Int: BackupDeletedMeta] = [:],
        totalStudyDays: Int? = nil,
        studyStreak: Int? = nil,
        testStreak: Int? = nil,
        maxTestStreak: Int? = nil
    ) {
        self.wordWrongAnswers = wordWrongAnswers
        self.grammarWrongAnswers = grammarWrongAnswers
        self.testRecords = testRecords
        self.favoriteQuestions = favoriteQuestions
        self.studyRecordExtras = studyRecordExtras
        self.wordDeletedMeta = wordDeletedMeta
        self.grammarDeletedMeta = grammarDeletedMeta
        self.totalStudyDays = totalStudyDays
        self.studyStreak = studyStreak
        self.testStreak = testStreak
        self.maxTestStreak = maxTestStreak
    }
}

/// 每日学习记录的测验与跳过计数补充字段
public struct BackupStudyRecordExtra: Codable, Sendable, Equatable {
    public var skippedWords: Int
    public var skippedGrammars: Int
    public var testCount: Int

    public init(skippedWords: Int = 0, skippedGrammars: Int = 0, testCount: Int = 0) {
        self.skippedWords = skippedWords
        self.skippedGrammars = skippedGrammars
        self.testCount = testCount
    }
}

/// 软删除标记元数据
public struct BackupDeletedMeta: Codable, Sendable, Equatable {
    public var isDeleted: Bool
    public var deletedTime: Int64

    public init(isDeleted: Bool = false, deletedTime: Int64 = 0) {
        self.isDeleted = isDeleted
        self.deletedTime = deletedTime
    }
}

/// 跨端补充备份数据本地存储（线程安全 Actor）
public actor BackupSupplementalStorage {
    public static let shared = BackupSupplementalStorage()

    private let fileManager: FileManager
    private let storageDirectory: URL
    private var cache: BackupSupplementalSnapshot?

    private var snapshotFileURL: URL {
        storageDirectory.appendingPathComponent("supplemental_backup_data.json")
    }

    public init(storageDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let customDir = storageDirectory {
            self.storageDirectory = customDir
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.storageDirectory = appSupport.appendingPathComponent("NemoBackup", isDirectory: true)
        }
    }

    public func loadSnapshot() -> BackupSupplementalSnapshot {
        if let cache {
            return cache
        }
        guard fileManager.fileExists(atPath: snapshotFileURL.path),
              let data = try? Data(contentsOf: snapshotFileURL),
              let decoded = try? JSONDecoder().decode(BackupSupplementalSnapshot.self, from: data) else {
            let empty = BackupSupplementalSnapshot()
            cache = empty
            return empty
        }
        cache = decoded
        return decoded
    }

    public func saveSnapshot(_ snapshot: BackupSupplementalSnapshot) throws {
        if !fileManager.fileExists(atPath: storageDirectory.path) {
            try fileManager.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        }
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: snapshotFileURL, options: [.atomic])
        cache = snapshot
    }

    public func clearAll() {
        cache = nil
        try? fileManager.removeItem(at: snapshotFileURL)
    }
}
