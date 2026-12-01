import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 学习日历详情微指标数据模型
public struct CalendarMetricDetailItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let color: Color
    public let label: String
    public let count: Int
    public let unit: String
    public let systemImage: String

    public init(
        id: String,
        color: Color,
        label: String,
        count: Int,
        unit: String,
        systemImage: String
    ) {
        self.id = id
        self.color = color
        self.label = label
        self.count = count
        self.unit = unit
        self.systemImage = systemImage
    }
}

/// 学习日历主视图
public struct LearningCalendarView: View {
    @AppStorage(LearningPreferencesConfig.Keys.learningDayResetHour) private var storedResetHour: Int = LearningPreferencesConfig.Defaults.learningDayResetHour
    @AppStorage(LearningPreferencesConfig.Keys.dailyWordGoal) private var storedWordGoal: Int = LearningPreferencesConfig.Defaults.dailyWordGoal
    @AppStorage(LearningPreferencesConfig.Keys.dailyGrammarGoal) private var storedGrammarGoal: Int = LearningPreferencesConfig.Defaults.dailyGrammarGoal

    @State private var store = LearningCalendarStore()
    @State private var isMonthMode: Bool = false

    public init() {}

    private var refreshKey: String {
        "\(storedResetHour)_\(storedWordGoal)_\(storedGrammarGoal)"
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // 1. 核心活动三环卡片（周模式 ↔ 月模式联动）
                VStack(alignment: .leading, spacing: 8) {
                    NemoSectionHeader(isMonthMode ? "月度活动日历" : "周进度与目标")
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: isMonthMode)

                    ActivityRingsCard(
                        isMonthMode: isMonthMode,
                        selectedEpochDay: store.selectedEpochDay,
                        todayEpochDay: store.todayEpochDay,
                        todayStats: store.todayStats,
                        recordsMap: store.recordsMap,
                        forecastMap: store.forecastMap,
                        onSelectEpochDay: { epochDay in
                            store.selectEpochDay(epochDay)
                        }
                    )
                }

                // 2. 详细记录面板
                VStack(alignment: .leading, spacing: 8) {
                    NemoSectionHeader("详细记录")

                    DayDetailPanel(
                        selectedEpochDay: store.selectedEpochDay,
                        todayEpochDay: store.todayEpochDay,
                        todayStats: store.todayStats,
                        selectedDateRecord: store.selectedDateRecord,
                        forecast: store.forecastMap[store.selectedEpochDay]
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color.nemoGroupedBackground)
        .background {
            NemoTabBarFollowsThePush()
        }
        .nemoTopAppBarEffect()
        .navigationTitle("学习日历")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    #if canImport(UIKit)
                    UISelectionFeedbackGenerator().selectionChanged()
                    #endif
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                        isMonthMode.toggle()
                    }
                } label: {
                    Text(isMonthMode ? "月视图" : "周视图")
                        .font(.subheadline.weight(.bold))
                        .contentTransition(.numericText())
                }
                .accessibilityLabel(isMonthMode ? "切换为周视图" : "切换为月视图")
            }
        }
        .task(id: refreshKey) {
            await store.loadCalendarData(
                resetHour: storedResetHour,
                wordDailyGoal: storedWordGoal,
                grammarDailyGoal: storedGrammarGoal
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoLearningSessionDidFinish"))) { _ in
            Task {
                await store.loadCalendarData(
                    resetHour: storedResetHour,
                    wordDailyGoal: storedWordGoal,
                    grammarDailyGoal: storedGrammarGoal
                )
            }
        }
    }
}

/// 详情面板卡片（2 列对称微指标卡片，风格与活动三环统一）
public struct DayDetailPanel: View {
    public let selectedEpochDay: Int
    public let todayEpochDay: Int
    public let todayStats: LearningCalendarTodayStats?
    public let selectedDateRecord: StudyDailyRecord?
    public let forecast: LearningCalendarForecast?

    public init(
        selectedEpochDay: Int,
        todayEpochDay: Int,
        todayStats: LearningCalendarTodayStats?,
        selectedDateRecord: StudyDailyRecord?,
        forecast: LearningCalendarForecast?
    ) {
        self.selectedEpochDay = selectedEpochDay
        self.todayEpochDay = todayEpochDay
        self.todayStats = todayStats
        self.selectedDateRecord = selectedDateRecord
        self.forecast = forecast
    }

    private var metricItems: [CalendarMetricDetailItem] {
        let isToday = selectedEpochDay == todayEpochDay
        let isFuture = selectedEpochDay > todayEpochDay

        if isToday {
            let dueWords = todayStats?.dueWords ?? 0
            let dueGrammars = todayStats?.dueGrammars ?? 0
            let reviewedWords = todayStats?.todayReviewedWords ?? 0
            let reviewedGrammars = todayStats?.todayReviewedGrammars ?? 0
            let learnedWords = todayStats?.todayLearnedWords ?? 0
            let learnedGrammars = todayStats?.todayLearnedGrammars ?? 0

            var items = [
                CalendarMetricDetailItem(
                    id: "due_words",
                    color: ActivityRingColors.movePink,
                    label: "待复习单词",
                    count: dueWords,
                    unit: "个",
                    systemImage: "target"
                ),
                CalendarMetricDetailItem(
                    id: "due_grammars",
                    color: ActivityRingColors.exerciseGreen,
                    label: "待复习语法",
                    count: dueGrammars,
                    unit: "条",
                    systemImage: "book.closed.fill"
                ),
                CalendarMetricDetailItem(
                    id: "reviewed_words_today",
                    color: ActivityRingColors.standCyan,
                    label: "今日已复习单词",
                    count: reviewedWords,
                    unit: "个",
                    systemImage: "checkmark.circle.fill"
                ),
                CalendarMetricDetailItem(
                    id: "reviewed_grammars_today",
                    color: ActivityRingColors.standCyan,
                    label: "今日已复习语法",
                    count: reviewedGrammars,
                    unit: "条",
                    systemImage: "checkmark.circle.fill"
                )
            ]

            if learnedWords > 0 || learnedGrammars > 0 {
                items.append(
                    CalendarMetricDetailItem(
                        id: "learned_words_today",
                        color: ActivityRingColors.movePink,
                        label: "今日新学单词",
                        count: learnedWords,
                        unit: "个",
                        systemImage: "target"
                    )
                )
                items.append(
                    CalendarMetricDetailItem(
                        id: "learned_grammars_today",
                        color: ActivityRingColors.exerciseGreen,
                        label: "今日新学语法",
                        count: learnedGrammars,
                        unit: "条",
                        systemImage: "book.closed.fill"
                    )
                )
            }
            return items
        } else if isFuture {
            let forecastWords = forecast?.wordCount ?? 0
            let forecastGrammars = forecast?.grammarCount ?? 0
            return [
                CalendarMetricDetailItem(
                    id: "forecast_words",
                    color: ActivityRingColors.movePink,
                    label: "预计复习单词",
                    count: forecastWords,
                    unit: "个",
                    systemImage: "target"
                ),
                CalendarMetricDetailItem(
                    id: "forecast_grammars",
                    color: ActivityRingColors.exerciseGreen,
                    label: "预计复习语法",
                    count: forecastGrammars,
                    unit: "条",
                    systemImage: "book.closed.fill"
                )
            ]
        } else {
            let learnedWords = selectedDateRecord?.learnedWords ?? 0
            let learnedGrammars = selectedDateRecord?.learnedGrammars ?? 0
            let reviewedWords = selectedDateRecord?.reviewedWords ?? 0
            let reviewedGrammars = selectedDateRecord?.reviewedGrammars ?? 0
            return [
                CalendarMetricDetailItem(
                    id: "learned_words",
                    color: ActivityRingColors.movePink,
                    label: "已学单词",
                    count: learnedWords,
                    unit: "个",
                    systemImage: "target"
                ),
                CalendarMetricDetailItem(
                    id: "learned_grammars",
                    color: ActivityRingColors.exerciseGreen,
                    label: "已学语法",
                    count: learnedGrammars,
                    unit: "条",
                    systemImage: "book.closed.fill"
                ),
                CalendarMetricDetailItem(
                    id: "reviewed_words",
                    color: ActivityRingColors.standCyan,
                    label: "已复习单词",
                    count: reviewedWords,
                    unit: "个",
                    systemImage: "checkmark.circle.fill"
                ),
                CalendarMetricDetailItem(
                    id: "reviewed_grammars",
                    color: ActivityRingColors.standCyan,
                    label: "已复习语法",
                    count: reviewedGrammars,
                    unit: "条",
                    systemImage: "checkmark.circle.fill"
                )
            ]
        }
    }

    private var hasData: Bool {
        metricItems.contains { $0.count > 0 }
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    public var body: some View {
        NemoCard(cornerRadius: 24, padding: 20) {
            Group {
                if hasData {
                    LazyVGrid(columns: gridColumns, spacing: 10) {
                        ForEach(metricItems) { item in
                            DetailMiniMetricCard(item: item)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.tertiary)

                        Text("该日暂无详细记录")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.22), value: "\(selectedEpochDay)_\(hasData)")
        }
    }
}

/// 2x2 极简微指标卡片
public struct DetailMiniMetricCard: View {
    public let item: CalendarMetricDetailItem

    @AppStorage("settings_icon_style") private var storedIconStyle: String = SettingIconStyleOption.softTranslucent.rawValue
    @Environment(\.colorScheme) private var colorScheme

    public init(item: CalendarMetricDetailItem) {
        self.item = item
    }

    private var isSoftTranslucent: Bool {
        storedIconStyle != SettingIconStyleOption.vibrantSolid.rawValue
    }

    public var body: some View {
        let iconBg = isSoftTranslucent
            ? item.color.opacity(colorScheme == .dark ? 0.20 : 0.12)
            : item.color
        let iconTint = isSoftTranslucent ? item.color : Color.white
        let cardBg = colorScheme == .dark
            ? Color.nemoTertiaryGroupedBackground
            : Color.nemoGroupedBackground

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(iconBg)
                        .frame(width: 24, height: 24)

                    Image(systemName: item.systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(iconTint)
                }

                Text(item.label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(item.count)")
                    .font(.system(.title2, design: .rounded, weight: .black))
                    .monospacedDigit()
                    .foregroundStyle(item.count > 0 ? Color.primary : Color.secondary.opacity(0.6))

                Text(item.unit)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(cardBg)
        )
    }
}

#Preview {
    NavigationStack {
        LearningCalendarView()
    }
}
