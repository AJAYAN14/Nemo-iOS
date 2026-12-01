import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private struct KanaCell: Identifiable, Hashable {
    let id = UUID()
    let hiragana: String
    let katakana: String
    let romaji: String
    let isPlaceholder: Bool
    let isEmpty: Bool

    init(_ hiragana: String, _ katakana: String, _ romaji: String, isPlaceholder: Bool = false) {
        self.hiragana = hiragana
        self.katakana = katakana
        self.romaji = romaji
        self.isPlaceholder = isPlaceholder
        self.isEmpty = hiragana.isEmpty && katakana.isEmpty
    }

    static let empty = KanaCell("", "", "")
}

private enum KanaSection: String, CaseIterable, Identifiable {
    case seion = "清音"
    case dakuon = "浊音/半浊音"
    case yoon = "拗音"

    var id: String { rawValue }

    var subtitle: String? {
        switch self {
        case .seion: return nil
        case .dakuon: return "由清音加浊点（゛）或半浊点（゜）构成"
        case .yoon: return "由「い」段假名与小写的「ゃ/ゅ/ょ」拼合而成"
        }
    }

    var accentColor: Color {
        switch self {
        case .seion: return .indigo
        case .dakuon: return .green
        case .yoon: return .purple
        }
    }
}

/// 五十音图交互视图（支持平/片假名切换、清音/浊音/拗音及点击真人发音）
public struct KanaChartView: View {
    @State private var isKatakana: Bool = false
    @State private var currentSection: KanaSection = .seion
    @State private var playingKanaId: String? = nil

    public init() {}

    private let rowColors: [Color] = [
        .indigo, .green, .orange, .purple, .cyan, .pink, .blue, .yellow, .mint, .teal, .red
    ]

    private let seionData: [KanaCell] = [
        KanaCell("あ", "ア", "a"), KanaCell("い", "イ", "i"), KanaCell("う", "ウ", "u"), KanaCell("え", "エ", "e"), KanaCell("お", "オ", "o"),
        KanaCell("か", "カ", "ka"), KanaCell("き", "キ", "ki"), KanaCell("く", "ク", "ku"), KanaCell("け", "ケ", "ke"), KanaCell("こ", "コ", "ko"),
        KanaCell("さ", "サ", "sa"), KanaCell("し", "シ", "shi"), KanaCell("す", "ス", "su"), KanaCell("せ", "セ", "se"), KanaCell("そ", "ソ", "so"),
        KanaCell("た", "タ", "ta"), KanaCell("ち", "チ", "chi"), KanaCell("つ", "ツ", "tsu"), KanaCell("て", "テ", "te"), KanaCell("と", "ト", "to"),
        KanaCell("な", "ナ", "na"), KanaCell("に", "ニ", "ni"), KanaCell("ぬ", "ヌ", "nu"), KanaCell("ね", "ネ", "ne"), KanaCell("の", "ノ", "no"),
        KanaCell("は", "ハ", "ha"), KanaCell("ひ", "ヒ", "hi"), KanaCell("ふ", "フ", "fu"), KanaCell("へ", "ヘ", "he"), KanaCell("ほ", "ホ", "ho"),
        KanaCell("ま", "マ", "ma"), KanaCell("み", "ミ", "mi"), KanaCell("む", "ム", "mu"), KanaCell("め", "メ", "me"), KanaCell("も", "モ", "mo"),
        KanaCell("や", "ヤ", "ya"), KanaCell("い", "イ", "(i)", isPlaceholder: true), KanaCell("ゆ", "ユ", "yu"), KanaCell("え", "エ", "(e)", isPlaceholder: true), KanaCell("よ", "ヨ", "yo"),
        KanaCell("ら", "ラ", "ra"), KanaCell("り", "リ", "ri"), KanaCell("る", "ル", "ru"), KanaCell("れ", "レ", "re"), KanaCell("ろ", "ロ", "ro"),
        KanaCell("わ", "ワ", "wa"), KanaCell("い", "イ", "(i)", isPlaceholder: true), KanaCell("う", "ウ", "(u)", isPlaceholder: true), KanaCell("え", "エ", "(e)", isPlaceholder: true), KanaCell("を", "ヲ", "o/wo"),
        KanaCell("ん", "ン", "n"), .empty, .empty, .empty, .empty
    ]

    private let dakuonData: [KanaCell] = [
        KanaCell("が", "ガ", "ga"), KanaCell("ぎ", "ギ", "gi"), KanaCell("ぐ", "グ", "gu"), KanaCell("げ", "ゲ", "ge"), KanaCell("ご", "ゴ", "go"),
        KanaCell("ざ", "ザ", "za"), KanaCell("じ", "ジ", "ji"), KanaCell("ず", "ズ", "zu"), KanaCell("ぜ", "ゼ", "ze"), KanaCell("ぞ", "ゾ", "zo"),
        KanaCell("だ", "ダ", "da"), KanaCell("ぢ", "ヂ", "ji"), KanaCell("づ", "ヅ", "zu"), KanaCell("で", "デ", "de"), KanaCell("ど", "ド", "do"),
        KanaCell("ば", "バ", "ba"), KanaCell("び", "ビ", "bi"), KanaCell("ぶ", "ブ", "bu"), KanaCell("べ", "ベ", "be"), KanaCell("ぼ", "ボ", "bo"),
        KanaCell("ぱ", "パ", "pa"), KanaCell("ぴ", "ピ", "pi"), KanaCell("ぷ", "プ", "pu"), KanaCell("ぺ", "ペ", "pe"), KanaCell("ぽ", "ポ", "po")
    ]

    private let yoonData: [KanaCell] = [
        KanaCell("きゃ", "キャ", "kya"), KanaCell("きゅ", "キュ", "kyu"), KanaCell("きょ", "キョ", "kyo"),
        KanaCell("しゃ", "シャ", "sha"), KanaCell("しゅ", "シュ", "shu"), KanaCell("しょ", "ショ", "sho"),
        KanaCell("ちゃ", "チャ", "cha"), KanaCell("ちゅ", "チュ", "chu"), KanaCell("ちょ", "チョ", "cho"),
        KanaCell("にゃ", "ニャ", "nya"), KanaCell("にゅ", "ニュ", "nyu"), KanaCell("にょ", "ニョ", "nyo"),
        KanaCell("ひゃ", "ヒャ", "hya"), KanaCell("ひゅ", "ヒュ", "hyu"), KanaCell("ひょ", "ヒョ", "hyo"),
        KanaCell("みゃ", "ミャ", "mya"), KanaCell("みゅ", "ミュ", "myu"), KanaCell("みょ", "ミョ", "myo"),
        KanaCell("りゃ", "リャ", "rya"), KanaCell("りゅ", "リュ", "ryu"), KanaCell("りょ", "リョ", "ryo"),
        KanaCell("ぎゃ", "ギャ", "gya"), KanaCell("ぎゅ", "ギュ", "gyu"), KanaCell("ぎょ", "ギョ", "gyo"),
        KanaCell("じゃ", "ジャ", "ja"), KanaCell("じゅ", "ジュ", "ju"), KanaCell("じょ", "ジョ", "jo"),
        KanaCell("びゃ", "ビャ", "bya"), KanaCell("びゅ", "ビュ", "byu"), KanaCell("びょ", "ビョ", "byo"),
        KanaCell("ぴゃ", "ピャ", "pya"), KanaCell("ぴゅ", "ピュ", "pyu"), KanaCell("ぴょ", "ピョ", "pyo")
    ]

    private var activeData: [KanaCell] {
        switch currentSection {
        case .seion: return seionData
        case .dakuon: return dakuonData
        case .yoon: return yoonData
        }
    }

    private var columnsCount: Int {
        currentSection == .yoon ? 3 : 5
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(currentSection.accentColor)
                            .frame(width: 4, height: 18)
                        Text(currentSection.rawValue)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 4)

                    if let subtitle = currentSection.subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }

                    NemoCard(cornerRadius: 24, padding: 14) {
                        let rows = chunkedRows(activeData, size: columnsCount)
                        VStack(spacing: 8) {
                            ForEach(Array(rows.enumerated()), id: \.offset) { rowIdx, row in
                                let rowColor = rowColors[rowIdx % rowColors.count]
                                HStack(spacing: 8) {
                                    ForEach(row) { cell in
                                        kanaCellView(cell: cell, rowColor: rowColor)
                                    }
                                    if row.count < columnsCount {
                                        ForEach(0..<(columnsCount - row.count), id: \.self) { _ in
                                            Color.clear.frame(maxWidth: .infinity)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Spacer()
                        .frame(height: 84)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .background(Color.nemoGroupedBackground.ignoresSafeArea())

            floatingSectionBar
                .padding(.bottom, 16)
        }
        .navigationTitle("五十音图")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        isKatakana.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.caption.weight(.bold))
                        Text(isKatakana ? "片假名" : "平假名")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(isKatakana ? .pink : .indigo)
                }
            }
        }
        .onDisappear {
            TtsSpeechService.shared.stop()
        }
    }

    @ViewBuilder
    private func kanaCellView(cell: KanaCell, rowColor: Color) -> some View {
        if cell.isEmpty {
            Color.clear
                .frame(maxWidth: .infinity)
                .aspectRatio(currentSection == .yoon ? 1.45 : 0.92, contentMode: .fit)
        } else {
            let displayKana = isKatakana ? cell.katakana : cell.hiragana
            let cellId = "kana_\(displayKana)"
            let isPlaying = playingKanaId == cellId

            Button {
                guard !cell.isPlaceholder else { return }
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                #endif
                playingKanaId = cellId
                TtsSpeechService.shared.speak(text: cell.hiragana, language: "ja-JP", id: cellId) {
                    if playingKanaId == cellId {
                        playingKanaId = nil
                    }
                }
            } label: {
                VStack(spacing: 3) {
                    Text(displayKana)
                        .font(.system(size: currentSection == .yoon ? 19 : 22, weight: .black, design: .serif))
                        .foregroundStyle(isPlaying ? Color.white : (cell.isPlaceholder ? Color.secondary.opacity(0.45) : .primary))
                    Text(cell.romaji)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(isPlaying ? Color.white.opacity(0.9) : (cell.isPlaceholder ? Color.secondary.opacity(0.4) : .secondary))
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(currentSection == .yoon ? 1.45 : 0.92, contentMode: .fit)
                .background(
                    isPlaying
                        ? rowColor
                        : (cell.isPlaceholder ? Color.primary.opacity(0.02) : rowColor.opacity(0.10))
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isPlaying ? rowColor : rowColor.opacity(cell.isPlaceholder ? 0.14 : 0.24),
                            lineWidth: isPlaying ? 2 : 1
                        )
                )
            }
            .buttonStyle(.nemoPressable)
            .disabled(cell.isPlaceholder)
        }
    }

    private var floatingSectionBar: some View {
        HStack(spacing: 8) {
            ForEach(KanaSection.allCases) { section in
                let isSelected = currentSection == section
                Button {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        currentSection = section
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isSelected {
                            Circle()
                                .fill(section.accentColor)
                                .frame(width: 6, height: 6)
                        }
                        Text(section.rawValue)
                            .font(.subheadline.weight(isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? section.accentColor : .secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(isSelected ? section.accentColor.opacity(0.14) : Color.clear)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background {
            if #available(iOS 26.0, *) {
                Capsule().fill(.clear).glassEffect(.regular, in: Capsule())
            } else {
                Capsule().fill(.ultraThinMaterial)
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
            }
        }
        .shadow(color: Color.black.opacity(0.12), radius: 14, y: 6)
    }

    private func chunkedRows(_ items: [KanaCell], size: Int) -> [[KanaCell]] {
        stride(from: 0, to: items.count, by: size).map {
            Array(items[$0..<min($0 + size, items.count)])
        }
    }
}
