import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 历史统计等级分布弹窗类型
public enum HistoricalBreakdownKind: String, Identifiable, Sendable {
    case word
    case grammar

    public var id: String { rawValue }
}

/// 历史统计界面状态中枢
@MainActor
@Observable
public final class HistoricalStatisticsStore {
    public private(set) var learnedWords: [StatisticDisplayItem] = []
    public private(set) var learnedGrammars: [StatisticDisplayItem] = []
    public private(set) var wordLevelData: [String: Int] = [:]
    public private(set) var grammarLevelData: [String: Int] = [:]
    public private(set) var wordTotalCountMap: [String: Int] = [:]
    public private(set) var grammarTotalCountMap: [String: Int] = [:]
    public private(set) var wordPredictions: [String: LevelPredictionInfo] = [:]
    public private(set) var grammarPredictions: [String: LevelPredictionInfo] = [:]
    public private(set) var wordOverallPrediction: OverallPredictionSummary? = nil
    public private(set) var grammarOverallPrediction: OverallPredictionSummary? = nil
    public private(set) var isLoading: Bool = true

    private var wordMap: [Int: Word] = [:]
    private var grammarMap: [Int: Grammar] = [:]

    private let learningStorage: LearningLocalStorage
    private let dictionaryStorage: DictionaryLocalStorage

    public init(
        learningStorage: LearningLocalStorage = .shared,
        dictionaryStorage: DictionaryLocalStorage = .shared
    ) {
        self.learningStorage = learningStorage
        self.dictionaryStorage = dictionaryStorage
    }

    public func word(for id: Int) -> Word? {
        wordMap[id]
    }

    public func grammar(for id: Int) -> Grammar? {
        grammarMap[id]
    }

    /// 异步加载全量累计学习记录与 N5~N1 通关预测
    public func loadData(
        resetHour: Int,
        wordDailyGoal: Int,
        grammarDailyGoal: Int
    ) async {
        let clampedResetHour = min(max(resetHour, 0), 23)
        let today = LearningLocalStorage.getLearningDay(resetHour: clampedResetHour)

        async let wordStatesTask = learningStorage.getAllStudyStates()
        async let grammarStatesTask = learningStorage.getAllGrammarStudyStates()
        async let wordsTask = dictionaryStorage.loadWords()
        async let grammarsTask = dictionaryStorage.loadGrammars()

        let wordStates = (try? await wordStatesTask) ?? [:]
        let grammarStates = (try? await grammarStatesTask) ?? [:]
        let activeWords = ((try? await wordsTask) ?? []).filter { !$0.isDelisted }
        let activeGrammars = ((try? await grammarsTask) ?? []).filter { !$0.isDelisted }

        let resolvedWordMap = Dictionary(activeWords.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        let resolvedGrammarMap = Dictionary(activeGrammars.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })

        let learnedWordPairs: [(word: Word, state: WordStudyState)] = wordStates.values
            .filter { $0.repetitionCount > 0 && !$0.isSkipped }
            .compactMap { state in
                guard let word = resolvedWordMap[state.wordId] else { return nil }
                return (word, state)
            }
            .sorted { $0.word.id > $1.word.id }

        let learnedGrammarPairs: [(grammar: Grammar, state: GrammarStudyState)] = grammarStates.values
            .filter { $0.repetitionCount > 0 && !$0.isSkipped }
            .compactMap { state in
                guard let grammar = resolvedGrammarMap[state.grammarId] else { return nil }
                return (grammar, state)
            }
            .sorted { $0.grammar.id > $1.grammar.id }

        let standardLevels = StatisticsPredictionCalculator.standardLevels
        var resolvedWordTotalMap: [String: Int] = [:]
        for level in standardLevels {
            resolvedWordTotalMap[level] = activeWords.filter { $0.level.uppercased() == level }.count
        }

        var resolvedGrammarTotalMap: [String: Int] = [:]
        for grammar in activeGrammars {
            let level = grammar.level.uppercased()
            resolvedGrammarTotalMap[level, default: 0] += 1
        }

        var resolvedWordLevelData: [String: Int] = [:]
        for pair in learnedWordPairs {
            resolvedWordLevelData[pair.word.level.uppercased(), default: 0] += 1
        }

        var resolvedGrammarLevelData: [String: Int] = [:]
        for pair in learnedGrammarPairs {
            resolvedGrammarLevelData[pair.grammar.level.uppercased(), default: 0] += 1
        }

        var wordFallbackDates: [String: Int] = [:]
        var grammarFallbackDates: [String: Int] = [:]
        for level in standardLevels {
            let maxWordDay = learnedWordPairs
                .filter { $0.word.level.uppercased() == level }
                .compactMap { $0.state.lastReviewedDate ?? $0.state.firstLearnedDate }
                .max() ?? 0
            wordFallbackDates[level] = maxWordDay

            let maxGrammarDay = learnedGrammarPairs
                .filter { $0.grammar.level.uppercased() == level }
                .compactMap { $0.state.lastReviewedDate ?? $0.state.firstLearnedDate }
                .max() ?? 0
            grammarFallbackDates[level] = maxGrammarDay
        }

        let recordedWordDates = StatisticsPredictionCalculator.loadWordCompletionDates()
        let recordedGrammarDates = StatisticsPredictionCalculator.loadGrammarCompletionDates()

        let wordPredResult = StatisticsPredictionCalculator.calculatePredictions(
            levels: standardLevels,
            learnedCountMap: resolvedWordLevelData,
            totalCountMap: resolvedWordTotalMap,
            recordedCompletionDates: recordedWordDates,
            fallbackCompletionDates: wordFallbackDates,
            dailyGoal: wordDailyGoal,
            todayEpochDay: today
        ) { level, epochDay in
            StatisticsPredictionCalculator.saveWordCompletionDate(level: level, epochDay: epochDay)
        }

        let grammarPredResult = StatisticsPredictionCalculator.calculatePredictions(
            levels: standardLevels,
            learnedCountMap: resolvedGrammarLevelData,
            totalCountMap: resolvedGrammarTotalMap,
            recordedCompletionDates: recordedGrammarDates,
            fallbackCompletionDates: grammarFallbackDates,
            dailyGoal: grammarDailyGoal,
            todayEpochDay: today
        ) { level, epochDay in
            StatisticsPredictionCalculator.saveGrammarCompletionDate(level: level, epochDay: epochDay)
        }

        self.wordMap = resolvedWordMap
        self.grammarMap = resolvedGrammarMap
        self.learnedWords = learnedWordPairs.map { pair in
            StatisticDisplayItem(
                id: pair.word.id,
                japanese: pair.word.japanese,
                hiragana: pair.word.hiragana,
                chinese: pair.word.chinese,
                level: pair.word.level.uppercased(),
                source: .learned
            )
        }
        self.learnedGrammars = learnedGrammarPairs.map { pair in
            StatisticDisplayItem(
                id: pair.grammar.id,
                japanese: pair.grammar.title,
                hiragana: pair.grammar.connectionText,
                chinese: pair.grammar.explanationText,
                level: pair.grammar.level.uppercased(),
                source: .learned
            )
        }
        self.wordLevelData = resolvedWordLevelData
        self.grammarLevelData = resolvedGrammarLevelData
        self.wordTotalCountMap = resolvedWordTotalMap
        self.grammarTotalCountMap = resolvedGrammarTotalMap
        self.wordPredictions = wordPredResult.predictions
        self.wordOverallPrediction = wordPredResult.overall
        self.grammarPredictions = grammarPredResult.predictions
        self.grammarOverallPrediction = grammarPredResult.overall
        self.isLoading = false
    }
}

/// 历史统计界面（对齐 Android HistoricalStatisticsScreen）
public struct HistoricalStatisticsView: View {
    @AppStorage(LearningPreferencesConfig.Keys.learningDayResetHour)
    private var storedResetHour: Int = LearningPreferencesConfig.Defaults.learningDayResetHour
    @AppStorage(LearningPreferencesConfig.Keys.dailyWordGoal)
    private var storedWordGoal: Int = LearningPreferencesConfig.Defaults.dailyWordGoal
    @AppStorage(LearningPreferencesConfig.Keys.dailyGrammarGoal)
    private var storedGrammarGoal: Int = LearningPreferencesConfig.Defaults.dailyGrammarGoal

    @State private var store = HistoricalStatisticsStore()
    @State private var activeBreakdownKind: HistoricalBreakdownKind? = nil
    @State private var showScrollToTop: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    private var refreshSignature: String {
        "\(storedResetHour)_\(storedWordGoal)_\(storedGrammarGoal)"
    }

    public var body: some View {
        ScrollViewReader { scrollProxy in
            ZStack(alignment: .bottomTrailing) {
                Color.nemoGroupedBackground
                    .ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        scrollOffsetProbe
                            .id("HISTORY_STATS_TOP")

                        summarySection

                        learnedWordsSection

                        learnedGrammarsSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .coordinateSpace(name: "HISTORY_STATS_SCROLL")
                .refreshable {
                    await reloadData()
                }

                if showScrollToTop {
                    LibraryScrollToTopButton {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                            scrollProxy.scrollTo("HISTORY_STATS_TOP", anchor: .top)
                        }
                    }
                    .padding(.trailing, 20)
                    .padding(.bottom, 24)
                }
            }
        }
        .background {
            NemoTabBarFollowsThePush()
        }
        .nemoTopAppBarEffect()
        .navigationTitle("历史统计")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $activeBreakdownKind) { kind in
            switch kind {
            case .word:
                LevelBreakdownSheet(
                    title: "单词等级分布",
                    data: store.wordLevelData,
                    totalData: store.wordTotalCountMap,
                    themeColor: .blue,
                    predictions: store.wordPredictions,
                    overallPrediction: store.wordOverallPrediction,
                    itemUnit: "词"
                )
            case .grammar:
                LevelBreakdownSheet(
                    title: "语法等级分布",
                    data: store.grammarLevelData,
                    totalData: store.grammarTotalCountMap,
                    themeColor: .green,
                    predictions: store.grammarPredictions,
                    overallPrediction: store.grammarOverallPrediction,
                    itemUnit: "条"
                )
            }
        }
        .task(id: refreshSignature) {
            await reloadData()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoLearningSessionDidFinish"))) { _ in
            Task {
                await reloadData()
            }
        }
    }

    private func reloadData() async {
        await store.loadData(
            resetHour: storedResetHour,
            wordDailyGoal: max(storedWordGoal, 1),
            grammarDailyGoal: max(storedGrammarGoal, 1)
        )
    }

    private var scrollOffsetProbe: some View {
        GeometryReader { proxy in
            let offsetY = proxy.frame(in: .named("HISTORY_STATS_SCROLL")).minY
            Color.clear
                .onChange(of: offsetY) { _, newValue in
                    let shouldShow = newValue < -200
                    if shouldShow != showScrollToTop {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            showScrollToTop = shouldShow
                        }
                    }
                }
        }
        .frame(height: 0.1)
    }

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatisticsSectionTitle("累计学习")

            NemoCard(cornerRadius: 22, padding: 12) {
                HStack(spacing: 12) {
                    summaryStatButton(
                        value: "\(store.learnedWords.count)",
                        label: "单词总数",
                        color: .blue,
                        isEnabled: !store.learnedWords.isEmpty
                    ) {
                        activeBreakdownKind = .word
                    }

                    summaryStatButton(
                        value: "\(store.learnedGrammars.count)",
                        label: "语法总数",
                        color: .green,
                        isEnabled: !store.learnedGrammars.isEmpty
                    ) {
                        activeBreakdownKind = .grammar
                    }
                }
            }
        }
    }

    private func summaryStatButton(
        value: String,
        label: String,
        color: Color,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            guard isEnabled else { return }
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            #endif
            action()
        } label: {
            VStack(spacing: 4) {
                Text(value)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)

                Text(label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .background(
                color.opacity(colorScheme == .dark ? 0.14 : 0.08),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.nemoPressable)
    }

    private var learnedWordsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatisticsSectionTitle("已学单词 (\(store.learnedWords.count))")

            if !store.learnedWords.isEmpty {
                StatisticsListCard(
                    items: store.learnedWords,
                    isWord: true,
                    showSourceBadge: false
                ) { item in
                    if let word = store.word(for: item.id) {
                        StatisticsWordDetailView(word: word)
                    } else {
                        ContentUnavailableView("暂无词条详情", systemImage: "text.book.closed")
                    }
                }
            } else if store.isLoading {
                StatisticsListSkeletonCard()
            } else {
                StatisticsEmptyStateCard(
                    message: "暂无单词学习记录",
                    subtitle: "去学习词汇，积累你的专属词库吧",
                    systemImage: "character.book.closed.fill",
                    accentColor: .green
                )
            }
        }
    }

    private var learnedGrammarsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatisticsSectionTitle("已学语法 (\(store.learnedGrammars.count))")

            if !store.learnedGrammars.isEmpty {
                StatisticsListCard(
                    items: store.learnedGrammars,
                    isWord: false,
                    showSourceBadge: false
                ) { item in
                    if let grammar = store.grammar(for: item.id) {
                        StatisticsGrammarDetailView(grammar: grammar)
                    } else {
                        ContentUnavailableView("暂无语法详情", systemImage: "book.closed")
                    }
                }
            } else if store.isLoading {
                StatisticsListSkeletonCard()
            } else {
                StatisticsEmptyStateCard(
                    message: "暂无语法学习记录",
                    subtitle: "去学习语法，掌握核心句型表达吧",
                    systemImage: "book.closed.fill",
                    accentColor: .green
                )
            }
        }
    }
}

#Preview {
    NavigationStack {
        HistoricalStatisticsView()
    }
}
