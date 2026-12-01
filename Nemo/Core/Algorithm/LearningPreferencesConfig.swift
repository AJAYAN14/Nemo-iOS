import Foundation

/// 学习设置全局配置中心
///
/// 集中管理每日目标、学习日重置时间、新内容乱序抽取与上次学习模式偏好，
/// 避免各业务模块分散持有键名与默认参数。
public enum LearningPreferencesConfig {
    public enum Keys {
        public static let dailyWordGoal = "settings_daily_word_goal"
        public static let dailyGrammarGoal = "settings_daily_grammar_goal"
        public static let learningDayResetHour = "settings_learning_day_reset_hour"
        public static let isRandomNewContentEnabled = "settings_random_extract_new_content"
        public static let lastLearningMode = "settings_last_learning_mode"
    }

    public enum Defaults {
        public static let dailyWordGoal: Int = 20
        public static let dailyGrammarGoal: Int = 10
        public static let learningDayResetHour: Int = 4
        public static let isRandomNewContentEnabled: Bool = true
        public static let lastLearningModeRaw: String = "word"
    }

    public enum Options {
        public static let wordGoalOptions: [Int] = [5, 10, 20, 30, 50]
        public static let grammarGoalOptions: [Int] = [5, 10, 15, 20, 25]
        public static let resetHourOptions: [(hour: Int, label: String)] = [
            (0, "00:00"),
            (2, "02:00"),
            (4, "04:00"),
            (5, "05:00"),
            (6, "06:00")
        ]
    }

    public static func dailyWordGoal(from defaults: UserDefaults = .standard) -> Int {
        guard defaults.object(forKey: Keys.dailyWordGoal) != nil else {
            return Defaults.dailyWordGoal
        }
        return max(defaults.integer(forKey: Keys.dailyWordGoal), 1)
    }

    public static func dailyGrammarGoal(from defaults: UserDefaults = .standard) -> Int {
        guard defaults.object(forKey: Keys.dailyGrammarGoal) != nil else {
            return Defaults.dailyGrammarGoal
        }
        return max(defaults.integer(forKey: Keys.dailyGrammarGoal), 1)
    }

    public static func learningDayResetHour(from defaults: UserDefaults = .standard) -> Int {
        guard defaults.object(forKey: Keys.learningDayResetHour) != nil else {
            return Defaults.learningDayResetHour
        }
        return min(max(defaults.integer(forKey: Keys.learningDayResetHour), 0), 23)
    }

    public static func isRandomNewContentEnabled(from defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: Keys.isRandomNewContentEnabled) != nil else {
            return Defaults.isRandomNewContentEnabled
        }
        return defaults.bool(forKey: Keys.isRandomNewContentEnabled)
    }

    public static func lastLearningModeRaw(from defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: Keys.lastLearningMode) ?? Defaults.lastLearningModeRaw
    }

    public static func setLastLearningModeRaw(_ raw: String, to defaults: UserDefaults = .standard) {
        defaults.set(raw, forKey: Keys.lastLearningMode)
    }
}
