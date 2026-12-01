import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 学习足迹热力图与记忆全景页面
public struct ActivityHeatmapView: View {
    @AppStorage(LearningPreferencesConfig.Keys.learningDayResetHour) private var storedResetHour: Int = LearningPreferencesConfig.Defaults.learningDayResetHour

    @State private var days: [HeatmapDayItem] = []
    @State private var selectedDay: HeatmapDayItem? = nil
    @State private var totalActiveDays: Int = 0
    @State private var currentStreak: Int = 0
    @State private var longestStreak: Int = 0
    @State private var bestDayCount: Int = 0
    @State private var bestDayDate: Int = 0
    @State private var dailyAverage: Int = 0
    @State private var todayCount: Int = 0
    @State private var masteredCount: Int = 0
    @State private var learningCount: Int = 0
    @State private var dueCount: Int = 0
    @State private var totalDictionaryCount: Int = 0
    @State private var isLoading: Bool = true
    @State private var showShareSheet: Bool = false

    public init() {}

    private struct HeatmapDayItem: Identifiable, Equatable {
        let epochDay: Int
        let count: Int
        let level: Int
        var id: Int { epochDay }

        var formattedDate: String {
            let date = Date(timeIntervalSince1970: TimeInterval(epochDay) * 86_400)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy年MM月dd日"
            return formatter.string(from: date)
        }

        var shortDate: String {
            let date = Date(timeIntervalSince1970: TimeInterval(epochDay) * 86_400)
            let formatter = DateFormatter()
            formatter.dateFormat = "MM/dd"
            return formatter.string(from: date)
        }
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 22) {
                annualHeatmapSection

                if !isLoading {
                    memoryPanoramaSection
                    highlightsGridSection

                    Text("日复一日的微光，终将汇成星海")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color.nemoGroupedBackground.ignoresSafeArea())
        .navigationTitle("学习热力图")
        .navigationBarTitleDisplayMode(.inline)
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
                totalActiveDays: totalActiveDays,
                currentStreak: currentStreak,
                longestStreak: longestStreak,
                bestDayCount: bestDayCount,
                totalCount: days.reduce(0) { $0 + $1.count }
            )
        }
        .task(id: storedResetHour) {
            await loadHeatmapData()
        }
    }

    private var annualHeatmapSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            NemoSectionHeader("年度学习足迹")
                .padding(.horizontal, 4)

            if isLoading {
                NemoCard(cornerRadius: 24, padding: 24) {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
            } else {
                NemoCard(cornerRadius: 24, padding: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            if let selectedDay {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(colorForLevel(selectedDay.level))
                                        .frame(width: 8, height: 8)
                                    Text("\(selectedDay.formattedDate)：学习 \(selectedDay.count) 项")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                }
                            } else {
                                let totalYearCount = days.reduce(0) { $0 + $1.count }
                                Text("近一年累计 \(totalYearCount) 项 · 活跃 \(totalActiveDays) 天")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Text("少")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                ForEach(0..<5, id: \.self) { level in
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(colorForLevel(level))
                                        .frame(width: 10, height: 10)
                                }
                                Text("多")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                let weeks = groupedWeeks()
                                HStack(alignment: .top, spacing: 4) {
                                    ForEach(Array(weeks.enumerated()), id: \.offset) { weekIdx, week in
                                        VStack(spacing: 4) {
                                            ForEach(week) { day in
                                                let isSelected = selectedDay?.epochDay == day.epochDay
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .fill(colorForLevel(day.level))
                                                    .frame(width: 13, height: 13)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                            .strokeBorder(isSelected ? Color.primary : Color.clear, lineWidth: 1.5)
                                                    )
                                                    .onTapGesture {
                                                        #if canImport(UIKit)
                                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                        #endif
                                                        selectedDay = day
                                                    }
                                            }
                                        }
                                        .id(weekIdx)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .onAppear {
                                let lastWeek = max(groupedWeeks().count - 1, 0)
                                proxy.scrollTo(lastWeek, anchor: .trailing)
                            }
                        }
                    }
                }
            }
        }
    }

    private var memoryPanoramaSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            NemoSectionHeader("记忆全景")
                .padding(.horizontal, 4)

            NemoCard(cornerRadius: 24, padding: 18) {
                VStack(spacing: 14) {
                    let safeTotal = max(totalDictionaryCount, 1)
                    let masteredFrac = CGFloat(masteredCount) / CGFloat(safeTotal)
                    let learningFrac = CGFloat(learningCount) / CGFloat(safeTotal)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.06))
                            HStack(spacing: 2) {
                                if masteredFrac > 0 {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color.green)
                                        .frame(width: max(geo.size.width * masteredFrac, 4))
                                }
                                if learningFrac > 0 {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color.blue)
                                        .frame(width: max(geo.size.width * learningFrac, 4))
                                }
                            }
                        }
                    }
                    .frame(height: 10)
                    .clipShape(Capsule())

                    HStack {
                        panoramaItem(title: "已掌握", value: masteredCount, color: .green)
                        Divider().frame(height: 28)
                        panoramaItem(title: "学习中", value: learningCount, color: .blue)
                        Divider().frame(height: 28)
                        panoramaItem(title: "待复习", value: dueCount, color: .orange)
                        Divider().frame(height: 28)
                        panoramaItem(title: "词库总量", value: totalDictionaryCount, color: .secondary)
                    }
                }
            }
        }
    }

    private var highlightsGridSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            NemoSectionHeader("数据高光")
                .padding(.horizontal, 4)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                highlightCard(
                    icon: "flame.fill",
                    color: .orange,
                    title: "当前连续打卡",
                    value: "\(currentStreak)",
                    unit: "天",
                    subtitle: "历史最长 \(longestStreak) 天"
                )

                highlightCard(
                    icon: "bolt.fill",
                    color: .blue,
                    title: "累计活跃天数",
                    value: "\(totalActiveDays)",
                    unit: "天",
                    subtitle: "日均学习 \(dailyAverage) 项"
                )

                highlightCard(
                    icon: "trophy.fill",
                    color: .purple,
                    title: "单日最佳记录",
                    value: "\(bestDayCount)",
                    unit: "项",
                    subtitle: bestDayDate > 0 ? "发生于 \(HeatmapDayItem(epochDay: bestDayDate, count: bestDayCount, level: 4).shortDate)" : "暂无记录"
                )

                highlightCard(
                    icon: "checkmark.seal.fill",
                    color: .green,
                    title: "今日完成总量",
                    value: "\(todayCount)",
                    unit: "项",
                    subtitle: "含新学与复习巩固"
                )
            }
        }
    }

    private func panoramaItem(title: String, value: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text("\(value)")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity)
    }

    private func highlightCard(
        icon: String,
        color: Color,
        title: String,
        value: String,
        unit: String,
        subtitle: String
    ) -> some View {
        NemoCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(color.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.subheadline.bold())
                        .foregroundStyle(color)
                }

                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value)
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.primary)
                    Text(unit)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }

                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func colorForLevel(_ level: Int) -> Color {
        switch level {
        case 1: return Color.orange.opacity(0.30)
        case 2: return Color.orange.opacity(0.55)
        case 3: return Color.orange.opacity(0.80)
        case 4: return Color.orange
        default: return Color.primary.opacity(0.06)
        }
    }

    private func groupedWeeks() -> [[HeatmapDayItem]] {
        guard !days.isEmpty else { return [] }
        var weeks: [[HeatmapDayItem]] = []
        var idx = 0
        while idx < days.count {
            let end = min(idx + 7, days.count)
            weeks.append(Array(days[idx..<end]))
            idx = end
        }
        return weeks
    }

    private func loadHeatmapData() async {
        isLoading = true
        let resetHour = min(max(storedResetHour, 0), 23)
        let today = LearningLocalStorage.getLearningDay(resetHour: resetHour)
        let learningStorage = LearningLocalStorage.shared
        let dictionaryStorage = DictionaryLocalStorage.shared

        let allRecords = (try? await learningStorage.getAllRecords()) ?? [:]
        let wordStates = (try? await learningStorage.getAllStudyStates()) ?? [:]
        let grammarStates = (try? await learningStorage.getAllGrammarStudyStates()) ?? [:]
        let allWords = (try? await dictionaryStorage.loadWords()) ?? []
        let allGrammars = (try? await dictionaryStorage.loadGrammars()) ?? []

        let startDay = today - 363
        var generated: [HeatmapDayItem] = []
        generated.reserveCapacity(364)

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
            let level: Int
            switch count {
            case 0: level = 0
            case 1...10: level = 1
            case 11...30: level = 2
            case 31...60: level = 3
            default: level = 4
            }
            generated.append(HeatmapDayItem(epochDay: day, count: count, level: level))
        }

        // 计算历史最长连续天数
        let sortedActiveDays = allRecords.values.filter { $0.totalCount > 0 }.map(\.date).sorted()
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

        let dueWords = (try? await learningStorage.getDueWordCount(today: today)) ?? 0
        let dueGrammars = (try? await learningStorage.getDueGrammarCount(today: today)) ?? 0
        let streak = (try? await learningStorage.calculateCurrentStreak(today: today)) ?? 0

        let masteredWords = wordStates.values.filter { $0.type == 2 && $0.repetitionCount > 0 && !$0.isSkipped }.count
        let masteredGrammars = grammarStates.values.filter { $0.type == 2 && $0.repetitionCount > 0 && !$0.isSkipped }.count
        let learningWords = wordStates.values.filter { ($0.type == 1 || $0.type == 3) && !$0.isSkipped }.count
        let learningGrammars = grammarStates.values.filter { ($0.type == 1 || $0.type == 3) && !$0.isSkipped }.count

        self.days = generated
        self.totalActiveDays = activeCount
        self.bestDayCount = maxCount
        self.bestDayDate = maxDate
        self.dailyAverage = activeCount > 0 ? max(sumCount / activeCount, 1) : 0
        self.todayCount = allRecords[today]?.totalCount ?? 0
        self.currentStreak = streak
        self.longestStreak = max(bestStreak, streak)
        self.masteredCount = masteredWords + masteredGrammars
        self.learningCount = learningWords + learningGrammars
        self.dueCount = dueWords + dueGrammars
        self.totalDictionaryCount = allWords.count + allGrammars.count
        self.isLoading = false
    }
}

private struct HeatmapShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    let totalActiveDays: Int
    let currentStreak: Int
    let longestStreak: Int
    let bestDayCount: Int
    let totalCount: Int

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Label("连续打卡 \(currentStreak) 天", systemImage: "flame.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.22))
                            .clipShape(Capsule())
                        Spacer()
                        Text("Nemo 学习足迹")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("近一年累计完成")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                        Text("\(totalCount) 项")
                            .font(.system(size: 44, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }

                    Divider().overlay(Color.white.opacity(0.25))

                    HStack {
                        statCol(title: "活跃天数", val: "\(totalActiveDays) 天")
                        Spacer()
                        statCol(title: "最长连续", val: "\(longestStreak) 天")
                        Spacer()
                        statCol(title: "单日最佳", val: "\(bestDayCount) 项")
                    }
                }
                .padding(24)
                .background(
                    LinearGradient(
                        colors: [.orange, .pink],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 24)

                ShareLink(
                    item: "我在 Nemo 已连续打卡 \(currentStreak) 天，近一年累计完成 \(totalCount) 项日语学习！",
                    subject: Text("Nemo 学习足迹"),
                    message: Text("我的日语学习热力图战报")
                ) {
                    Label("分享学习战报", systemImage: "square.and.arrow.up")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .nemoPrimaryActionButtonStyle()
                .nemoCapsuleButtonBorderShape()
                .tint(.orange)
                .padding(.horizontal, 24)

                Spacer()
            }
            .background(Color.nemoGroupedBackground.ignoresSafeArea())
            .navigationTitle("分享学习足迹")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func statCol(title: String, val: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.8))
            Text(val)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
        }
    }
}
