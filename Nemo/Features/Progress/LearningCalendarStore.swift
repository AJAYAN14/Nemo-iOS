import Foundation
import Observation
import SwiftUI

/// 学习日历今日聚合统计数据
public struct LearningCalendarTodayStats: Equatable, Sendable {
    public let todayLearnedWords: Int
    public let todayLearnedGrammars: Int
    public let todayReviewedWords: Int
    public let todayReviewedGrammars: Int
    public let dueWords: Int
    public let dueGrammars: Int
    public let wordDailyGoal: Int
    public let grammarDailyGoal: Int

    public init(
        todayLearnedWords: Int,
        todayLearnedGrammars: Int,
        todayReviewedWords: Int,
        todayReviewedGrammars: Int,
        dueWords: Int,
        dueGrammars: Int,
        wordDailyGoal: Int,
        grammarDailyGoal: Int
    ) {
        self.todayLearnedWords = todayLearnedWords
        self.todayLearnedGrammars = todayLearnedGrammars
        self.todayReviewedWords = todayReviewedWords
        self.todayReviewedGrammars = todayReviewedGrammars
        self.dueWords = dueWords
        self.dueGrammars = dueGrammars
        self.wordDailyGoal = wordDailyGoal
        self.grammarDailyGoal = grammarDailyGoal
    }
}

/// 未来单日复习预测数量模型
public struct LearningCalendarForecast: Equatable, Sendable {
    public let epochDay: Int
    public let wordCount: Int
    public let grammarCount: Int

    public init(epochDay: Int, wordCount: Int, grammarCount: Int) {
        self.epochDay = epochDay
        self.wordCount = wordCount
        self.grammarCount = grammarCount
    }
}

/// 活动三环单项展示数据
public struct ActivityRingItemData: Identifiable, Equatable, Sendable {
    public let id: Int
    public let label: String
    public let color: Color
    public let actual: Int
    public let goal: Int
    public let unit: String
    public let progress: Double

    public init(
        id: Int,
        label: String,
        color: Color,
        actual: Int,
        goal: Int,
        unit: String,
        progress: Double
    ) {
        self.id = id
        self.label = label
        self.color = color
        self.actual = actual
        self.goal = goal
        self.unit = unit
        self.progress = progress
    }
}

/// 单日微型三环摘要模型
public struct DayRingSummary: Identifiable, Equatable, Sendable {
    public var id: Int { epochDay }
    public let label: String
    public let dayNumber: String
    public let epochDay: Int
    public let progresses: [Double]

    public init(label: String, dayNumber: String, epochDay: Int, progresses: [Double]) {
        self.label = label
        self.dayNumber = dayNumber
        self.epochDay = epochDay
        self.progresses = progresses
    }
}

/// 日历月份标识（纯公历年月，规避时区偏移）
public struct CalendarMonthIdentifier: Equatable, Hashable, Sendable {
    public let year: Int
    public let month: Int

    public init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    public func addingMonths(_ delta: Int) -> CalendarMonthIdentifier {
        let zeroBasedMonth = (month - 1) + delta
        let yearOffset = zeroBasedMonth >= 0
            ? zeroBasedMonth / 12
            : ((zeroBasedMonth + 1) / 12) - 1
        let resolvedMonth = ((zeroBasedMonth % 12) + 12) % 12 + 1
        return CalendarMonthIdentifier(year: year + yearOffset, month: resolvedMonth)
    }
}

/// 学习日历 UTC 公历换算工具（与逻辑 EpochDay 完全一致）
public enum LearningCalendarDateHelper {
    private static let gregorianUTC: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    public static func yearMonthDay(fromEpochDay epochDay: Int) -> (year: Int, month: Int, day: Int) {
        let date = Date(timeIntervalSince1970: Double(epochDay) * 86_400.0)
        let components = gregorianUTC.dateComponents([.year, .month, .day], from: date)
        return (
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    public static func epochDay(year: Int, month: Int, day: Int) -> Int {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 0
        components.minute = 0
        components.second = 0
        guard let date = gregorianUTC.date(from: components) else { return 0 }
        return Int(round(date.timeIntervalSince1970 / 86_400.0))
    }

    /// 返回周一为 0、周日为 6 的星期索引
    public static func mondayBasedWeekdayIndex(fromEpochDay epochDay: Int) -> Int {
        ((epochDay + 3) % 7 + 7) % 7
    }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        guard let date = gregorianUTC.date(from: components),
              let range = gregorianUTC.range(of: .day, in: .month, for: date) else {
            return 30
        }
        return range.count
    }

    public static func monthIdentifier(fromEpochDay epochDay: Int) -> CalendarMonthIdentifier {
        let ymd = yearMonthDay(fromEpochDay: epochDay)
        return CalendarMonthIdentifier(year: ymd.year, month: ymd.month)
    }
}

/// 活动三环语义色彩规范
public enum ActivityRingColors {
    public static let movePink = Color.pink
    public static let exerciseGreen = Color.green
    public static let standCyan = Color.cyan
}

/// 计算指定逻辑日的三环指标数据（严格对齐 Android 蓝本）
public func calculateActivityRingsForDay(
    epochDay: Int,
    todayEpochDay: Int,
    todayStats: LearningCalendarTodayStats?,
    record: StudyDailyRecord?,
    forecast: LearningCalendarForecast?
) -> [ActivityRingItemData] {
    let wordGoal = max(todayStats?.wordDailyGoal ?? LearningPreferencesConfig.Defaults.dailyWordGoal, 1)
    let grammarGoal = max(todayStats?.grammarDailyGoal ?? LearningPreferencesConfig.Defaults.dailyGrammarGoal, 1)

    let isToday = epochDay == todayEpochDay
    let isPast = epochDay < todayEpochDay

    let wordsLearned: Int = {
        if isToday { return todayStats?.todayLearnedWords ?? 0 }
        if isPast { return record?.learnedWords ?? 0 }
        return 0
    }()

    let grammarsLearned: Int = {
        if isToday { return todayStats?.todayLearnedGrammars ?? 0 }
        if isPast { return record?.learnedGrammars ?? 0 }
        return 0
    }()

    let reviewed: Int
    let reviewGoal: Int
    if isToday {
        let due = (todayStats?.dueWords ?? 0) + (todayStats?.dueGrammars ?? 0)
        let done = (todayStats?.todayReviewedWords ?? 0) + (todayStats?.todayReviewedGrammars ?? 0)
        reviewed = done
        reviewGoal = (due + done > 0) ? (due + done) : 30
    } else if isPast {
        reviewed = (record?.reviewedWords ?? 0) + (record?.reviewedGrammars ?? 0)
        reviewGoal = 30
    } else {
        let forecasted = (forecast?.wordCount ?? 0) + (forecast?.grammarCount ?? 0)
        reviewed = 0
        reviewGoal = max(forecasted, 1)
    }

    let wordsProgress = wordGoal > 0 ? Double(wordsLearned) / Double(wordGoal) : 0
    let grammarsProgress = grammarGoal > 0 ? Double(grammarsLearned) / Double(grammarGoal) : 0
    let reviewProgress = reviewGoal > 0 ? Double(reviewed) / Double(reviewGoal) : 0

    return [
        ActivityRingItemData(
            id: 0,
            label: "新学单词",
            color: ActivityRingColors.movePink,
            actual: wordsLearned,
            goal: wordGoal,
            unit: " 个",
            progress: wordsProgress
        ),
        ActivityRingItemData(
            id: 1,
            label: "新学语法",
            color: ActivityRingColors.exerciseGreen,
            actual: grammarsLearned,
            goal: grammarGoal,
            unit: " 条",
            progress: grammarsProgress
        ),
        ActivityRingItemData(
            id: 2,
            label: "复习达成",
            color: ActivityRingColors.standCyan,
            actual: reviewed,
            goal: reviewGoal,
            unit: " 次",
            progress: reviewProgress
        )
    ]
}

/// 学习日历状态中枢
@MainActor
@Observable
public final class LearningCalendarStore {
    public private(set) var todayEpochDay: Int
    public var selectedEpochDay: Int
    public private(set) var todayStats: LearningCalendarTodayStats? = nil
    public private(set) var recordsMap: [Int: StudyDailyRecord] = [:]
    public private(set) var forecastMap: [Int: LearningCalendarForecast] = [:]
    public private(set) var isLoading: Bool = true

    private let learningStorage: LearningLocalStorage
    private let dictionaryStorage: DictionaryLocalStorage
    private var hasInitializedSelection: Bool = false

    public init(
        learningStorage: LearningLocalStorage = .shared,
        dictionaryStorage: DictionaryLocalStorage = .shared
    ) {
        self.learningStorage = learningStorage
        self.dictionaryStorage = dictionaryStorage
        let initialToday = LearningLocalStorage.getLearningDay(
            resetHour: LearningPreferencesConfig.learningDayResetHour()
        )
        self.todayEpochDay = initialToday
        self.selectedEpochDay = initialToday
    }

    public func loadCalendarData(
        resetHour: Int,
        wordDailyGoal: Int,
        grammarDailyGoal: Int
    ) async {
        let clampedResetHour = min(max(resetHour, 0), 23)
        let today = LearningLocalStorage.getLearningDay(resetHour: clampedResetHour)

        if !hasInitializedSelection {
            selectedEpochDay = today
            hasInitializedSelection = true
        }
        todayEpochDay = today

        let allWords = ((try? await dictionaryStorage.loadWords()) ?? []).filter { !$0.isDelisted }
        let allGrammars = ((try? await dictionaryStorage.loadGrammars()) ?? []).filter { !$0.isDelisted }
        let validWordIds = allWords.isEmpty ? nil : Set(allWords.map(\.id))
        let validGrammarIds = allGrammars.isEmpty ? nil : Set(allGrammars.map(\.id))

        async let dueWordsTask = learningStorage.getDueWordCount(today: today, validWordIds: validWordIds)
        async let dueGrammarsTask = learningStorage.getDueGrammarCount(today: today, validGrammarIds: validGrammarIds)
        async let todayRecordTask = learningStorage.reconcileTodayStudyRecord(
            today: today,
            validWordIds: validWordIds,
            validGrammarIds: validGrammarIds
        )
        async let allRecordsTask = learningStorage.getAllRecords()
        async let wordStatesTask = learningStorage.getAllStudyStates()
        async let grammarStatesTask = learningStorage.getAllGrammarStudyStates()

        let dueWords = (try? await dueWordsTask) ?? 0
        let dueGrammars = (try? await dueGrammarsTask) ?? 0
        let todayRecord = try? await todayRecordTask
        let allRecords = (try? await allRecordsTask) ?? [:]
        let wordStates = (try? await wordStatesTask) ?? [:]
        let grammarStates = (try? await grammarStatesTask) ?? [:]

        self.todayStats = LearningCalendarTodayStats(
            todayLearnedWords: todayRecord?.learnedWords ?? 0,
            todayLearnedGrammars: todayRecord?.learnedGrammars ?? 0,
            todayReviewedWords: todayRecord?.reviewedWords ?? 0,
            todayReviewedGrammars: todayRecord?.reviewedGrammars ?? 0,
            dueWords: dueWords,
            dueGrammars: dueGrammars,
            wordDailyGoal: max(wordDailyGoal, 1),
            grammarDailyGoal: max(grammarDailyGoal, 1)
        )
        self.recordsMap = allRecords
        self.forecastMap = buildForecastMap(
            today: today,
            wordStates: wordStates,
            grammarStates: grammarStates,
            validWordIds: validWordIds,
            validGrammarIds: validGrammarIds
        )
        self.isLoading = false
    }

    public func selectEpochDay(_ epochDay: Int) {
        selectedEpochDay = epochDay
    }

    public var selectedDateRecord: StudyDailyRecord? {
        guard selectedEpochDay < todayEpochDay else { return nil }
        return recordsMap[selectedEpochDay]
    }

    private func buildForecastMap(
        today: Int,
        wordStates: [Int: WordStudyState],
        grammarStates: [Int: GrammarStudyState],
        validWordIds: Set<Int>?,
        validGrammarIds: Set<Int>?
    ) -> [Int: LearningCalendarForecast] {
        var wordCounts: [Int: Int] = [:]
        for state in wordStates.values {
            if let validWordIds, !validWordIds.contains(state.wordId) { continue }
            guard !state.isSkipped, state.nextReviewDate >= today else { continue }
            wordCounts[state.nextReviewDate, default: 0] += 1
        }

        var grammarCounts: [Int: Int] = [:]
        for state in grammarStates.values {
            if let validGrammarIds, !validGrammarIds.contains(state.grammarId) { continue }
            guard !state.isSkipped, state.nextReviewDate >= today else { continue }
            grammarCounts[state.nextReviewDate, default: 0] += 1
        }

        let allDays = Set(wordCounts.keys).union(grammarCounts.keys)
        var result: [Int: LearningCalendarForecast] = [:]
        result.reserveCapacity(allDays.count)
        for day in allDays {
            result[day] = LearningCalendarForecast(
                epochDay: day,
                wordCount: wordCounts[day] ?? 0,
                grammarCount: grammarCounts[day] ?? 0
            )
        }
        return result
    }
}
