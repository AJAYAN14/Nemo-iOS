//
//  ProgressHomeView.swift
//  Nemo
//

import SwiftUI

/// 学习进度仪表盘主视图
///
/// 汇总展示艾宾浩斯复习曲线、学习轨迹统计、核心词库入口与难点突破专项。
public struct ProgressHomeView: View {
    @AppStorage(LearningPreferencesConfig.Keys.dailyWordGoal) private var storedWordGoal: Int = LearningPreferencesConfig.Defaults.dailyWordGoal
    @AppStorage(LearningPreferencesConfig.Keys.dailyGrammarGoal) private var storedGrammarGoal: Int = LearningPreferencesConfig.Defaults.dailyGrammarGoal
    @AppStorage(LearningPreferencesConfig.Keys.learningDayResetHour) private var storedResetHour: Int = LearningPreferencesConfig.Defaults.learningDayResetHour

    @State private var totalProgressFraction: Double = 0.0
    @State private var totalMastered: Int = 0
    @State private var totalWords: Int = 0
    @State private var todayLearned: Int = 0
    @State private var dailyStreak: Int = 0
    @State private var totalDue: Int = 0
    @State private var totalStudyDays: Int = 0
    @State private var weekStudyDays: Int = 0

    private var combinedDailyGoal: Int {
        max(storedWordGoal, 1) + max(storedGrammarGoal, 1)
    }

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // 1. 学习摘要便当盒轮播卡片
                learningSummarySection

                // 2. 统计与分析 分区
                statsAnalysisSection

                // 3. 资料与词库 分区
                materialsSection

                // 4. 强化与突破 分区
                reinforceSection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color.nemoGroupedBackground)
        .nemoTopAppBarEffect()
        .navigationTitle("进度")
        .navigationBarTitleDisplayMode(.large)
        .task {
            await refreshProgressStats()
        }
        .onAppear {
            Task { await refreshProgressStats() }
        }
        .onChange(of: storedResetHour) { _, _ in
            Task { await refreshProgressStats() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoLearningSessionDidFinish"))) { _ in
            Task { await refreshProgressStats() }
        }
    }

    // MARK: - 学习摘要卡片
    private var learningSummarySection: some View {
        LearningSummaryCarouselCard(
            progress: totalProgressFraction,
            masteredCount: totalMastered,
            totalWords: totalWords,
            todayLearned: todayLearned,
            dailyGoal: combinedDailyGoal,
            unmasteredCount: max(0, totalWords - totalMastered),
            studyStreak: dailyStreak,
            dueCount: totalDue,
            totalStudyDays: totalStudyDays,
            weekStudyDays: weekStudyDays
        )
    }

    private func refreshProgressStats() async {
        let resetHour = min(max(storedResetHour, 0), 23)
        let today = LearningLocalStorage.getLearningDay(resetHour: resetHour)

        let learningStorage = LearningLocalStorage.shared
        let dictionaryStorage = DictionaryLocalStorage.shared

        let allWords = ((try? await dictionaryStorage.loadWords()) ?? []).filter { !$0.isDelisted }
        let allGrammars = ((try? await dictionaryStorage.loadGrammars()) ?? []).filter { !$0.isDelisted }
        let validWordIds = allWords.isEmpty ? nil : Set(allWords.map(\.id))
        let validGrammarIds = allGrammars.isEmpty ? nil : Set(allGrammars.map(\.id))

        let standardWordCount = allWords.filter { JLPTLevel.ascendingStudyLevels.contains($0.jlptLevel) }.count
        let resolvedWordTotal = standardWordCount > 0 ? standardWordCount : allWords.count
        let resolvedTotalItems = resolvedWordTotal + allGrammars.count

        let wordStates = (try? await learningStorage.getAllStudyStates()) ?? [:]
        let grammarStates = (try? await learningStorage.getAllGrammarStudyStates()) ?? [:]
        let masteredWords = wordStates.values.filter { state in
            if let validWordIds, !validWordIds.contains(state.wordId) { return false }
            return state.repetitionCount > 0 && !state.isSkipped
        }.count
        let masteredGrammars = grammarStates.values.filter { state in
            if let validGrammarIds, !validGrammarIds.contains(state.grammarId) { return false }
            return state.repetitionCount > 0 && !state.isSkipped
        }.count
        let resolvedMastered = masteredWords + masteredGrammars

        let todayRecord = try? await learningStorage.reconcileTodayStudyRecord(
            today: today,
            validWordIds: validWordIds,
            validGrammarIds: validGrammarIds
        )
        let resolvedTodayLearned = (todayRecord?.learnedWords ?? 0) + (todayRecord?.learnedGrammars ?? 0)

        let dueWords = (try? await learningStorage.getDueWordCount(today: today, validWordIds: validWordIds)) ?? 0
        let dueGrammars = (try? await learningStorage.getDueGrammarCount(today: today, validGrammarIds: validGrammarIds)) ?? 0

        let streak = (try? await learningStorage.calculateCurrentStreak(today: today)) ?? 0
        let allRecords = (try? await learningStorage.getAllRecords()) ?? [:]
        let activeDays = Set(allRecords.values.filter { $0.totalCount > 0 }.map(\.date))

        self.totalWords = resolvedTotalItems
        self.totalMastered = resolvedMastered
        self.totalProgressFraction = resolvedTotalItems > 0
            ? min(max(Double(resolvedMastered) / Double(resolvedTotalItems), 0.0), 1.0)
            : 0.0
        self.todayLearned = resolvedTodayLearned
        self.totalDue = dueWords + dueGrammars
        self.dailyStreak = streak
        self.totalStudyDays = activeDays.count
        self.weekStudyDays = calculateWeekStudyDays(activeDays: activeDays, today: today)
    }

    private func calculateWeekStudyDays(activeDays: Set<Int>, today: Int) -> Int {
        // 1970-01-01 为星期四；按周一为一周起点推算本周首日 EpochDay
        let dayOfWeekMondayBased = ((today + 3) % 7 + 7) % 7
        let weekStart = today - dayOfWeekMondayBased
        return activeDays.filter { $0 >= weekStart && $0 <= today }.count
    }

    // MARK: - 统计与分析 分区
    private var statsAnalysisSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("统计与分析")

            NemoCard(cornerRadius: 20, padding: 8) {
                VStack(spacing: 0) {
                    dashboardNavigationRow(
                        icon: "chart.bar.xaxis",
                        tint: .red,
                        title: "今日统计",
                        subtitle: "今日学习词汇与语法概览",
                        showDivider: true
                    ) {
                        TodayStatisticsView()
                    }

                    dashboardNavigationRow(
                        icon: "clock.arrow.circlepath",
                        tint: .purple,
                        title: "历史统计",
                        subtitle: "查看历史学习趋势与记录",
                        showDivider: true
                    ) {
                        HistoricalStatisticsView()
                    }

                    dashboardNavigationRow(
                        icon: "waveform.path.ecg",
                        tint: .green,
                        title: "遗忘曲线",
                        subtitle: "查看艾宾浩斯记忆模型分析",
                        showDivider: true
                    ) {
                        ForgettingCurveView()
                            .toolbar(.hidden, for: .tabBar)
                    }

                    dashboardNavigationRow(
                        icon: "calendar",
                        tint: .blue,
                        title: "学习日历",
                        subtitle: "按月查看每日学习轨迹",
                        showDivider: false
                    ) {
                        LearningCalendarView()
                            .toolbar(.hidden, for: .tabBar)
                    }
                }
            }
        }
    }

    // MARK: - 资料与词库 分区
    private var materialsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("资料与词库")

            NemoCard(cornerRadius: 20, padding: 8) {
                VStack(spacing: 0) {
                    dashboardNavigationRow(
                        icon: "textformat.abc",
                        tint: .orange,
                        title: "单词列表",
                        subtitle: "浏览所有已录入单词",
                        showDivider: true
                    ) {
                        WordListView()
                    }

                    dashboardNavigationRow(
                        icon: "book.pages.fill",
                        tint: .indigo,
                        title: "语法列表",
                        subtitle: "浏览所有日语语法条目",
                        showDivider: true
                    ) {
                        GrammarListView()
                    }

                    dashboardNavigationRow(
                        icon: "square.grid.2x2.fill",
                        tint: .teal,
                        title: "分类词汇",
                        subtitle: "按场景分类的实用词汇库",
                        showDivider: true
                    ) {
                        CategoryClassificationView(title: "分类词汇")
                    }

                    dashboardItemRow(
                        icon: "sparkles",
                        tint: .mint,
                        title: "地道表达",
                        subtitle: "精选地道日语表达库",
                        showDivider: false
                    )
                }
            }
        }
    }

    // MARK: - 强化与突破 分区
    private var reinforceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("强化与突破")

            NemoCard(cornerRadius: 20, padding: 8) {
                VStack(spacing: 0) {
                    dashboardNavigationRow(
                        icon: "gamecontroller.fill",
                        tint: .cyan,
                        title: "分类练习",
                        subtitle: "针对特定场景的强化专项",
                        showDivider: true
                    ) {
                        CategoryClassificationView(title: "分类练习")
                    }

                    dashboardNavigationRow(
                        icon: "flame.circle.fill",
                        tint: .red,
                        title: "复学清单",
                        subtitle: "难点项召回与复习",
                        showDivider: false
                    ) {
                        LeechManagementView()
                    }
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        NemoSectionHeader(title)
            .padding(.horizontal, 4)
    }

    private func dashboardNavigationRow<Destination: View>(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        showDivider: Bool,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        VStack(spacing: 0) {
            NavigationLink(destination: destination) {
                HStack(spacing: 12) {
                    // 图标徽章：29x29 pt，G2 连续平滑圆角 9 pt
                    Image(systemName: icon)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 29, height: 29)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(tint)
                        )

                    // 标题与副标题排版：17 pt 标题搭配 13 pt 脚注说明
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.body)
                            .foregroundStyle(.primary)

                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)

                    // 右侧导航展开箭头
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .frame(minHeight: 63)
            }
            .buttonStyle(.nemoPressable)

            if showDivider {
                // 8(边距) + 29(图标宽) + 12(间距) = 49 pt，精确对齐文字左侧边缘
                Divider()
                    .padding(.leading, 49)
            }
        }
    }

    private func dashboardItemRow(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        showDivider: Bool,
        action: @escaping () -> Void = {}
    ) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 12) {
                    // 图标徽章：29x29 pt，G2 连续平滑圆角 9 pt
                    Image(systemName: icon)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 29, height: 29)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(tint)
                        )

                    // 标题与副标题排版：17 pt 标题搭配 13 pt 脚注说明
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.body)
                            .foregroundStyle(.primary)

                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)

                    // 右侧导航展开箭头
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .frame(minHeight: 63)
            }
            .buttonStyle(.nemoPressable)

            if showDivider {
                // 8(边距) + 29(图标宽) + 12(间距) = 49 pt，精确对齐文字左侧边缘
                Divider()
                    .padding(.leading, 49)
            }
        }
    }
}

#Preview {
    NavigationStack {
        ProgressHomeView()
    }
}
