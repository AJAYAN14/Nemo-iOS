import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 复学清单分类选项卡
public enum LeechTab: String, CaseIterable, Identifiable, Sendable {
    case word
    case grammar

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .word: return "单词"
        case .grammar: return "语法"
        }
    }

    public var accentColor: Color {
        switch self {
        case .word: return .orange
        case .grammar: return .green
        }
    }
}

/// 已冻结水蛭单词条目展示模型
public struct LeechWordEntry: Identifiable, Sendable {
    public var id: Int { word.id }
    public let word: Word
    public let lapseCount: Int
}

/// 已冻结水蛭语法条目展示模型
public struct LeechGrammarEntry: Identifiable, Sendable {
    public var id: Int { grammar.id }
    public let grammar: Grammar
    public let lapseCount: Int
}

/// 复学清单状态中枢
@MainActor
@Observable
public final class LeechManagementStore {
    public var selectedTab: LeechTab = .word
    public private(set) var skippedWords: [LeechWordEntry] = []
    public private(set) var skippedGrammars: [LeechGrammarEntry] = []
    public private(set) var isLoading: Bool = true
    public private(set) var recoveringWordIds: Set<Int> = []
    public private(set) var recoveringGrammarIds: Set<Int> = []
    public private(set) var toastMessage: String? = nil
    public private(set) var toastIsError: Bool = false

    private let learningStorage: LearningLocalStorage
    private let dictionaryStorage: DictionaryLocalStorage
    private var toastTask: Task<Void, Never>? = nil

    public init(
        learningStorage: LearningLocalStorage = .shared,
        dictionaryStorage: DictionaryLocalStorage = .shared
    ) {
        self.learningStorage = learningStorage
        self.dictionaryStorage = dictionaryStorage
    }

    /// 异步加载已冻结的单词与语法条目
    public func loadData() async {
        isLoading = true
        do {
            async let wordStatesTask = learningStorage.getSkippedStudyStates()
            async let grammarStatesTask = learningStorage.getSkippedGrammarStudyStates()
            async let allWordsTask = dictionaryStorage.loadWords()
            async let allGrammarsTask = dictionaryStorage.loadGrammars()

            let (wordStates, grammarStates, allWords, allGrammars) = try await (
                wordStatesTask,
                grammarStatesTask,
                allWordsTask,
                allGrammarsTask
            )

            let wordMap = Dictionary(allWords.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            let grammarMap = Dictionary(allGrammars.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })

            self.skippedWords = wordStates.compactMap { state in
                guard let word = wordMap[state.wordId], !word.isDelisted else { return nil }
                return LeechWordEntry(word: word, lapseCount: state.lapseCount)
            }

            self.skippedGrammars = grammarStates.compactMap { state in
                guard let grammar = grammarMap[state.grammarId], !grammar.isDelisted else { return nil }
                return LeechGrammarEntry(grammar: grammar, lapseCount: state.lapseCount)
            }
        } catch {
            showToast("加载复学清单失败", isError: true)
        }
        isLoading = false
    }

    /// 恢复指定冻结单词至复习队列
    public func recoverWord(_ wordId: Int) async {
        guard !recoveringWordIds.contains(wordId) else { return }
        recoveringWordIds.insert(wordId)
        defer { recoveringWordIds.remove(wordId) }

        do {
            try await learningStorage.recoverLeechWord(wordId: wordId)
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                skippedWords.removeAll { $0.id == wordId }
            }
            #if canImport(UIKit)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            showToast("已恢复单词，重新加入复习队列", isError: false)
        } catch {
            showToast("恢复失败，请重试", isError: true)
        }
    }

    /// 恢复指定冻结语法至复习队列
    public func recoverGrammar(_ grammarId: Int) async {
        guard !recoveringGrammarIds.contains(grammarId) else { return }
        recoveringGrammarIds.insert(grammarId)
        defer { recoveringGrammarIds.remove(grammarId) }

        do {
            try await learningStorage.recoverLeechGrammar(grammarId: grammarId)
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                skippedGrammars.removeAll { $0.id == grammarId }
            }
            #if canImport(UIKit)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            showToast("已恢复语法，重新加入复习队列", isError: false)
        } catch {
            showToast("恢复失败，请重试", isError: true)
        }
    }

    private func showToast(_ message: String, isError: Bool) {
        toastTask?.cancel()
        self.toastMessage = message
        self.toastIsError = isError
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}

/// 复学清单（水蛭冻结卡片管理）视图
public struct LeechManagementView: View {
    @State private var store = LeechManagementStore()

    public init() {}

    public var body: some View {
        ZStack(alignment: .top) {
            Color.nemoGroupedBackground
                .ignoresSafeArea()

            VStack(spacing: 14) {
                tabSwitcher
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                if store.isLoading {
                    Spacer()
                    ProgressView("正在加载复学清单...")
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    contentView
                }
            }

            if let toast = store.toastMessage {
                toastBanner(message: toast, isError: store.toastIsError)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: store.toastMessage)
        .nemoTopAppBarEffect()
        .navigationTitle("复学清单")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .background {
            NemoTabBarFollowsThePush()
        }
        .task {
            await store.loadData()
        }
        .refreshable {
            await store.loadData()
        }
    }

    private var tabSwitcher: some View {
        HStack(spacing: 12) {
            ForEach(LeechTab.allCases) { tab in
                let count = tab == .word ? store.skippedWords.count : store.skippedGrammars.count
                let isSelected = store.selectedTab == tab
                let accent = tab.accentColor

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        store.selectedTab = tab
                    }
                } label: {
                    Text("\(tab.title) (\(count))")
                        .font(.subheadline.weight(isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? .white : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(
                            Capsule()
                                .fill(isSelected ? accent : Color.nemoSecondaryGroupedBackground)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? Color.clear : Color.primary.opacity(0.08),
                                    lineWidth: 0.5
                                )
                        )
                }
                .buttonStyle(.nemoPressable)
            }
        }
    }

    @ViewBuilder
    private var contentView: some View {
        switch store.selectedTab {
        case .word:
            if store.skippedWords.isEmpty {
                ContentUnavailableView(
                    "暂无已冻结的单词",
                    systemImage: "checkmark.circle.fill",
                    description: Text("目前没有被水蛭哨兵冻结或手动暂停的单词卡片")
                )
                .foregroundStyle(.orange, .secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(store.skippedWords) { entry in
                            leechCard(
                                title: entry.word.japanese,
                                subtitle: [entry.word.hiragana, entry.word.chinese]
                                    .filter { !$0.isEmpty }
                                    .joined(separator: "  "),
                                lapseCount: entry.lapseCount,
                                accentColor: .orange,
                                isRecovering: store.recoveringWordIds.contains(entry.id)
                            ) {
                                Task {
                                    await store.recoverWord(entry.id)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }

        case .grammar:
            if store.skippedGrammars.isEmpty {
                ContentUnavailableView(
                    "暂无已冻结的语法",
                    systemImage: "checkmark.circle.fill",
                    description: Text("目前没有被水蛭哨兵冻结或手动暂停的语法卡片")
                )
                .foregroundStyle(.green, .secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(store.skippedGrammars) { entry in
                            leechCard(
                                title: entry.grammar.title,
                                subtitle: entry.grammar.explanationText,
                                lapseCount: entry.lapseCount,
                                accentColor: .green,
                                isRecovering: store.recoveringGrammarIds.contains(entry.id)
                            ) {
                                Task {
                                    await store.recoverGrammar(entry.id)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private func leechCard(
        title: String,
        subtitle: String,
        lapseCount: Int,
        accentColor: Color,
        isRecovering: Bool,
        onRecover: @escaping () -> Void
    ) -> some View {
        NemoCard(cornerRadius: 20, padding: 18) {
            HStack(spacing: 14) {
                Capsule()
                    .fill(accentColor)
                    .frame(width: 4, height: 38)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if lapseCount > 0 {
                            Text("遗忘 \(lapseCount) 次")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accentColor)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(accentColor.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }

                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Button(action: onRecover) {
                    ZStack {
                        Circle()
                            .fill(accentColor.opacity(0.14))
                            .frame(width: 38, height: 38)

                        if isRecovering {
                            ProgressView()
                                .controlSize(.small)
                                .tint(accentColor)
                        } else {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(accentColor)
                        }
                    }
                }
                .buttonStyle(.nemoPressable)
                .disabled(isRecovering)
                .accessibilityLabel("恢复至复习队列")
            }
        }
    }

    private func toastBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .red : .green)
            Text(message)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThickMaterial)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 8, y: 4)
    }
}

#Preview {
    NavigationStack {
        LeechManagementView()
    }
}
