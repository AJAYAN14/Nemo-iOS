import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 词性分类专题枚举（对齐 Android 12 类词性与外来语专题规则）
public enum WordCategoryKind: String, CaseIterable, Identifiable, Sendable {
    case noun
    case adj
    case verb
    case adv
    case rentai
    case conj
    case exclam
    case particle
    case prefix
    case suffix
    case expression
    case kata

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .noun: return "名词"
        case .adj: return "形容词"
        case .verb: return "动词"
        case .adv: return "副词"
        case .rentai: return "连体词"
        case .conj: return "接续词"
        case .exclam: return "感叹词"
        case .particle: return "助词"
        case .prefix: return "接头词"
        case .suffix: return "接尾词"
        case .expression: return "固定表达"
        case .kata: return "外来语"
        }
    }

    public var subtitle: String {
        switch self {
        case .noun: return "名・代・事物概念"
        case .adj: return "イ形・ナ形描述词"
        case .verb: return "自・他・自他动词"
        case .adv: return "程度・时间・情态副词"
        case .rentai: return "专饰体言的连体词"
        case .conj: return "句间逻辑衔接词"
        case .exclam: return "语气感叹与应答词"
        case .particle: return "格・接续・终助词"
        case .prefix: return "接续词首的接头词"
        case .suffix: return "派生后缀接尾词"
        case .expression: return "惯用表达与固定连语"
        case .kata: return "片假名与英文词源外来语"
        }
    }

    public var iconName: String {
        switch self {
        case .noun: return "book.closed.fill"
        case .adj: return "sparkles"
        case .verb: return "figure.run"
        case .adv: return "slider.horizontal.3"
        case .rentai: return "link"
        case .conj: return "arrow.triangle.branch"
        case .exclam: return "megaphone.fill"
        case .particle: return "puzzlepiece.fill"
        case .prefix: return "arrow.right.to.line"
        case .suffix: return "arrow.left.to.line"
        case .expression: return "quote.bubble.fill"
        case .kata: return "globe"
        }
    }

    public var accentColor: Color {
        switch self {
        case .noun: return .blue
        case .adj: return .purple
        case .verb: return .orange
        case .adv: return .teal
        case .rentai: return .indigo
        case .conj: return .cyan
        case .exclam: return .pink
        case .particle: return .green
        case .prefix: return .mint
        case .suffix: return .teal
        case .expression: return .orange
        case .kata: return .blue
        }
    }

    public static var sections: [(title: String, items: [WordCategoryKind])] {
        [
            ("核心实词", [.noun, .adj, .verb, .adv]),
            ("句法连接", [.rentai, .conj, .exclam, .particle]),
            ("构词与专题", [.prefix, .suffix, .expression, .kata])
        ]
    }

    public func matches(_ word: Word) -> Bool {
        guard !word.isDelisted else { return false }
        let pos = (word.pos ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        switch self {
        case .noun:
            return pos.hasPrefix("名") || pos.hasPrefix("代")
        case .adj:
            return pos.hasPrefix("イ形") || pos.hasPrefix("ナ形")
        case .verb:
            return pos.hasPrefix("他動") || pos.hasPrefix("自動") || pos.hasPrefix("自他動")
        case .adv:
            return pos.hasPrefix("副")
        case .rentai:
            return pos == "連体"
        case .conj:
            return pos.hasPrefix("接") && !pos.hasPrefix("接尾") && !pos.hasPrefix("接頭")
        case .exclam:
            return pos.hasPrefix("嘆")
        case .particle:
            return pos.hasPrefix("助")
        case .prefix:
            return pos.hasPrefix("接頭")
        case .suffix:
            return pos.hasPrefix("接尾")
        case .expression:
            return pos.hasPrefix("連語") || pos.contains("惯用") || pos.contains("固定")
        case .kata:
            return Self.isLoanWord(word)
        }
    }

    private static func isLoanWord(_ word: Word) -> Bool {
        let hasEnglish = word.japanese.unicodeScalars.contains {
            (0x41...0x5A).contains($0.value) || (0x61...0x7A).contains($0.value)
        }
        if hasEnglish { return true }
        return isPureKatakana(word.japanese) || isPureKatakana(word.hiragana)
    }

    private static func isPureKatakana(_ text: String) -> Bool {
        let ignoreSet = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "ー・·-～〜()（）"))
        let filteredScalars = text.unicodeScalars.filter { !ignoreSet.contains($0) }
        guard !filteredScalars.isEmpty else { return false }
        return filteredScalars.allSatisfy { (0x30A0...0x30FF).contains($0.value) }
    }
}

/// 专项分类词汇选择视图
public struct CategoryClassificationView: View {
    public let title: String

    @State private var allWords: [Word] = []
    @State private var isLoading: Bool = true

    public init(title: String = "分类词汇") {
        self.title = title
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(WordCategoryKind.sections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        NemoSectionHeader(section.title)
                            .padding(.horizontal, 4)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(section.items) { category in
                                let matchedWords = wordsForCategory(category)
                                NavigationLink {
                                    CategoryCardBrowseView(
                                        title: category.title,
                                        words: matchedWords,
                                        categoryId: category.rawValue
                                    )
                                    .toolbar(.hidden, for: .tabBar)
                                } label: {
                                    NemoCard(cornerRadius: 20, padding: 14) {
                                        VStack(alignment: .leading, spacing: 12) {
                                            HStack {
                                                ZStack {
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .fill(category.accentColor.opacity(0.14))
                                                        .frame(width: 36, height: 36)
                                                    Image(systemName: category.iconName)
                                                        .font(.subheadline.weight(.bold))
                                                        .foregroundStyle(category.accentColor)
                                                }
                                                Spacer()
                                                Text(isLoading ? "..." : "\(matchedWords.count)")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(.secondary)
                                            }

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(category.title)
                                                    .font(.subheadline.weight(.bold))
                                                    .foregroundStyle(.primary)
                                                Text(category.subtitle)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                }
                                .buttonStyle(.nemoPressable)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color.nemoGroupedBackground.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task {
            let loaded = ((try? await DictionaryLocalStorage.shared.loadWords()) ?? [])
                .filter { !$0.isDelisted }
                .sorted { $0.id < $1.id }
            self.allWords = loaded
            self.isLoading = false
        }
    }

    private func wordsForCategory(_ category: WordCategoryKind) -> [Word] {
        allWords.filter { category.matches($0) }
    }
}

/// 分类专项 3D 翻转闪卡浏览视图
public struct CategoryCardBrowseView: View {
    public let title: String
    public let words: [Word]
    public let categoryId: String?

    @State private var loadedWords: [Word] = []
    @State private var currentIndex: Int = 0
    @State private var isFlipped: Bool = false
    @State private var showIndexGridSheet: Bool = false
    @State private var showTypingSheet: Bool = false
    @State private var playingAudioId: String? = nil

    public init(title: String, words: [Word], categoryId: String? = nil) {
        self.title = title
        self.words = words.filter { !$0.isDelisted }
        self.categoryId = categoryId
        let initialWords = self.words
        let restored = Self.loadSavedIndex(categoryId: categoryId, count: initialWords.count)
        self._loadedWords = State(initialValue: initialWords)
        self._currentIndex = State(initialValue: restored)
    }

    public init(category: WordCategoryKind) {
        self.title = category.title
        self.words = []
        self.categoryId = category.rawValue
    }

    private var activeWords: [Word] {
        words.isEmpty ? loadedWords : words
    }

    private var currentWord: Word? {
        let items = activeWords
        guard currentIndex >= 0 && currentIndex < items.count else { return nil }
        return items[currentIndex]
    }

    private static func lastIndexKey(for categoryId: String) -> String {
        "category_last_index_\(categoryId)"
    }

    private static func loadSavedIndex(categoryId: String?, count: Int) -> Int {
        guard let categoryId, count > 0 else { return 0 }
        let saved = UserDefaults.standard.integer(forKey: lastIndexKey(for: categoryId))
        return (saved >= 0 && saved < count) ? saved : 0
    }

    private func persistCurrentIndex() {
        guard let categoryId else { return }
        UserDefaults.standard.set(currentIndex, forKey: Self.lastIndexKey(for: categoryId))
    }

    public var body: some View {
        VStack(spacing: 16) {
            if let word = currentWord {
                LearningWordCardView(
                    word: word,
                    isFlipped: isFlipped,
                    onFlip: {
                        toggleFlipAndSpeakIfNeeded(word: word)
                    },
                    onSpeak: { text in
                        let id = "cat_\(word.id)_\(text)"
                        playingAudioId = id
                        TtsSpeechService.shared.speak(text: text, language: "ja-JP", id: id) {
                            if playingAudioId == id {
                                playingAudioId = nil
                            }
                        }
                    },
                    isPlaying: playingAudioId != nil,
                    playingText: playingAudioId?.components(separatedBy: "_").last
                )
                .frame(maxWidth: .infinity, maxHeight: 520)
                .padding(.horizontal, 16)
                .gesture(
                    DragGesture(minimumDistance: 36)
                        .onEnded { value in
                            if value.translation.width < -50 {
                                moveNext()
                            } else if value.translation.width > 50 {
                                movePrevious()
                            }
                        }
                )

                bottomControlsBar(word: word)
            } else {
                ContentUnavailableView(
                    "暂无可用单词",
                    systemImage: "tray",
                    description: Text("该分类下暂时没有收录词汇")
                )
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nemoGroupedBackground.ignoresSafeArea())
        .navigationTitle(activeWords.isEmpty ? title : "\(title) (\(currentIndex + 1)/\(activeWords.count))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showIndexGridSheet = true
                } label: {
                    Image(systemName: "list.bullet.rectangle")
                }
                .disabled(activeWords.isEmpty)
            }
        }
        .sheet(isPresented: $showIndexGridSheet) {
            indexGridSheet
        }
        .sheet(isPresented: $showTypingSheet) {
            if let word = currentWord {
                TypingPracticeSheet(word: word)
            }
        }
        .task {
            if words.isEmpty, let categoryId, let kind = WordCategoryKind(rawValue: categoryId) {
                let fetched = ((try? await DictionaryLocalStorage.shared.loadWords()) ?? [])
                    .filter { kind.matches($0) }
                    .sorted { $0.id < $1.id }
                self.loadedWords = fetched
                self.currentIndex = Self.loadSavedIndex(categoryId: categoryId, count: fetched.count)
            }
        }
        .onDisappear {
            persistCurrentIndex()
            TtsSpeechService.shared.stop()
        }
    }

    private func toggleFlipAndSpeakIfNeeded(word: Word) {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        isFlipped.toggle()
        if isFlipped {
            let id = "cat_auto_\(word.id)"
            playingAudioId = id
            TtsSpeechService.shared.speak(text: word.hiragana.isEmpty ? word.japanese : word.hiragana, language: "ja-JP", id: id) {
                if playingAudioId == id {
                    playingAudioId = nil
                }
            }
        }
    }

    private func bottomControlsBar(word: Word) -> some View {
        HStack(spacing: 12) {
            Button {
                movePrevious()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.weight(.bold))
                    .frame(width: 50, height: 50)
            }
            .buttonStyle(.bordered)
            .clipShape(Circle())
            .disabled(currentIndex <= 0)

            Button {
                showTypingSheet = true
            } label: {
                Label("跟打", systemImage: "character.textbox")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.bordered)
            .nemoCapsuleButtonBorderShape()

            Button {
                toggleFlipAndSpeakIfNeeded(word: word)
            } label: {
                Label("翻转", systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .nemoPrimaryActionButtonStyle()
            .nemoCapsuleButtonBorderShape()
            .tint(.blue)

            Button {
                moveNext()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline.weight(.bold))
                    .frame(width: 50, height: 50)
            }
            .buttonStyle(.bordered)
            .clipShape(Circle())
            .disabled(currentIndex >= activeWords.count - 1)
        }
        .padding(.horizontal, 16)
    }

    private var indexGridSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(activeWords.indices, id: \.self) { idx in
                        let selected = idx == currentIndex
                        Button {
                            currentIndex = idx
                            isFlipped = false
                            persistCurrentIndex()
                            showIndexGridSheet = false
                        } label: {
                            Text("\(idx + 1)")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(selected ? .white : .primary)
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(selected ? Color.blue : Color.nemoSecondaryGroupedBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Color.nemoGroupedBackground.ignoresSafeArea())
            .navigationTitle("词汇索引")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { showIndexGridSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func moveNext() {
        guard currentIndex < activeWords.count - 1 else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            currentIndex += 1
            isFlipped = false
        }
        persistCurrentIndex()
    }

    private func movePrevious() {
        guard currentIndex > 0 else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            currentIndex -= 1
            isFlipped = false
        }
        persistCurrentIndex()
    }
}
