import Foundation

/// 备份数据校验异常
public enum BackupValidationError: LocalizedError, Sendable {
    case unsupportedVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return "不支持的备份版本: \(version)（当前支持: 2）"
        }
    }
}

/// 备份数据清洗与校验结果
public struct BackupValidationResult: Sendable {
    public let data: NemoExportData
    public let skippedWordCount: Int
    public let skippedGrammarCount: Int
    public let settingsFixedCount: Int
    public let warnings: [String]

    public func toSummary() -> String {
        var parts: [String] = []
        if skippedWordCount > 0 {
            parts.append("跳过 \(skippedWordCount) 条异常单词记录")
        }
        if skippedGrammarCount > 0 {
            parts.append("跳过 \(skippedGrammarCount) 条异常语法记录")
        }
        if settingsFixedCount > 0 {
            parts.append("修正 \(settingsFixedCount) 项异常设置")
        }
        return parts.joined(separator: "，")
    }
}

/// 备份数据校验与清洗器
public enum BackupValidator {
    private static let supportedVersions: Set<Int> = [2]

    private static var maxFutureMillis: Int64 {
        Int64(Date().timeIntervalSince1970 * 1000) + 365 * 24 * 60 * 60 * 1000
    }

    /// 校验导出数据的版本号
    public static func validateVersion(_ exportData: NemoExportData) throws {
        let version = exportData.exportInfo.version
        guard supportedVersions.contains(version) else {
            throw BackupValidationError.unsupportedVersion(version)
        }
    }

    /// 全面校验并清洗导出数据
    public static func validate(_ exportData: NemoExportData) throws -> BackupValidationResult {
        try validateVersion(exportData)

        var settingsFixedCount = 0
        var warnings: [String] = []

        var cleanedSettings: BackupExportSettings? = nil
        if let settings = exportData.userData.settings {
            let (validated, fixed) = validateSettings(settings)
            cleanedSettings = validated
            settingsFixedCount = fixed
            if fixed > 0 {
                warnings.append("\(fixed) 项设置值超出合理范围，已回退为默认值")
            }
        }

        let (cleanedWords, skippedWords) = validateWordProgress(exportData.userData.wordProgress)
        if skippedWords > 0 {
            warnings.append("\(skippedWords) 条单词学习记录存在异常数据，已跳过")
        }

        let (cleanedGrammars, skippedGrammars) = validateGrammarProgress(exportData.userData.grammarProgress)
        if skippedGrammars > 0 {
            warnings.append("\(skippedGrammars) 条语法学习记录存在异常数据，已跳过")
        }

        var cleanedUserData = exportData.userData
        cleanedUserData.settings = cleanedSettings
        cleanedUserData.wordProgress = cleanedWords
        cleanedUserData.grammarProgress = cleanedGrammars

        var cleanedExport = exportData
        cleanedExport.userData = cleanedUserData

        return BackupValidationResult(
            data: cleanedExport,
            skippedWordCount: skippedWords,
            skippedGrammarCount: skippedGrammars,
            settingsFixedCount: settingsFixedCount,
            warnings: warnings
        )
    }

    private static func validateSettings(_ settings: BackupExportSettings) -> (BackupExportSettings, Int) {
        var fixedCount = 0

        func clamp<T: Comparable>(_ value: T, min minVal: T, max maxVal: T, default defaultVal: T) -> T {
            if value >= minVal && value <= maxVal {
                return value
            }
            fixedCount += 1
            return defaultVal
        }

        var cleaned = settings
        cleaned.dailyGoal = clamp(settings.dailyGoal, min: 1, max: 500, default: 50)
        cleaned.grammarDailyGoal = clamp(settings.grammarDailyGoal, min: 1, max: 500, default: 10)
        cleaned.learningDayResetHour = clamp(settings.learningDayResetHour, min: 0, max: 23, default: 4)
        cleaned.testQuestionCount = clamp(settings.testQuestionCount, min: 1, max: 100, default: 10)
        cleaned.testTimeLimitMinutes = clamp(settings.testTimeLimitMinutes, min: 1, max: 60, default: 10)
        cleaned.learnAheadLimit = clamp(settings.learnAheadLimit, min: 0, max: 1440, default: 20)
        cleaned.targetRetention = clamp(settings.targetRetention, min: 0.5, max: 1.0, default: 0.9)

        return (cleaned, fixedCount)
    }

    private static func validateWordProgress(_ words: [BackupWordProgress]) -> ([BackupWordProgress], Int) {
        let maxFuture = maxFutureMillis
        var valid: [BackupWordProgress] = []
        valid.reserveCapacity(words.count)
        var skipped = 0

        for word in words {
            if !isProgressValid(
                stability: word.stability,
                difficulty: word.difficulty,
                interval: word.interval,
                nextReviewDate: word.nextReviewDate,
                lastModifiedTime: word.lastModifiedTime,
                srsLevel: word.srsLevel,
                maxFuture: maxFuture
            ) {
                skipped += 1
                continue
            }
            valid.append(word)
        }

        return (valid, skipped)
    }

    private static func validateGrammarProgress(_ grammars: [BackupGrammarProgress]) -> ([BackupGrammarProgress], Int) {
        let maxFuture = maxFutureMillis
        var valid: [BackupGrammarProgress] = []
        valid.reserveCapacity(grammars.count)
        var skipped = 0

        for grammar in grammars {
            if !isProgressValid(
                stability: grammar.stability,
                difficulty: grammar.difficulty,
                interval: grammar.interval,
                nextReviewDate: grammar.nextReviewDate,
                lastModifiedTime: grammar.lastModifiedTime,
                srsLevel: grammar.srsLevel,
                maxFuture: maxFuture
            ) {
                skipped += 1
                continue
            }
            valid.append(grammar)
        }

        return (valid, skipped)
    }

    private static func isProgressValid(
        stability: Double,
        difficulty: Double,
        interval: Int,
        nextReviewDate: Int64,
        lastModifiedTime: Int64,
        srsLevel: Int,
        maxFuture: Int64
    ) -> Bool {
        guard stability.isFinite, difficulty.isFinite else { return false }
        if stability < 0 { return false }
        if difficulty < 0 { return false }
        if interval < 0 { return false }
        if srsLevel < 0 { return false }
        if lastModifiedTime < 0 { return false }
        if nextReviewDate < 0 { return false }
        if nextReviewDate > maxFuture { return false }
        return true
    }
}
