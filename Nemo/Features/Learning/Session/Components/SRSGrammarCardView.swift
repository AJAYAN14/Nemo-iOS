//
//  SRSGrammarCardView.swift
//  Nemo
//
//  SRS 语法学习平面内容视图（对齐 Android GrammarLearningView，支持多用法横向分段切换）
//

import SwiftUI

/// SRS 语法学习平面内容视图
public struct SRSGrammarCardView: View {
    public let grammar: Grammar
    public let isAnswerShown: Bool
    public let badgeType: CardBadgeType
    public let progress: Double
    public let queueCounts: QueueCountState
    public let onRevealAnswer: () -> Void
    public let onSpeakExample: (String, String?, String) -> Void
    public let isPlayingAudio: Bool
    public let playingAudioId: String?
    public var onTrackClick: (() -> Void)?
    public var isWhiteboardEnabled: Bool
    public var autoRevealProgress: Double?

    @Namespace private var cardNamespace
    @State private var displayStore = LearningDisplaySettingsStore.shared
    @State private var selectedUsageIndex: Int = 0

    private let chineseNumbers = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

    public init(
        grammar: Grammar,
        isAnswerShown: Bool,
        badgeType: CardBadgeType = .new,
        progress: Double = 0.0,
        queueCounts: QueueCountState = QueueCountState(),
        onRevealAnswer: @escaping () -> Void,
        onSpeakExample: @escaping (String, String?, String) -> Void = { _, _, _ in },
        isPlayingAudio: Bool = false,
        playingAudioId: String? = nil,
        onTrackClick: (() -> Void)? = nil,
        isWhiteboardEnabled: Bool = false,
        autoRevealProgress: Double? = nil
    ) {
        self.grammar = grammar
        self.isAnswerShown = isAnswerShown
        self.badgeType = badgeType
        self.progress = progress
        self.queueCounts = queueCounts
        self.onRevealAnswer = onRevealAnswer
        self.onSpeakExample = onSpeakExample
        self.isPlayingAudio = isPlayingAudio
        self.playingAudioId = playingAudioId
        self.onTrackClick = onTrackClick
        self.isWhiteboardEnabled = isWhiteboardEnabled
        self.autoRevealProgress = autoRevealProgress
    }

    private var displaySettings: LearningDisplaySettings {
        displayStore.settings
    }

    private var usages: [GrammarUsage] {
        grammar.content?.usages ?? []
    }

    private var safeUsageIndex: Int {
        guard !usages.isEmpty else { return 0 }
        return min(max(selectedUsageIndex, 0), usages.count - 1)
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
        .onChange(of: grammar.id) { _, _ in
            selectedUsageIndex = 0
        }
    }

    // MARK: - Recall 态（全屏居中极简平面布局）

    private var recallContentView: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)

            VStack(spacing: 14) {
                badgeRow(includeUsageCount: false)

                Text(grammar.title)
                    .font(displaySettings.japaneseFont(
                        size: recallGrammarBaseSize * displaySettings.effectiveTitleScale,
                        weight: displaySettings.titleWeight.weight
                    ))
                    .tracking(displaySettings.resolvedTracking(-0.8))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.75)
                    .lineLimit(3)
                    .padding(.horizontal, 20)
                    .matchedGeometryEffect(id: "grammar_title_\(grammar.id)", in: cardNamespace)

                Text("回想语法接续与含义")
                    .font(.system(size: 13 * displaySettings.effectiveLabelScale))
                    .foregroundStyle(.secondary.opacity(0.72))
                    .padding(.top, 2)
            }

            if isWhiteboardEnabled {
                NemoCardWhiteboardView(wordId: grammar.id, height: 260)
                    .id(grammar.id)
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

    // MARK: - Answer 态（顶部左对齐流式布局 + 多用法横向分段切换）

    private var answerContentView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(grammar.title)
                    .font(displaySettings.japaneseFont(
                        size: answerGrammarBaseSize * displaySettings.effectiveTitleScale,
                        weight: displaySettings.titleWeight.weight
                    ))
                    .tracking(displaySettings.resolvedTracking(-0.6))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .matchedGeometryEffect(id: "grammar_title_\(grammar.id)", in: cardNamespace)
                    .frame(maxWidth: .infinity, alignment: .leading)

                badgeRow(includeUsageCount: usages.count > 1)
                    .padding(.top, 10)

                Divider()
                    .padding(.vertical, 18)

                if usages.count > 1 {
                    usageSegmentControl
                        .padding(.bottom, 18)
                }

                if !usages.isEmpty {
                    usageDetailSection(usage: usages[safeUsageIndex])
                } else {
                    Text("暂无语法解析")
                        .font(.system(size: 15 * displaySettings.effectiveMeaningScale))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 110)
        }
    }

    // MARK: - 多用法横向分段切换器

    private var usageSegmentControl: some View {
        Group {
            if usages.count > 3 {
                ScrollView(.horizontal, showsIndicators: false) {
                    segmentRow(expandWidth: false)
                }
            } else {
                segmentRow(expandWidth: true)
            }
        }
        .padding(4)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func segmentRow(expandWidth: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(usages.enumerated()), id: \.offset) { index, _ in
                let isSelected = safeUsageIndex == index
                let label = index < chineseNumbers.count ? "用法\(chineseNumbers[index])" : "用法\(index + 1)"

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedUsageIndex = index
                    }
                } label: {
                    Text(label)
                        .font(.system(size: 13 * displaySettings.effectiveLabelScale, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: expandWidth ? .infinity : nil)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isSelected ? Color(uiColor: .systemBackground) : Color.clear)
                                .shadow(color: isSelected ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 用法详情区

    private func usageDetailSection(usage: GrammarUsage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if usages.count > 1, let subtype = usage.subtype, !subtype.isEmpty {
                Text(subtype)
                    .font(.system(size: 15 * displaySettings.effectiveMeaningScale, weight: .semibold))
                    .tracking(displaySettings.resolvedTracking())
                    .foregroundStyle(Color.blue)
                    .padding(.bottom, 14)
            }

            if let connection = usage.connection, !connection.isEmpty {
                Text("接续")
                    .font(.system(size: 13 * displaySettings.effectiveLabelScale, weight: .medium))
                    .foregroundStyle(.secondary)

                Text(connection)
                    .font(.system(size: 16 * displaySettings.effectiveMeaningScale, weight: .medium))
                    .tracking(displaySettings.resolvedTracking())
                    .foregroundStyle(.primary)
                    .lineSpacing(5 * displaySettings.effectiveLineSpacingScale)
                    .padding(.top, 6)
                    .padding(.bottom, 18)
            }

            if let explanation = usage.explanation, !explanation.isEmpty {
                Text("说明")
                    .font(.system(size: 13 * displaySettings.effectiveLabelScale, weight: .medium))
                    .foregroundStyle(Color.blue)

                Text(explanation)
                    .font(.system(
                        size: 17 * displaySettings.effectiveMeaningScale,
                        weight: displaySettings.meaningWeight.weight
                    ))
                    .tracking(displaySettings.resolvedTracking())
                    .foregroundStyle(.primary)
                    .lineSpacing(6 * displaySettings.effectiveLineSpacingScale)
                    .padding(.top, 6)
            }

            if let notes = usage.notes, !notes.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.orange)
                        .padding(.top, 2)

                    Text("注意：\(notes)")
                        .font(.system(size: 14 * displaySettings.effectiveMeaningScale))
                        .tracking(displaySettings.resolvedTracking())
                        .foregroundStyle(Color.orange)
                        .lineSpacing(4 * displaySettings.effectiveLineSpacingScale)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 22)
            }

            if !usage.examples.isEmpty {
                Text("例句 (\(usage.examples.count))")
                    .font(.system(size: 13 * displaySettings.effectiveLabelScale, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 22)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(usage.examples.enumerated()), id: \.offset) { index, example in
                        let audioId = "grammar_\(grammar.id)_u\(safeUsageIndex)_e\(index)"
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                NemoFuriganaText(
                                    example.sentence,
                                    baseFont: displaySettings.japaneseFont(
                                        size: 18 * displaySettings.effectiveExampleScale,
                                        weight: displaySettings.exampleWeight.weight
                                    ),
                                    baseColor: .primary,
                                    furiganaFontSize: 10 * displaySettings.effectiveFuriganaScale,
                                    furiganaColor: .secondary
                                )

                                if !example.translation.isEmpty {
                                    Text(example.translation)
                                        .font(.system(size: 15 * displaySettings.effectiveExampleScale))
                                        .tracking(displaySettings.resolvedTracking())
                                        .foregroundStyle(.secondary)
                                        .lineSpacing(4 * displaySettings.effectiveLineSpacingScale)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button {
                                onSpeakExample(example.sentence, example.translation, audioId)
                            } label: {
                                Image(systemName: playingAudioId == audioId ? "speaker.wave.3.fill" : "speaker.wave.2")
                                    .font(.system(size: 16))
                                    .foregroundStyle(playingAudioId == audioId ? Color.blue : Color.secondary)
                                    .frame(width: 36, height: 36)
                            }
                            .buttonStyle(.plain)
                        }

                        if index < usage.examples.count - 1 {
                            Divider()
                                .padding(.vertical, 14)
                        }
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    // MARK: - 辅助标签行与字号计算

    private func badgeRow(includeUsageCount: Bool) -> some View {
        HStack(spacing: 8) {
            tagChip(text: grammar.level.uppercased(), color: .indigo)
            tagChip(text: badgeType.rawValue, color: badgeType.tintColor)
            if includeUsageCount {
                tagChip(text: "\(usages.count) 种用法", color: .secondary)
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

    private var recallGrammarBaseSize: CGFloat {
        if grammar.title.count > 12 { return 32 }
        if grammar.title.count > 8 { return 38 }
        return 44
    }

    private var answerGrammarBaseSize: CGFloat {
        if grammar.title.count > 12 { return 28 }
        if grammar.title.count > 8 { return 32 }
        return 36
    }
}
