//
//  SRSWordCardView.swift
//  Nemo
//
//  SRS 单词学习平面内容视图（对齐 Android WordLearningView）
//

import SwiftUI

/// 学习状态卡片徽章类型枚举
public enum CardBadgeType: String, Sendable {
    case new = "新学"
    case learning = "在学"
    case review = "复习"
    case relearn = "重学"

    public var tintColor: Color {
        switch self {
        case .new:
            return Color.blue
        case .learning:
            return Color.cyan
        case .review:
            return Color.green
        case .relearn:
            return Color.orange
        }
    }
}

/// SRS 单词学习平面内容视图
public struct SRSWordCardView: View {
    public let word: Word
    public let isAnswerShown: Bool
    public let badgeType: CardBadgeType
    public let progress: Double
    public let queueCounts: QueueCountState
    public let onRevealAnswer: () -> Void
    public let onSpeakWord: () -> Void
    public let onSpeakExample: (String, String?, String) -> Void
    public let isPlayingAudio: Bool
    public let playingAudioId: String?
    public var onTrackClick: (() -> Void)?
    public var onPracticeClick: (() -> Void)?
    public var isWhiteboardEnabled: Bool
    public var autoRevealProgress: Double?

    @Namespace private var cardNamespace
    @State private var displayStore = LearningDisplaySettingsStore.shared
    @State private var showInCardWhiteboard: Bool = false

    public init(
        word: Word,
        isAnswerShown: Bool,
        badgeType: CardBadgeType = .new,
        progress: Double = 0.0,
        queueCounts: QueueCountState = QueueCountState(),
        onRevealAnswer: @escaping () -> Void,
        onSpeakWord: @escaping () -> Void,
        onSpeakExample: @escaping (String, String?, String) -> Void = { _, _, _ in },
        isPlayingAudio: Bool = false,
        playingAudioId: String? = nil,
        onTrackClick: (() -> Void)? = nil,
        onPracticeClick: (() -> Void)? = nil,
        isWhiteboardEnabled: Bool = false,
        autoRevealProgress: Double? = nil
    ) {
        self.word = word
        self.isAnswerShown = isAnswerShown
        self.badgeType = badgeType
        self.progress = progress
        self.queueCounts = queueCounts
        self.onRevealAnswer = onRevealAnswer
        self.onSpeakWord = onSpeakWord
        self.onSpeakExample = onSpeakExample
        self.isPlayingAudio = isPlayingAudio
        self.playingAudioId = playingAudioId
        self.onTrackClick = onTrackClick
        self.onPracticeClick = onPracticeClick
        self.isWhiteboardEnabled = isWhiteboardEnabled
        self.autoRevealProgress = autoRevealProgress
    }

    private var displaySettings: LearningDisplaySettings {
        displayStore.settings
    }

    private var examples: [(String, String?, String)] {
        [
            (word.example1, word.gloss1, "example_\(word.id)_1"),
            (word.example2, word.gloss2, "example_\(word.id)_2"),
            (word.example3, word.gloss3, "example_\(word.id)_3")
        ].compactMap { ex, gloss, id in
            guard let ex, !ex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return (ex, gloss, id)
        }
    }

    public var body: some View {
        ZStack(alignment: .top) {
            if !isAnswerShown {
                recallContentView
                    .transition(.opacity)
            } else {
                answerContentView
                    .transition(.opacity)
            }

            if let autoProgress = autoRevealProgress, autoProgress > 0 {
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.blue.opacity(0.75))
                        .frame(width: geo.size.width * min(max(autoProgress, 0), 1), height: 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 3)
            }
        }
        .animation(.easeInOut(duration: 0.24), value: isAnswerShown)
        .onChange(of: word.id) { _, _ in
            showInCardWhiteboard = false
        }
    }

    // MARK: - Recall 态（全屏居中极简平面布局）

    private var recallContentView: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)

            VStack(spacing: 14) {
                badgeRow(includePos: false)

                Text(word.japanese)
                    .font(displaySettings.japaneseFont(
                        size: recallWordBaseSize * displaySettings.effectiveTitleScale,
                        weight: displaySettings.titleWeight.weight
                    ))
                    .tracking(displaySettings.resolvedTracking(-1.0))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.75)
                    .lineLimit(3)
                    .padding(.horizontal, 20)
                    .matchedGeometryEffect(id: "word_japanese_\(word.id)", in: cardNamespace)

                Text("回想单词发音")
                    .font(.system(size: 13 * displaySettings.effectiveLabelScale))
                    .foregroundStyle(.secondary.opacity(0.72))
                    .padding(.top, 2)
            }

            if isWhiteboardEnabled {
                NemoCardWhiteboardView(wordId: word.id, height: 260)
                    .id(word.id)
                    .padding(.horizontal, 16)
                    .padding(.top, 24)
            }

            Spacer(minLength: 100)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            if !isWhiteboardEnabled {
                onRevealAnswer()
            }
        }
    }

    // MARK: - Answer 态（顶部左对齐流式布局）

    private var answerContentView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // 单词标题 + 发音按钮
                HStack(alignment: .center, spacing: 12) {
                    Text(word.japanese)
                        .font(displaySettings.japaneseFont(
                            size: answerWordBaseSize * displaySettings.effectiveTitleScale,
                            weight: displaySettings.titleWeight.weight
                        ))
                        .tracking(displaySettings.resolvedTracking(-0.8))
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .minimumScaleFactor(0.75)
                        .matchedGeometryEffect(id: "word_japanese_\(word.id)", in: cardNamespace)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button(action: onSpeakWord) {
                        let isWordPlaying = playingAudioId == "word_\(word.id)" || (word.id == 0 && playingAudioId == "word")
                        Image(systemName: isWordPlaying ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.blue)
                            .frame(width: 38, height: 38)
                            .background(Color.blue.opacity(0.12))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                // 假名读音
                Text(word.hiragana)
                    .font(displaySettings.japaneseFont(
                        size: 22 * displaySettings.effectiveReadingScale,
                        weight: displaySettings.readingWeight.weight
                    ))
                    .tracking(displaySettings.resolvedTracking())
                    .foregroundStyle(Color.blue)
                    .padding(.top, 6)

                // 等级、状态与词性标签
                badgeRow(includePos: true)
                    .padding(.top, 10)

                Divider()
                    .padding(.vertical, 22)

                // 中文释义 + 跟打练习按钮
                HStack(alignment: .center) {
                    Text("中文释义")
                        .font(.system(size: 13 * displaySettings.effectiveLabelScale, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if let onPracticeClick {
                        Button(action: onPracticeClick) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.cyan)
                                .frame(width: 38, height: 38)
                                .background(Color.cyan.opacity(0.12))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(word.chinese)
                    .font(.system(
                        size: 24 * displaySettings.effectiveMeaningScale,
                        weight: displaySettings.meaningWeight.weight
                    ))
                    .tracking(displaySettings.resolvedTracking())
                    .foregroundStyle(.primary)
                    .lineSpacing(6 * displaySettings.effectiveLineSpacingScale)
                    .padding(.top, 10)

                // 例句区
                Text(examples.isEmpty ? "例句" : "例句 (\(examples.count))")
                    .font(.system(size: 13 * displaySettings.effectiveLabelScale, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 24)

                if examples.isEmpty {
                    Text("暂无例句")
                        .font(.system(size: 14 * displaySettings.effectiveExampleScale))
                        .foregroundStyle(.secondary)
                        .padding(.top, 12)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(examples.enumerated()), id: \.offset) { index, item in
                            let (example, gloss, audioId) = item
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    NemoFuriganaText(
                                        example,
                                        baseFont: displaySettings.japaneseFont(
                                            size: 18 * displaySettings.effectiveExampleScale,
                                            weight: displaySettings.exampleWeight.weight
                                        ),
                                        baseColor: .primary,
                                        furiganaFontSize: 10 * displaySettings.effectiveFuriganaScale,
                                        furiganaColor: .secondary
                                    )

                                    if let gloss, !gloss.isEmpty {
                                        Text(gloss)
                                            .font(.system(size: 15 * displaySettings.effectiveExampleScale))
                                            .tracking(displaySettings.resolvedTracking())
                                            .foregroundStyle(.secondary)
                                            .lineSpacing(4 * displaySettings.effectiveLineSpacingScale)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Button {
                                    onSpeakExample(example, gloss, audioId)
                                } label: {
                                    Image(systemName: playingAudioId == audioId ? "speaker.wave.3.fill" : "speaker.wave.2")
                                        .font(.system(size: 16))
                                        .foregroundStyle(playingAudioId == audioId ? Color.blue : Color.secondary)
                                        .frame(width: 36, height: 36)
                                }
                                .buttonStyle(.plain)
                            }

                            if index < examples.count - 1 {
                                Divider()
                                    .padding(.vertical, 14)
                            }
                        }
                    }
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 110)
        }
    }

    // MARK: - 辅助标签行与字号计算

    private func badgeRow(includePos: Bool) -> some View {
        HStack(spacing: 8) {
            tagChip(text: word.level.uppercased(), color: .indigo)
            tagChip(text: badgeType.rawValue, color: badgeType.tintColor)
            if includePos {
                tagChip(text: word.pos ?? "未知", color: .secondary)
            }
        }
    }

    private func tagChip(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 12 * displaySettings.effectiveLabelScale, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var recallWordBaseSize: CGFloat {
        if word.japanese.count > 9 { return 44 }
        if word.japanese.count > 6 { return 52 }
        return 60
    }

    private var answerWordBaseSize: CGFloat {
        if word.japanese.count > 9 { return 36 }
        if word.japanese.count > 6 { return 40 }
        return 46
    }
}
