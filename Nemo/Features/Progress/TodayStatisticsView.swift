import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 今日统计界面状态中枢
@MainActor
@Observable
public final class TodayStatisticsStore {
    public private(set) var todaysWords: [StatisticDisplayItem] = []
    public private(set) var todaysGrammars: [StatisticDisplayItem] = []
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

    public var newWordsCount: Int {
        todaysWords.filter { $0.source == .learned }.count
    }

    public var reviewWordsCount: Int {
        todaysWords.filter { $0.source == .reviewed }.count
    }

    public var newGrammarsCount: Int {
        todaysGrammars.filter { $0.source == .learned }.count
    }

    public var reviewGrammarsCount: Int {
        todaysGrammars.filter { $0.source == .reviewed }.count
    }

    public func word(for id: Int) -> Word? {
        wordMap[id]
    }

    public func grammar(for id: Int) -> Grammar? {
        grammarMap[id]
    }

    /// 异步加载指定重置小时对应的今日统计列表
    public func loadData(resetHour: Int) async {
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

        let learnedWords: [Word] = wordStates.values
            .filter { $0.firstLearnedDate == today && !$0.isSkipped }
            .compactMap { resolvedWordMap[$0.wordId] }
            .sorted { $0.id > $1.id }
        let learnedWordIds = Set(learnedWords.map(\.id))

        let reviewedWords: [Word] = wordStates.values
            .filter { state in
                guard state.lastReviewedDate == today,
                      state.repetitionCount > 0,
                      !state.isSkipped,
                      let firstLearned = state.firstLearnedDate else {
                    return false
                }
                return firstLearned < today && !learnedWordIds.contains(state.wordId)
            }
            .compactMap { resolvedWordMap[$0.wordId] }
            .sorted { $0.id > $1.id }

        let learnedGrammars: [Grammar] = grammarStates.values
            .filter { $0.firstLearnedDate == today && !$0.isSkipped }
            .compactMap { resolvedGrammarMap[$0.grammarId] }
            .sorted { $0.id > $1.id }
        let learnedGrammarIds = Set(learnedGrammars.map(\.id))

        let reviewedGrammars: [Grammar] = grammarStates.values
            .filter { state in
                guard state.lastReviewedDate == today,
                      state.repetitionCount > 0,
                      !state.isSkipped,
                      let firstLearned = state.firstLearnedDate else {
                    return false
                }
                return firstLearned < today && !learnedGrammarIds.contains(state.grammarId)
            }
            .compactMap { resolvedGrammarMap[$0.grammarId] }
            .sorted { $0.id > $1.id }

        self.wordMap = resolvedWordMap
        self.grammarMap = resolvedGrammarMap
        self.todaysWords =
            learnedWords.map { $0.toStatisticItem(source: .learned) } +
            reviewedWords.map { $0.toStatisticItem(source: .reviewed) }
        self.todaysGrammars =
            learnedGrammars.map { $0.toStatisticItem(source: .learned) } +
            reviewedGrammars.map { $0.toStatisticItem(source: .reviewed) }
        self.isLoading = false
    }
}

/// 今日统计界面（对齐 Android StatisticsScreen）
public struct TodayStatisticsView: View {
    @AppStorage(LearningPreferencesConfig.Keys.learningDayResetHour)
    private var storedResetHour: Int = LearningPreferencesConfig.Defaults.learningDayResetHour

    @State private var store = TodayStatisticsStore()
    @State private var showScrollToTop: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ScrollViewReader { scrollProxy in
            ZStack(alignment: .bottomTrailing) {
                Color.nemoGroupedBackground
                    .ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        scrollOffsetProbe
                            .id("TODAY_STATS_TOP")

                        overallDashboardSection

                        wordsSection

                        grammarsSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .coordinateSpace(name: "TODAY_STATS_SCROLL")
                .refreshable {
                    await store.loadData(resetHour: storedResetHour)
                }

                if showScrollToTop {
                    LibraryScrollToTopButton {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                            scrollProxy.scrollTo("TODAY_STATS_TOP", anchor: .top)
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
        .navigationTitle("今日统计")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: storedResetHour) {
            await store.loadData(resetHour: storedResetHour)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoLearningSessionDidFinish"))) { _ in
            Task {
                await store.loadData(resetHour: storedResetHour)
            }
        }
    }

    private var scrollOffsetProbe: some View {
        GeometryReader { proxy in
            let offsetY = proxy.frame(in: .named("TODAY_STATS_SCROLL")).minY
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

    private var overallDashboardSection: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 12),
                GridItem(.flexible(), spacing: 12)
            ],
            spacing: 12
        ) {
            todayStatTile(
                title: "今日新学 (词)",
                count: store.newWordsCount,
                color: .blue,
                systemImage: "checkmark.circle.fill"
            )

            todayStatTile(
                title: "今日复习 (词)",
                count: store.reviewWordsCount,
                color: .green,
                systemImage: "square.stack.3d.up.fill"
            )

            todayStatTile(
                title: "今日新学 (语法)",
                count: store.newGrammarsCount,
                color: .orange,
                systemImage: "book.closed.fill"
            )

            todayStatTile(
                title: "今日复习 (语法)",
                count: store.reviewGrammarsCount,
                color: .indigo,
                systemImage: "clock.arrow.circlepath"
            )
        }
    }

    private func todayStatTile(
        title: String,
        count: Int,
        color: Color,
        systemImage: String
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color)
                    .frame(width: 36, height: 36)

                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text("\(count)")
                    .font(.title3.weight(.bold))
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            color.opacity(colorScheme == .dark ? 0.15 : 0.08),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }

    private var wordsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatisticsSectionTitle("单词 (\(store.todaysWords.count))")

            if !store.todaysWords.isEmpty {
                StatisticsListCard(
                    items: store.todaysWords,
                    isWord: true,
                    showSourceBadge: true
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
                    message: "该日期没有学习任何单词",
                    subtitle: "完成新学或复习后会在此展示",
                    systemImage: "character.book.closed.fill",
                    accentColor: .green
                )
            }
        }
    }

    private var grammarsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatisticsSectionTitle("语法 (\(store.todaysGrammars.count))")

            if !store.todaysGrammars.isEmpty {
                StatisticsListCard(
                    items: store.todaysGrammars,
                    isWord: false,
                    showSourceBadge: true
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
                    message: "该日期没有学习任何语法",
                    subtitle: "完成语法学习后会在此展示",
                    systemImage: "book.closed.fill",
                    accentColor: .green
                )
            }
        }
    }
}

private extension Word {
    func toStatisticItem(source: StatisticSource = .learned) -> StatisticDisplayItem {
        StatisticDisplayItem(
            id: id,
            japanese: japanese,
            hiragana: hiragana,
            chinese: chinese,
            level: level.uppercased(),
            source: source
        )
    }
}

private extension Grammar {
    func toStatisticItem(source: StatisticSource = .learned) -> StatisticDisplayItem {
        StatisticDisplayItem(
            id: id,
            japanese: title,
            hiragana: connectionText,
            chinese: explanationText,
            level: level.uppercased(),
            source: source
        )
    }
}

#Preview {
    NavigationStack {
        TodayStatisticsView()
    }
}
