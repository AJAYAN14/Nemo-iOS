//
//  SRSGrammarCardView.swift
//  Nemo
//

import SwiftUI

/// SRS 语法核心学习卡片视图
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

    @State private var showInCardWhiteboard: Bool = false
    @State private var expandedUsageIndices: Set<Int> = [0]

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

    private var usages: [GrammarUsage] {
        grammar.content?.usages ?? []
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 16) {
                questionCardSection

                if !isAnswerShown {
                    if isWhiteboardEnabled {
                        NemoCardWhiteboardView(wordId: grammar.id, height: 380)
                            .id(grammar.id)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        thinkPlaceholderSection
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }
                } else {
                    if showInCardWhiteboard {
                        NemoCardWhiteboardView(
                            wordId: grammar.id,
                            height: 360,
                            onClose: {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    showInCardWhiteboard = false
                                }
                            }
                        )
                        .id(grammar.id)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 16)),
                            removal: .opacity
                        ))
                    }

                    answerUsagesSection
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 20)),
                            removal: .opacity
                        ))
                }

                Spacer()
                    .frame(height: 100)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isAnswerShown)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: showInCardWhiteboard)
        .onChange(of: grammar.id) { _, _ in
            showInCardWhiteboard = false
            expandedUsageIndices = [0]
        }
    }

    // MARK: - 1. 顶部问题卡片

    private var questionCardSection: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 18) {
                HStack(alignment: .center) {
                    HStack(spacing: 8) {
                        Text(grammar.level.uppercased())
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(grammar.jlptLevel.accentColor)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(grammar.jlptLevel.accentColor.opacity(0.12))
                            .clipShape(Capsule())

                        if isAnswerShown {
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    showInCardWhiteboard.toggle()
                                }
                            } label: {
                                Image(systemName: "pencil.and.scribble")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(showInCardWhiteboard ? Color.white : Color.orange)
                                    .frame(width: 34, height: 34)
                                    .background(showInCardWhiteboard ? Color.orange : Color.orange.opacity(0.14))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer()

                    LearningTrackProgressIndicator(
                        progress: progress,
                        queueCounts: queueCounts,
                        onTrackClick: onTrackClick
                    )

                    Spacer()

                    Text(badgeType.rawValue)
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(badgeType.tintColor)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(badgeType.tintColor.opacity(0.12))
                        .clipShape(Capsule())
                }

                VStack(spacing: 8) {
                    Text(grammar.title)
                        .font(.system(size: 32, weight: .heavy, design: .serif))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 8)

                    if !isAnswerShown {
                        Text("仔细思考句型的接续形式与表达含义")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.75))
                            .padding(.top, 2)
                    }
                }
                .padding(.vertical, 14)
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .background(Color.nemoSecondaryGroupedBackground)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 12, x: 0, y: 4)

            if let autoProgress = autoRevealProgress, autoProgress > 0 {
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.blue.opacity(0.7))
                        .frame(width: geo.size.width * min(max(autoProgress, 0), 1), height: 3.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 3.5)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 24))
            }
        }
    }

    // MARK: - 2. 思考占位卡片

    private var thinkPlaceholderSection: some View {
        Button {
            onRevealAnswer()
        } label: {
            ZStack {
                DotMatrixBackgroundView(dotSpacing: 18, dotRadius: 1.3, clearRadius: 80)

                VStack(spacing: 16) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 78))
                        .foregroundStyle(Color.orange.opacity(0.85))
                        .shadow(color: Color.orange.opacity(0.2), radius: 16, x: 0, y: 6)

                    Text("轻触查看语法解析")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 380)
            .background(Color.nemoSecondaryGroupedBackground)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 12, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. 多用法答案展开区

    private var answerUsagesSection: some View {
        VStack(spacing: 14) {
            if usages.isEmpty {
                NemoCard(cornerRadius: 20, padding: 16) {
                    Text("暂无详细语法解析")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ForEach(Array(usages.enumerated()), id: \.offset) { usageIndex, usage in
                    let isMultiUsage = usages.count > 1
                    let isExpanded = !isMultiUsage || expandedUsageIndices.contains(usageIndex)

                    VStack(spacing: 8) {
                        if isMultiUsage {
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                                    if expandedUsageIndices.contains(usageIndex) {
                                        expandedUsageIndices.remove(usageIndex)
                                    } else {
                                        expandedUsageIndices.insert(usageIndex)
                                    }
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    let indexLabel = usageIndex < chineseNumbers.count ? chineseNumbers[usageIndex] : "\(usageIndex + 1)"
                                    Text("用法\(indexLabel)")
                                        .font(.system(size: 13, weight: .black))
                                        .foregroundStyle(isExpanded ? Color.indigo : Color.indigo.opacity(0.7))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5)
                                        .background(Color.indigo.opacity(isExpanded ? 0.14 : 0.06))
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                    if let subtype = usage.subtype, !subtype.isEmpty {
                                        Text(subtype)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(isExpanded ? .primary : .secondary)
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.down")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(isExpanded ? Color.clear : Color.nemoSecondaryGroupedBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }

                        if isExpanded {
                            usageDetailsContent(usage: usage, usageIndex: usageIndex)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func usageDetailsContent(usage: GrammarUsage, usageIndex: Int) -> some View {
        VStack(spacing: 12) {
            if let connection = usage.connection, !connection.isEmpty {
                NemoCard(cornerRadius: 22, padding: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "link")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Text("接续")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.secondary)
                        }

                        Text(connection)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineSpacing(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            NemoCard(cornerRadius: 22, padding: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.indigo)
                        Text("说明")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.indigo)
                    }

                    let explanation = (usage.explanation?.isEmpty == false) ? usage.explanation! : "暂无详细释义"
                    Text(explanation)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineSpacing(5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !usage.examples.isEmpty {
                NemoCard(cornerRadius: 22, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "book.pages.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Text("例句")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.secondary)
                        }

                        VStack(spacing: 0) {
                            ForEach(Array(usage.examples.enumerated()), id: \.offset) { idx, example in
                                let audioId = "grammar_\(grammar.id)_u\(usageIndex)_e\(idx)"
                                let isRowPlaying = isPlayingAudio && playingAudioId == audioId

                                HStack(alignment: .top, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        NemoFuriganaText(
                                            example.sentence,
                                            baseFont: .system(size: 16, weight: .medium, design: .serif),
                                            baseColor: .primary,
                                            furiganaFontSize: 10,
                                            furiganaColor: .secondary
                                        )

                                        if !example.translation.isEmpty {
                                            Text(example.translation)
                                                .font(.system(size: 14))
                                                .foregroundStyle(.secondary)
                                                .lineSpacing(3)
                                        }

                                        if let source = example.source, !source.isEmpty {
                                            Text(source)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.tertiary)
                                        }
                                    }

                                    Spacer()

                                    if !example.sentence.isEmpty {
                                        Button {
                                            onSpeakExample(example.sentence, example.translation, audioId)
                                        } label: {
                                            Image(systemName: isRowPlaying ? "waveform" : "speaker.wave.1.fill")
                                                .font(.system(size: 14))
                                                .foregroundStyle(.blue)
                                                .symbolEffect(.pulse, isActive: isRowPlaying)
                                                .frame(width: 36, height: 36)
                                                .background(Color.blue.opacity(0.08))
                                                .clipShape(Circle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 12)

                                if idx < usage.examples.count - 1 {
                                    Divider()
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .background(Color.nemoTertiaryGroupedBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if let note = usage.notes, !note.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.top, 2)

                    Text("TIPS：\(note)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.orange)
                        .lineSpacing(4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}
