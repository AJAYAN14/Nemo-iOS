import Foundation

/// 积压期新词投放策略
public enum BacklogNewItemStrategy: String, CaseIterable, Identifiable, Sendable, Hashable {
    /// 微量尝鲜（穿插 2~3 个新词）
    case taste = "taste"
    /// 纯复习优先（暂停新词，全力清理积压）
    case reviewOnly = "review_only"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .taste: return "微量尝鲜"
        case .reviewOnly: return "纯复习优先"
        }
    }

    public var subtitle: String {
        switch self {
        case .taste: return "穿插 2~3 词新知，保持新鲜感"
        case .reviewOnly: return "暂停新词，全力冲刺清偿旧账"
        }
    }
}

/// 顽固卡片（Leech）防爆触发后的处置策略
public enum LeechAction: String, CaseIterable, Identifiable, Sendable, Hashable {
    /// 冻结卡片（移出复习，标记跳过）
    case skip = "skip"
    /// 埋藏今日（今日不再提示，明日自动回归）
    case buryToday = "bury_today"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .skip: return "冻结卡片"
        case .buryToday: return "埋藏今日"
        }
    }

    public var subtitle: String {
        switch self {
        case .skip: return "彻底移出复习，沉淀至复学清单"
        case .buryToday: return "今日不再提示，明日自动回归"
        }
    }
}

/// 记忆算法全量配置快照模型
public struct MemoryAlgorithmSettings: Equatable, Sendable {
    /// 目标保留率（0.70 ~ 0.99，默认 0.90）
    public var targetRetention: Double
    /// 新卡片初学阶梯（空格分隔分钟字符串，默认 "1 10"）
    public var learningSteps: String
    /// 遗忘重学阶梯（空格分隔分钟字符串，默认 "1 10"）
    public var relearningSteps: String
    /// 单组微会话容量（5 ~ 100，默认 20）
    public var sessionBatchSize: Int
    /// 每日复习上限（0 表示不设限制，范围 0 ~ 500，默认 0）
    public var maxDailyReviews: Int
    /// 积压期新词策略（默认 .taste）
    public var backlogNewItemStrategy: BacklogNewItemStrategy
    /// 顽固卡片判定阈值（1 ~ 12，默认 5）
    public var leechThreshold: Int
    /// 顽固卡片处置行为（默认 .skip）
    public var leechAction: LeechAction
    /// 提前复习容差窗口（0 ~ 60 分钟，默认 20）
    public var learnAheadLimitMinutes: Int

    public static let defaultSettings = MemoryAlgorithmSettings(
        targetRetention: 0.90,
        learningSteps: "1 10",
        relearningSteps: "1 10",
        sessionBatchSize: 20,
        maxDailyReviews: 0,
        backlogNewItemStrategy: .taste,
        leechThreshold: 5,
        leechAction: .skip,
        learnAheadLimitMinutes: 20
    )

    public init(
        targetRetention: Double = 0.90,
        learningSteps: String = "1 10",
        relearningSteps: String = "1 10",
        sessionBatchSize: Int = 20,
        maxDailyReviews: Int = 0,
        backlogNewItemStrategy: BacklogNewItemStrategy = .taste,
        leechThreshold: Int = 5,
        leechAction: LeechAction = .skip,
        learnAheadLimitMinutes: Int = 20
    ) {
        self.targetRetention = min(max(targetRetention, 0.70), 0.99)
        let trimmedLearning = learningSteps.trimmingCharacters(in: .whitespacesAndNewlines)
        self.learningSteps = trimmedLearning.isEmpty ? "1 10" : trimmedLearning
        let trimmedRelearning = relearningSteps.trimmingCharacters(in: .whitespacesAndNewlines)
        self.relearningSteps = trimmedRelearning.isEmpty ? "1 10" : trimmedRelearning
        self.sessionBatchSize = min(max(sessionBatchSize, 5), 100)
        self.maxDailyReviews = max(maxDailyReviews, 0)
        self.backlogNewItemStrategy = backlogNewItemStrategy
        self.leechThreshold = min(max(leechThreshold, 1), 12)
        self.leechAction = leechAction
        self.learnAheadLimitMinutes = min(max(learnAheadLimitMinutes, 0), 60)
    }

    /// 判断当前配置是否与系统默认推荐值完全一致
    public var isDefault: Bool {
        Int((targetRetention * 100).rounded()) == 90 &&
        normalizedStepsString(learningSteps) == "1 10" &&
        normalizedStepsString(relearningSteps) == "1 10" &&
        sessionBatchSize == 20 &&
        maxDailyReviews == 0 &&
        backlogNewItemStrategy == .taste &&
        leechThreshold == 5 &&
        leechAction == .skip &&
        learnAheadLimitMinutes == 20
    }

    /// 比较两份配置是否存在用户可感知的实质差异
    public func hasChanges(comparedTo other: MemoryAlgorithmSettings) -> Bool {
        Int((targetRetention * 100).rounded()) != Int((other.targetRetention * 100).rounded()) ||
        normalizedStepsString(learningSteps) != normalizedStepsString(other.learningSteps) ||
        normalizedStepsString(relearningSteps) != normalizedStepsString(other.relearningSteps) ||
        sessionBatchSize != other.sessionBatchSize ||
        maxDailyReviews != other.maxDailyReviews ||
        backlogNewItemStrategy != other.backlogNewItemStrategy ||
        leechThreshold != other.leechThreshold ||
        leechAction != other.leechAction ||
        learnAheadLimitMinutes != other.learnAheadLimitMinutes
    }

    private func normalizedStepsString(_ raw: String) -> String {
        MemoryAlgorithmConfig.parseSteps(raw).map(String.init).joined(separator: " ")
    }
}

/// 记忆算法配置持久化读写与辅助解析器
public enum MemoryAlgorithmConfig {
    public enum Keys {
        public static let targetRetention = "settings_fsrs_target_retention"
        public static let learningSteps = "settings_learning_steps"
        public static let relearningSteps = "settings_relearning_steps"
        public static let sessionBatchSize = "settings_session_batch_size"
        public static let maxDailyReviews = "settings_max_daily_reviews"
        public static let backlogStrategy = "settings_backlog_new_item_strategy"
        public static let leechThreshold = "settings_leech_threshold"
        public static let leechAction = "settings_leech_action"
        public static let learnAheadLimit = "settings_learn_ahead_limit"
    }

    /// 从指定 UserDefaults 加载全量记忆算法配置
    public static func load(from defaults: UserDefaults = .standard) -> MemoryAlgorithmSettings {
        let defaultsObj = defaults
        let retention: Double
        if defaultsObj.object(forKey: Keys.targetRetention) != nil {
            retention = defaultsObj.double(forKey: Keys.targetRetention)
        } else {
            retention = MemoryAlgorithmSettings.defaultSettings.targetRetention
        }

        let learningSteps = defaultsObj.string(forKey: Keys.learningSteps)
            ?? MemoryAlgorithmSettings.defaultSettings.learningSteps
        let relearningSteps = defaultsObj.string(forKey: Keys.relearningSteps)
            ?? MemoryAlgorithmSettings.defaultSettings.relearningSteps

        let batchSize: Int
        if defaultsObj.object(forKey: Keys.sessionBatchSize) != nil {
            batchSize = defaultsObj.integer(forKey: Keys.sessionBatchSize)
        } else {
            batchSize = MemoryAlgorithmSettings.defaultSettings.sessionBatchSize
        }

        let maxReviews: Int
        if defaultsObj.object(forKey: Keys.maxDailyReviews) != nil {
            maxReviews = defaultsObj.integer(forKey: Keys.maxDailyReviews)
        } else {
            maxReviews = MemoryAlgorithmSettings.defaultSettings.maxDailyReviews
        }

        let strategyRaw = defaultsObj.string(forKey: Keys.backlogStrategy) ?? BacklogNewItemStrategy.taste.rawValue
        let strategy = BacklogNewItemStrategy(rawValue: strategyRaw) ?? .taste

        let leechThreshold: Int
        if defaultsObj.object(forKey: Keys.leechThreshold) != nil {
            leechThreshold = defaultsObj.integer(forKey: Keys.leechThreshold)
        } else {
            leechThreshold = MemoryAlgorithmSettings.defaultSettings.leechThreshold
        }

        let actionRaw = defaultsObj.string(forKey: Keys.leechAction) ?? LeechAction.skip.rawValue
        let leechAction = LeechAction(rawValue: actionRaw) ?? .skip

        let learnAhead: Int
        if defaultsObj.object(forKey: Keys.learnAheadLimit) != nil {
            learnAhead = defaultsObj.integer(forKey: Keys.learnAheadLimit)
        } else {
            learnAhead = MemoryAlgorithmSettings.defaultSettings.learnAheadLimitMinutes
        }

        return MemoryAlgorithmSettings(
            targetRetention: retention,
            learningSteps: learningSteps,
            relearningSteps: relearningSteps,
            sessionBatchSize: batchSize,
            maxDailyReviews: maxReviews,
            backlogNewItemStrategy: strategy,
            leechThreshold: leechThreshold,
            leechAction: leechAction,
            learnAheadLimitMinutes: learnAhead
        )
    }

    /// 持久化保存全量记忆算法配置
    public static func save(_ settings: MemoryAlgorithmSettings, to defaults: UserDefaults = .standard) {
        let normalizedLearning = parseSteps(settings.learningSteps).map(String.init).joined(separator: " ")
        let normalizedRelearning = parseSteps(settings.relearningSteps).map(String.init).joined(separator: " ")
        let sanitized = MemoryAlgorithmSettings(
            targetRetention: settings.targetRetention,
            learningSteps: normalizedLearning,
            relearningSteps: normalizedRelearning,
            sessionBatchSize: settings.sessionBatchSize,
            maxDailyReviews: settings.maxDailyReviews,
            backlogNewItemStrategy: settings.backlogNewItemStrategy,
            leechThreshold: settings.leechThreshold,
            leechAction: settings.leechAction,
            learnAheadLimitMinutes: settings.learnAheadLimitMinutes
        )

        defaults.set(sanitized.targetRetention, forKey: Keys.targetRetention)
        defaults.set(sanitized.learningSteps, forKey: Keys.learningSteps)
        defaults.set(sanitized.relearningSteps, forKey: Keys.relearningSteps)
        defaults.set(sanitized.sessionBatchSize, forKey: Keys.sessionBatchSize)
        defaults.set(sanitized.maxDailyReviews, forKey: Keys.maxDailyReviews)
        defaults.set(sanitized.backlogNewItemStrategy.rawValue, forKey: Keys.backlogStrategy)
        defaults.set(sanitized.leechThreshold, forKey: Keys.leechThreshold)
        defaults.set(sanitized.leechAction.rawValue, forKey: Keys.leechAction)
        defaults.set(sanitized.learnAheadLimitMinutes, forKey: Keys.learnAheadLimit)
    }

    /// 解析空格分隔的步长字符串为分钟数组（保底返回 [1, 10]）
    public static func parseSteps(_ raw: String) -> [Int] {
        let parsed = raw
            .split(whereSeparator: { $0.isWhitespace })
            .compactMap { Int($0) }
            .filter { $0 > 0 }
        return parsed.isEmpty ? [1, 10] : parsed
    }

    /// 格式化步长分钟为友好中文标签
    public static func formatStepDuration(minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes) 分钟"
        } else if minutes < 1440 {
            return "\(minutes / 60) 小时"
        } else {
            return "\(minutes / 1440) 天"
        }
    }

    /// 根据目标保留率推算参考记忆半衰期（天）
    public static func estimatedHalfLifeDays(targetRetention: Double) -> Double {
        let r = min(max(targetRetention, 0.70), 0.99)
        let stability = 10.0 * (-log(0.9) / -log(r))
        return min(max(stability, 3.0), 35.0)
    }
}
