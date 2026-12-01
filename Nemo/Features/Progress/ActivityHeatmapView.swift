import Charts
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// 学习足迹热力图与记忆全景页面
public struct ActivityHeatmapView: View {
    @AppStorage(LearningPreferencesConfig.Keys.learningDayResetHour) private var storedResetHour: Int = LearningPreferencesConfig.Defaults.learningDayResetHour
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var days: [HeatmapDayItem] = []
    @State private var selectedDay: HeatmapDayItem? = nil
    @State private var selectionResetToken: UUID = UUID()
    @State private var isProbing: Bool = false

    @State private var totalActiveDays: Int = 0
    @State private var currentStreak: Int = 0
    @State private var longestStreak: Int = 0
    @State private var bestDayCount: Int = 0
    @State private var bestDayDate: Int = 0
    @State private var dailyAverage: Int = 0
    @State private var todayCount: Int = 0
    @State private var retentionPercent: Int = 0
    @State private var panoramaBuckets: [PanoramaBucket] = []
    @State private var panoramaTotalCount: Int = 0

    @State private var isLoading: Bool = true
    @State private var showShareSheet: Bool = false

    public init() {}

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 22) {
                annualHeatmapSection

                if !isLoading {
                    memoryPanoramaSection
                    highlightsGridSection

                    Text("每一天都在进步，保持连胜！")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color.nemoGroupedBackground)
        .background {
            NemoTabBarFollowsThePush()
        }
        .nemoTopAppBarEffect()
        .navigationTitle("学习热力图")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !isLoading {
                    Button {
                        showShareSheet = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("分享热力图")
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            HeatmapShareSheet(
                summary: HeatmapShareSummary(
                    currentStreak: currentStreak,
                    longestStreak: longestStreak,
                    totalActiveDays: totalActiveDays,
                    bestDayCount: bestDayCount,
                    bestDayDate: bestDayDate,
                    dailyAverage: dailyAverage,
                    todayCount: todayCount,
                    retentionPercent: retentionPercent,
                    panoramaBuckets: panoramaBuckets,
                    recentLevels: recentTwelveWeeksLevels
                )
            )
        }
        .task(id: storedResetHour) {
            await loadHeatmapData()
        }
        .task(id: selectionResetToken) {
            guard selectedDay != nil else { return }
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, !isProbing else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedDay = nil
            }
        }
    }

    // MARK: - 年度学习足迹

    private var annualHeatmapSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            NemoSectionHeader("年度学习足迹")
                .padding(.horizontal, 4)

            if isLoading {
                NemoCard(cornerRadius: 24, padding: 24) {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 168)
                }
            } else {
                LearningHeatmapCardView(
                    days: days,
                    totalActiveDays: totalActiveDays,
                    selectedDay: $selectedDay,
                    isProbing: $isProbing,
                    reduceMotion: reduceMotion,
                    onSelectChanged: {
                        selectionResetToken = UUID()
                    }
                )
            }
        }
    }

    // MARK: - 全库记忆全景

    private var memoryPanoramaSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            NemoSectionHeader("记忆全景")
                .padding(.horizontal, 4)

            NemoCard(cornerRadius: 24, padding: 18) {
                VStack(spacing: 16) {
                    HStack {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.green.opacity(0.14))
                                    .frame(width: 34, height: 34)
                                Image(systemName: "cpu.fill")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.green)
                            }
                            Text("全库记忆全景")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                        }

                        Spacer()

                        Text("\(panoramaTotalCount) 项")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.nemoTertiaryGroupedBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    panoramaChartBar

                    HStack(spacing: 8) {
                        ForEach(panoramaBuckets) { bucket in
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(bucket.color)
                                    .frame(width: 8, height: 8)
                                Text(bucket.label)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    Divider()

                    HStack(spacing: 0) {
                        ForEach(panoramaBuckets) { bucket in
                            VStack(spacing: 4) {
                                HeatmapAnimatedCounter(
                                    targetValue: bucket.count,
                                    reduceMotion: reduceMotion
                                )
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(.primary)

                                Text(bucket.label)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)

                                Text("\(Int((bucket.ratio * 100).rounded()))%")
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var panoramaChartBar: some View {
        let activeBuckets = panoramaBuckets.filter { $0.count > 0 }
        if activeBuckets.isEmpty {
            Capsule()
                .fill(Color.primary.opacity(0.06))
                .frame(height: 12)
        } else {
            Chart(activeBuckets) { bucket in
                BarMark(
                    x: .value("数量", bucket.count),
                    y: .value("全景", "分布"),
                    stacking: .normalized
                )
                .foregroundStyle(bucket.color)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .chartPlotStyle { plot in
                plot.background(Color.primary.opacity(0.06))
            }
            .frame(height: 12)
            .clipShape(Capsule())
        }
    }

    // MARK: - 数据高光

    private var highlightsGridSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            NemoSectionHeader("数据高光")
                .padding(.horizontal, 4)

            let bestDateTag = bestDayDate > 0 ? HeatmapDateHelper.shortDate(fromEpochDay: bestDayDate) : "--/--"
            let avgTag = (todayCount >= dailyAverage && dailyAverage > 0) ? "高于日均" : "稳步推进"

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                highlightCard(
                    icon: "flame.fill",
                    color: .orange,
                    title: "当前坚持",
                    value: currentStreak,
                    unit: "天",
                    badge: "最长 \(longestStreak) 天"
                )

                highlightCard(
                    icon: "bolt.fill",
                    color: .blue,
                    title: "累计活跃",
                    value: totalActiveDays,
                    unit: "天",
                    badge: "坚持不懈"
                )

                highlightCard(
                    icon: "trophy.fill",
                    color: .green,
                    title: "单日最佳",
                    value: bestDayCount,
                    unit: "项",
                    badge: bestDateTag
                )

                highlightCard(
                    icon: "chart.line.uptrend.xyaxis",
                    color: .purple,
                    title: "日均学习",
                    value: dailyAverage,
                    unit: "项",
                    badge: avgTag
                )
            }
        }
    }

    private func highlightCard(
        icon: String,
        color: Color,
        title: String,
        value: Int,
        unit: String,
        badge: String
    ) -> some View {
        NemoCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(color.opacity(0.14))
                            .frame(width: 34, height: 34)
                        Image(systemName: icon)
                            .font(.subheadline.bold())
                            .foregroundStyle(color)
                    }

                    Spacer(minLength: 4)

                    Text(badge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(color.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        HeatmapAnimatedCounter(
                            targetValue: value,
                            reduceMotion: reduceMotion
                        )
                        .font(.system(.title, design: .rounded, weight: .heavy))
                        .foregroundStyle(.primary)

                        Text(unit)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }

                    Text(title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var recentTwelveWeeksLevels: [Int] {
        let slice = Array(days.suffix(84))
        let paddingCount = max(84 - slice.count, 0)
        return Array(repeating: 0, count: paddingCount) + slice.map(\.level)
    }

    // MARK: - 数据加载

    private func loadHeatmapData() async {
        isLoading = true
        let resetHour = min(max(storedResetHour, 0), 23)
        let today = LearningLocalStorage.getLearningDay(resetHour: resetHour)
        let learningStorage = LearningLocalStorage.shared
        let dictionaryStorage = DictionaryLocalStorage.shared

        let allRecords = (try? await learningStorage.getAllRecords()) ?? [:]
        let wordStates = (try? await learningStorage.getAllStudyStates()) ?? [:]
        let grammarStates = (try? await learningStorage.getAllGrammarStudyStates()) ?? [:]
        let allWords = ((try? await dictionaryStorage.loadWords()) ?? []).filter { !$0.isDelisted }
        let allGrammars = ((try? await dictionaryStorage.loadGrammars()) ?? []).filter { !$0.isDelisted }

        let validWordIds = allWords.isEmpty ? nil : Set(allWords.map(\.id))
        let validGrammarIds = allGrammars.isEmpty ? nil : Set(allGrammars.map(\.id))

        let startDay = today - 364
        var generated: [HeatmapDayItem] = []
        generated.reserveCapacity(365)

        var maxCount = 0
        var maxDate = 0
        var activeCount = 0
        var sumCount = 0

        for day in startDay...today {
            let count = allRecords[day]?.totalCount ?? 0
            if count > 0 {
                activeCount += 1
                sumCount += count
            }
            if count > maxCount {
                maxCount = count
                maxDate = day
            }
            generated.append(
                HeatmapDayItem(
                    epochDay: day,
                    count: count,
                    level: Self.heatLevel(for: count)
                )
            )
        }

        let sortedActiveDays = allRecords.values
            .filter { $0.totalCount > 0 }
            .map(\.date)
            .sorted()
        var bestStreak = 0
        var runningStreak = 0
        var prevDay: Int? = nil
        for d in sortedActiveDays {
            if let prev = prevDay, d == prev + 1 {
                runningStreak += 1
            } else {
                runningStreak = 1
            }
            bestStreak = max(bestStreak, runningStreak)
            prevDay = d
        }

        let streak = (try? await learningStorage.calculateCurrentStreak(today: today)) ?? 0

        let learnedWordStates = wordStates.values.filter { state in
            if let validWordIds, !validWordIds.contains(state.wordId) { return false }
            return state.repetitionCount > 0 && !state.isSkipped
        }
        let learnedGrammarStates = grammarStates.values.filter { state in
            if let validGrammarIds, !validGrammarIds.contains(state.grammarId) { return false }
            return state.repetitionCount > 0 && !state.isSkipped
        }

        let stabilities: [Double] = learnedWordStates.map(\.stability) + learnedGrammarStates.map(\.stability)
        let totalLearned = stabilities.count
        let earlyCount = stabilities.filter { $0 < 3.0 }.count
        let developingCount = stabilities.filter { $0 >= 3.0 && $0 < 21.0 }.count
        let matureCount = stabilities.filter { $0 >= 21.0 && $0 < 90.0 }.count
        let expertCount = stabilities.filter { $0 >= 90.0 }.count

        let buckets = [
            PanoramaBucket(stage: .early, count: earlyCount, total: totalLearned),
            PanoramaBucket(stage: .developing, count: developingCount, total: totalLearned),
            PanoramaBucket(stage: .mature, count: matureCount, total: totalLearned),
            PanoramaBucket(stage: .expert, count: expertCount, total: totalLearned)
        ]

        let fsrs = FsrsAlgorithm()
        var retentionSum = 0.0
        var retentionCount = 0
        for state in learnedWordStates {
            let anchorDay = state.lastReviewedDate ?? state.firstLearnedDate ?? today
            let elapsed = max(Double(today - anchorDay), 0)
            retentionSum += fsrs.forgettingCurve(elapsedDays: elapsed, stability: max(state.stability, FsrsAlgorithm.sMin))
            retentionCount += 1
        }
        for state in learnedGrammarStates {
            let anchorDay = state.lastReviewedDate ?? state.firstLearnedDate ?? today
            let elapsed = max(Double(today - anchorDay), 0)
            retentionSum += fsrs.forgettingCurve(elapsedDays: elapsed, stability: max(state.stability, FsrsAlgorithm.sMin))
            retentionCount += 1
        }
        let resolvedRetention = retentionCount > 0
            ? min(max(Int(((retentionSum / Double(retentionCount)) * 100.0).rounded()), 0), 100)
            : 0

        self.days = generated
        self.totalActiveDays = activeCount
        self.bestDayCount = maxCount
        self.bestDayDate = maxDate
        self.dailyAverage = activeCount > 0 ? max(sumCount / activeCount, 1) : 0
        self.todayCount = allRecords[today]?.totalCount ?? 0
        self.currentStreak = streak
        self.longestStreak = max(bestStreak, streak)
        self.panoramaBuckets = buckets
        self.panoramaTotalCount = totalLearned
        self.retentionPercent = resolvedRetention
        self.isLoading = false
    }

    private static func heatLevel(for count: Int) -> Int {
        switch count {
        case 0: return 0
        case 1...10: return 1
        case 11...30: return 2
        case 31...60: return 3
        default: return 4
        }
    }
}

// MARK: - 数据模型与 UTC 日期工具

private struct HeatmapDayItem: Identifiable, Equatable, Sendable {
    let epochDay: Int
    let count: Int
    let level: Int
    var id: Int { epochDay }

    var formattedDate: String {
        HeatmapDateHelper.fullDate(fromEpochDay: epochDay)
    }

    var shortDate: String {
        HeatmapDateHelper.shortDate(fromEpochDay: epochDay)
    }
}

private struct HeatmapChartCell: Identifiable, Equatable {
    let weekIndex: Int
    let weekdayIndex: Int
    let day: HeatmapDayItem

    var id: Int { day.epochDay }
    var invertedWeekday: Int { 6 - weekdayIndex }
}

private enum PanoramaStage: String, Sendable, Identifiable {
    case early
    case developing
    case mature
    case expert

    var id: String { rawValue }

    var label: String {
        switch self {
        case .early: return "初记期"
        case .developing: return "巩固期"
        case .mature: return "成熟期"
        case .expert: return "精通期"
        }
    }

    var color: Color {
        switch self {
        case .early: return .red
        case .developing: return .blue
        case .mature: return .green
        case .expert: return .purple
        }
    }
}

private struct PanoramaBucket: Identifiable, Equatable, Sendable {
    let stage: PanoramaStage
    let count: Int
    let ratio: Double

    var id: String { stage.id }
    var label: String { stage.label }
    var color: Color { stage.color }

    init(stage: PanoramaStage, count: Int, total: Int) {
        self.stage = stage
        self.count = count
        self.ratio = total > 0 ? Double(count) / Double(total) : 0
    }
}

private struct HeatmapShareSummary: Sendable {
    let currentStreak: Int
    let longestStreak: Int
    let totalActiveDays: Int
    let bestDayCount: Int
    let bestDayDate: Int
    let dailyAverage: Int
    let todayCount: Int
    let retentionPercent: Int
    let panoramaBuckets: [PanoramaBucket]
    let recentLevels: [Int]

    var panoramaTotalCount: Int {
        panoramaBuckets.reduce(0) { $0 + $1.count }
    }
}

private enum HeatmapDateHelper {
    private static let utcTimeZone = TimeZone(secondsFromGMT: 0)!

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utcTimeZone
        return calendar
    }

    static func date(fromEpochDay epochDay: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(epochDay) * 86_400)
    }

    /// 返回周一为 0 的星期索引（0=周一 ... 6=周日）
    static func mondayBasedWeekday(epochDay: Int) -> Int {
        ((epochDay + 3) % 7 + 7) % 7
    }

    static func monthNumber(epochDay: Int) -> Int {
        utcCalendar.component(.month, from: date(fromEpochDay: epochDay))
    }

    static func fullDate(fromEpochDay epochDay: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = utcCalendar
        formatter.timeZone = utcTimeZone
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年MM月dd日"
        return formatter.string(from: date(fromEpochDay: epochDay))
    }

    static func shortDate(fromEpochDay epochDay: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = utcCalendar
        formatter.timeZone = utcTimeZone
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM/dd"
        return formatter.string(from: date(fromEpochDay: epochDay))
    }

    static func todayDisplayDate() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter.string(from: Date())
    }
}

private enum HeatmapColorScale {
    static func cellColor(level: Int, colorScheme: ColorScheme) -> Color {
        switch level {
        case 1:
            return Color.red.opacity(colorScheme == .dark ? 0.30 : 0.22)
        case 2:
            return Color.red.opacity(colorScheme == .dark ? 0.50 : 0.44)
        case 3:
            return Color.red.opacity(colorScheme == .dark ? 0.74 : 0.70)
        case 4:
            return Color.red.opacity(colorScheme == .dark ? 0.96 : 0.92)
        default:
            return Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06)
        }
    }
}

// MARK: - 原生 Swift Charts 热力图主体卡片

private struct LearningHeatmapCardView: View {
    @Environment(\.colorScheme) private var colorScheme

    let days: [HeatmapDayItem]
    let totalActiveDays: Int
    @Binding var selectedDay: HeatmapDayItem?
    @Binding var isProbing: Bool
    let reduceMotion: Bool
    let onSelectChanged: () -> Void

    @State private var scrollWeekPosition: Double = 0
    @State private var didInitializeScroll: Bool = false
    @State private var lastProbedEpochDay: Int? = nil
    @State private var hapticCounter: Int = 0

    private let visibleWeekWindow: Double = 17

    private var chartLayout: (cells: [HeatmapChartCell], weekCount: Int, monthMap: [Int: String], monthWeeks: [Int]) {
        guard let first = days.first else {
            return ([], 0, [:], [])
        }
        let leadingEmpty = HeatmapDateHelper.mondayBasedWeekday(epochDay: first.epochDay)
        var cells: [HeatmapChartCell] = []
        cells.reserveCapacity(days.count)

        var monthMap: [Int: String] = [:]
        var monthWeeks: [Int] = []
        var lastMonth = -1

        for (offset, day) in days.enumerated() {
            let slotIndex = leadingEmpty + offset
            let weekIndex = slotIndex / 7
            let weekdayIndex = slotIndex % 7
            cells.append(HeatmapChartCell(weekIndex: weekIndex, weekdayIndex: weekdayIndex, day: day))

            let month = HeatmapDateHelper.monthNumber(epochDay: day.epochDay)
            if month != lastMonth {
                if monthWeeks.isEmpty || weekIndex > (monthWeeks.last ?? -10) + 2 {
                    monthWeeks.append(weekIndex)
                    monthMap[weekIndex] = "\(month)月"
                    lastMonth = month
                }
            }
        }

        let totalSlots = leadingEmpty + days.count
        let weekCount = (totalSlots + 6) / 7
        return (cells, weekCount, monthMap, monthWeeks)
    }

    private var totalCount: Int {
        days.reduce(0) { $0 + $1.count }
    }

    var body: some View {
        let layout = chartLayout
        let cellLookup = Dictionary(
            layout.cells.map { ("\($0.weekIndex)_\($0.weekdayIndex)", $0.day) },
            uniquingKeysWith: { _, new in new }
        )

        NemoCard(cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                headerBar

                Chart(layout.cells) { cell in
                    RectangleMark(
                        x: .value("周", Double(cell.weekIndex)),
                        y: .value("星期", Double(cell.invertedWeekday)),
                        width: .fixed(14),
                        height: .fixed(14)
                    )
                    .foregroundStyle(HeatmapColorScale.cellColor(level: cell.day.level, colorScheme: colorScheme))
                    .cornerRadius(3.5, style: .continuous)
                    .accessibilityLabel(cell.day.formattedDate)
                    .accessibilityValue("学习 \(cell.day.count) 项")

                    if selectedDay?.epochDay == cell.day.epochDay {
                        RectangleMark(
                            x: .value("周", Double(cell.weekIndex)),
                            y: .value("星期", Double(cell.invertedWeekday)),
                            width: .fixed(16),
                            height: .fixed(16)
                        )
                        .foregroundStyle(Color.clear)
                        .annotation(position: .overlay, alignment: .center) {
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 2)
                                .frame(width: 17, height: 17)
                                .background(
                                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.16))
                                )
                        }
                    }
                }
                .chartXScale(domain: -0.5...(Double(max(layout.weekCount, 1)) - 0.1))
                .chartYScale(domain: -0.5...6.5)
                .chartScrollableAxes(.horizontal)
                .chartXVisibleDomain(length: visibleWeekWindow)
                .chartScrollPosition(x: $scrollWeekPosition)
                .chartXAxis {
                    AxisMarks(position: .top, values: layout.monthWeeks.map(Double.init)) { value in
                        let weekIdx = value.as(Double.self).map { Int($0.rounded()) } ?? -1
                        let isNearTrailing = weekIdx >= max(layout.weekCount - 2, 0)
                        AxisValueLabel(anchor: isNearTrailing ? .bottomTrailing : .bottomLeading) {
                            if let monthText = layout.monthMap[weekIdx] {
                                Text(monthText)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [6.0, 4.0, 2.0, 0.0]) { value in
                        AxisValueLabel {
                            if let y = value.as(Double.self) {
                                Text(Self.weekdayTitle(forInverted: Int(y.rounded())))
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        let dragProbe = LongPressGesture(minimumDuration: 0.25)
                            .sequenced(before: DragGesture(minimumDistance: 0))
                            .onChanged { value in
                                if case .second(true, let drag?) = value {
                                    isProbing = true
                                    selectCell(
                                        at: drag.location,
                                        proxy: proxy,
                                        geometry: geometry,
                                        cellLookup: cellLookup,
                                        allowToggleOff: false
                                    )
                                }
                            }
                            .onEnded { _ in
                                isProbing = false
                                lastProbedEpochDay = nil
                                if selectedDay != nil {
                                    onSelectChanged()
                                }
                            }

                        Rectangle()
                            .fill(.clear)
                            .contentShape(Rectangle())
                            .gesture(
                                SpatialTapGesture()
                                    .onEnded { value in
                                        selectCell(
                                            at: value.location,
                                            proxy: proxy,
                                            geometry: geometry,
                                            cellLookup: cellLookup,
                                            allowToggleOff: true
                                        )
                                    }
                            )
                            .simultaneousGesture(dragProbe)
                    }
                }
                .frame(height: 158)
            }
        }
        .sensoryFeedback(.selection, trigger: hapticCounter)
        .onAppear {
            if !didInitializeScroll {
                didInitializeScroll = true
                scrollWeekPosition = max(Double(layout.weekCount) - visibleWeekWindow - 0.1, -0.5)
            }
        }
    }

    private var headerBar: some View {
        HStack {
            Group {
                if let selectedDay {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(HeatmapColorScale.cellColor(level: selectedDay.level, colorScheme: colorScheme))
                            .frame(width: 8, height: 8)
                        Text("\(selectedDay.formattedDate) · \(selectedDay.count) 项学习")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    Text("累计活跃 \(totalActiveDays) 天 · 共 \(totalCount) 项")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selectedDay)

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                Text("少")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                ForEach(0..<5, id: \.self) { level in
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(HeatmapColorScale.cellColor(level: level, colorScheme: colorScheme))
                        .frame(width: 10, height: 10)
                }
                Text("多")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(minHeight: 24)
    }

    private func selectCell(
        at location: CGPoint,
        proxy: ChartProxy,
        geometry: GeometryProxy,
        cellLookup: [String: HeatmapDayItem],
        allowToggleOff: Bool
    ) {
        guard let plotFrame = proxy.plotFrame else { return }
        let origin = geometry[plotFrame].origin
        let relativePoint = CGPoint(x: location.x - origin.x, y: location.y - origin.y)
        guard let (rawWeek, rawInvertedWeekday) = proxy.value(at: relativePoint, as: (Double, Double).self) else {
            return
        }
        let weekIndex = Int(rawWeek.rounded())
        let weekdayIndex = 6 - Int(rawInvertedWeekday.rounded())
        guard (0...6).contains(weekdayIndex),
              let target = cellLookup["\(weekIndex)_\(weekdayIndex)"] else {
            return
        }

        if allowToggleOff, selectedDay?.epochDay == target.epochDay {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                selectedDay = nil
            }
            hapticCounter += 1
            return
        }

        if allowToggleOff || lastProbedEpochDay != target.epochDay {
            lastProbedEpochDay = target.epochDay
            withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.72)) {
                selectedDay = target
            }
            hapticCounter += 1
            onSelectChanged()
        }
    }

    private static func weekdayTitle(forInverted y: Int) -> String {
        switch y {
        case 6: return "一"
        case 4: return "三"
        case 2: return "五"
        case 0: return "日"
        default: return ""
        }
    }
}

// MARK: - 原生 Animatable 计数文本

private struct HeatmapAnimatableCounterText: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))")
            .monospacedDigit()
    }
}

private struct HeatmapAnimatedCounter: View {
    let targetValue: Int
    let reduceMotion: Bool

    @State private var animatedValue: Double = 0

    var body: some View {
        HeatmapAnimatableCounterText(value: animatedValue)
            .onAppear {
                updateValue(to: targetValue)
            }
            .onChange(of: targetValue) { _, newValue in
                updateValue(to: newValue)
            }
    }

    private func updateValue(to target: Int) {
        if reduceMotion || target <= 0 {
            animatedValue = Double(target)
        } else {
            animatedValue = 0
            withAnimation(.easeOut(duration: 0.75)) {
                animatedValue = Double(target)
            }
        }
    }
}

// MARK: - 分享海报（ImageRenderer + Transferable + ShareLink）

private struct HeatmapPosterTransferItem: Transferable {
    let summary: HeatmapShareSummary
    let dateText: String
    let colorScheme: ColorScheme
    let displayScale: CGFloat

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            let pngData = await MainActor.run { () -> Data? in
                let poster = HeatmapSharePosterView(
                    summary: item.summary,
                    dateText: item.dateText
                )
                .environment(\.colorScheme, item.colorScheme)
                .frame(width: 356)

                let renderer = ImageRenderer(content: poster)
                renderer.scale = item.displayScale
                #if canImport(UIKit)
                return renderer.uiImage?.pngData()
                #else
                return nil
                #endif
            }

            guard let data = pngData else {
                throw PosterExportError.renderFailed
            }
            return data
        }
    }

    enum PosterExportError: Error {
        case renderFailed
    }
}

private struct MicroHeatmapCell: Identifiable {
    let id: Int
    let col: Int
    let invertedRow: Int
    let level: Int
}

private struct HeatmapSharePosterView: View {
    @Environment(\.colorScheme) private var colorScheme

    let summary: HeatmapShareSummary
    let dateText: String

    var body: some View {
        VStack(spacing: 12) {
            brandHeader
            streakHeroSection
            todayReportBanner
            secondaryMetricsGrid
            if summary.panoramaTotalCount > 0 {
                posterPanoramaSection
            }
            microHeatmapSection
            posterFooter
        }
        .padding(18)
        .background(Color.nemoGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private var brandHeader: some View {
        HStack {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [.blue, .cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 24, height: 24)
                    Image(systemName: "rosette")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                }

                Text("Nemo")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(.primary)

                Text("PRO")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.blue.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }

            Spacer()

            Text(dateText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
    }

    private var streakHeroSection: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.orange.opacity(0.24), .orange.opacity(0)],
                            center: .center,
                            startRadius: 4,
                            endRadius: 38
                        )
                    )
                    .frame(width: 76, height: 76)

                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.nemoSecondaryGroupedBackground)
                    .frame(width: 54, height: 54)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "flame.fill")
                            .font(.title.bold())
                            .foregroundStyle(.orange)
                    )
            }

            Text("\(summary.currentStreak)")
                .font(.system(size: 50, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)

            Text("天连续学习")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                Text("最长连胜 \(summary.longestStreak) 天")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.nemoSecondaryGroupedBackground)
            .clipShape(Capsule())
        }
        .padding(.vertical, 4)
    }

    private var todayReportBanner: some View {
        HStack {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.orange.opacity(0.14))
                        .frame(width: 30, height: 30)
                    Image(systemName: "flame.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.orange)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("今日战报")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(summary.todayCount)")
                            .font(.title3.weight(.heavy))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        Text("项完成")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer()

            HStack(spacing: 3) {
                Image(systemName: summary.todayCount > 0 ? "checkmark" : "sparkles")
                    .font(.caption2.bold())
                Text(summary.todayCount > 0 ? "已打卡" : "蓄力中")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(summary.todayCount > 0 ? Color.green : Color.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background((summary.todayCount > 0 ? Color.green : Color.secondary).opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.nemoSecondaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var secondaryMetricsGrid: some View {
        let bestTag = summary.bestDayDate > 0 ? HeatmapDateHelper.shortDate(fromEpochDay: summary.bestDayDate) : "--/--"

        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                posterStatCard(
                    icon: "bolt.fill",
                    color: .blue,
                    value: "\(summary.totalActiveDays)",
                    unit: "天",
                    label: "累计活跃",
                    tag: "坚持不懈"
                )
                posterStatCard(
                    icon: "trophy.fill",
                    color: .green,
                    value: "\(summary.bestDayCount)",
                    unit: "项",
                    label: "单日最佳",
                    tag: bestTag
                )
            }
            HStack(spacing: 10) {
                posterStatCard(
                    icon: "chart.line.uptrend.xyaxis",
                    color: .purple,
                    value: "\(summary.dailyAverage)",
                    unit: "项/天",
                    label: "日均学习",
                    tag: "稳步推进"
                )
                posterStatCard(
                    icon: "checkmark.circle.fill",
                    color: .red,
                    value: "\(summary.retentionPercent)",
                    unit: "%",
                    label: "记忆留存",
                    tag: "FSRS 引擎"
                )
            }
        }
    }

    private func posterStatCard(
        icon: String,
        color: Color,
        value: String,
        unit: String,
        label: String,
        tag: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: icon)
                        .font(.caption.bold())
                        .foregroundStyle(color)
                }

                Spacer(minLength: 4)

                Text(tag)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(color.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                Text(unit)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.nemoSecondaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var posterPanoramaSection: some View {
        let activeBuckets = summary.panoramaBuckets.filter { $0.count > 0 }

        return VStack(spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.bold())
                        .foregroundStyle(.blue)
                    Text("全库记忆全景")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                }

                Spacer()

                Text("共 \(summary.panoramaTotalCount) 项")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.nemoTertiaryGroupedBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            if !activeBuckets.isEmpty {
                Chart(activeBuckets) { bucket in
                    BarMark(
                        x: .value("数量", bucket.count),
                        y: .value("全景", "分布"),
                        stacking: .normalized
                    )
                    .foregroundStyle(bucket.color)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
                .frame(height: 8)
                .clipShape(Capsule())
            } else {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 8)
            }

            HStack(spacing: 6) {
                ForEach(summary.panoramaBuckets) { bucket in
                    VStack(spacing: 2) {
                        Circle()
                            .fill(bucket.color)
                            .frame(width: 6, height: 6)
                        Text(bucket.label)
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                        Text("\(Int((bucket.ratio * 100).rounded()))%")
                            .font(.system(size: 11, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(Color.nemoTertiaryGroupedBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding(14)
        .background(Color.nemoSecondaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var microHeatmapSection: some View {
        let levels = summary.recentLevels
        let cells: [MicroHeatmapCell] = (0..<84).map { idx in
            let col = idx / 7
            let row = idx % 7
            let level = levels.indices.contains(idx) ? levels[idx] : 0
            return MicroHeatmapCell(id: idx, col: col, invertedRow: 6 - row, level: level)
        }

        return VStack(spacing: 8) {
            HStack {
                Text("近 12 周学习足迹")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                Spacer()
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 10))
                    Text("持续点亮")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(.green)
            }

            Chart(cells) { cell in
                RectangleMark(
                    x: .value("周", Double(cell.col)),
                    y: .value("星期", Double(cell.invertedRow)),
                    width: .fixed(16),
                    height: .fixed(8)
                )
                .foregroundStyle(HeatmapColorScale.cellColor(level: cell.level, colorScheme: colorScheme))
                .cornerRadius(2, style: .continuous)
            }
            .chartXScale(domain: -0.5...11.5)
            .chartYScale(domain: -0.5...6.5)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .frame(height: 82)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.nemoSecondaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var posterFooter: some View {
        VStack(spacing: 10) {
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("“每一步积累都算数 · 见证每日蜕变”")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text("由 Nemo 科学记忆引擎驱动生成")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.nemoSecondaryGroupedBackground)
                        .frame(width: 30, height: 30)
                    Image(systemName: "shield.fill")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

private struct HeatmapShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    let summary: HeatmapShareSummary

    private var currentDateText: String {
        HeatmapDateHelper.todayDisplayDate()
    }

    private var transferItem: HeatmapPosterTransferItem {
        HeatmapPosterTransferItem(
            summary: summary,
            dateText: currentDateText,
            colorScheme: colorScheme,
            displayScale: max(displayScale, 2.0)
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ScrollView(.vertical, showsIndicators: false) {
                    HeatmapSharePosterView(
                        summary: summary,
                        dateText: currentDateText
                    )
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }

                ShareLink(
                    item: transferItem,
                    preview: SharePreview(
                        "Nemo 学习热力图战报（连续 \(summary.currentStreak) 天）",
                        image: Image(systemName: "flame.fill")
                    )
                ) {
                    Label("保存或分享学习海报", systemImage: "square.and.arrow.up")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .nemoPrimaryActionButtonStyle()
                .nemoCapsuleButtonBorderShape()
                .tint(.orange)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .background(Color.nemoGroupedBackground.ignoresSafeArea())
            .navigationTitle("分享学习成就")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
