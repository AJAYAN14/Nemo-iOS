import SwiftUI

/// 振假名文本片段枚举
public enum FuriganaSegment: Equatable, Sendable {
    case plain(String)
    case annotated(kanji: String, furigana: String)
}

/// 振假名文本解析与清洗工具
public enum FuriganaParser {
    private static let pattern = try? NSRegularExpression(
        pattern: "([0-9\\u4E00-\\u9FFF\\u3400-\\u4DBF\\u3005\\u3007\\u303B\\u30F6ヶつ]+)\\[([^\\]]+)\\]",
        options: []
    )

    private static let stripPattern = try? NSRegularExpression(
        pattern: "\\[[^\\]]*\\]",
        options: []
    )

    private static let kinsokuChars: Set<Character> = Set(
        "、。，．：；？！゛゜ー—‐／＼～｜…‥（）〔〕［］｛｝〈〉《》「」『』【】＋－±×÷＝＜＞∞°′″℃￥＄％＃＆＊＠§☆★○●◎◇"
    )

    /// 将形如 `漢字[かんじ]` 的文本解析为振假名片段序列
    public static func parse(_ text: String) -> [FuriganaSegment] {
        guard !text.isEmpty else { return [] }
        guard let regex = pattern else { return [.plain(text)] }

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, options: [], range: fullRange)

        var segments: [FuriganaSegment] = []
        var lastLocation = 0

        for match in matches {
            let matchRange = match.range
            if matchRange.location > lastLocation {
                let plainRange = NSRange(location: lastLocation, length: matchRange.location - lastLocation)
                segments.append(.plain(nsText.substring(with: plainRange)))
            }
            let kanji = nsText.substring(with: match.range(at: 1))
            let furigana = nsText.substring(with: match.range(at: 2))
            segments.append(.annotated(kanji: kanji, furigana: furigana))
            lastLocation = matchRange.location + matchRange.length
        }

        if lastLocation < nsText.length {
            let tailRange = NSRange(location: lastLocation, length: nsText.length - lastLocation)
            segments.append(.plain(nsText.substring(with: tailRange)))
        }

        return segments.isEmpty ? [.plain(text)] : segments
    }

    /// 剥离 `[假名]` 注音标记，返回适合 TTS 朗读或纯文本检索的内容
    public static func stripAnnotations(_ text: String) -> String {
        guard let regex = stripPattern else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
    }

    /// 判断字符是否禁止单独出现于行首
    public static func isKinsokuCharacter(_ char: Character) -> Bool {
        kinsokuChars.contains(char)
    }

    /// 将半角阿拉伯数字转换为全角字符以保持日文基线一致
    public static func toFullWidthDigits(_ text: String) -> String {
        var result = String()
        result.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            if scalar.value >= 0x30 && scalar.value <= 0x39,
               let fullWidth = UnicodeScalar(scalar.value + 0xFEE0) {
                result.unicodeScalars.append(fullWidth)
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}

/// 支持底部基线对齐与自动换行的流式布局
private struct FuriganaFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 0
    var verticalSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                maxRowWidth = max(maxRowWidth, currentX)
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        maxRowWidth = max(maxRowWidth, currentX)
        let totalHeight = subviews.isEmpty ? 0 : currentY + rowHeight
        return CGSize(width: proposal.width ?? maxRowWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var rows: [[(subview: LayoutSubview, size: CGSize)]] = []
        var currentRow: [(subview: LayoutSubview, size: CGSize)] = []
        var currentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if !currentRow.isEmpty && currentWidth + size.width > bounds.width {
                rows.append(currentRow)
                currentRow = []
                currentWidth = 0
            }
            currentRow.append((subview, size))
            currentWidth += size.width + horizontalSpacing
        }
        if !currentRow.isEmpty {
            rows.append(currentRow)
        }

        var y = bounds.minY
        for row in rows {
            let rowHeight = row.map(\.size.height).max() ?? 0
            var x = bounds.minX
            for item in row {
                let itemY = y + (rowHeight - item.size.height)
                item.subview.place(
                    at: CGPoint(x: x, y: itemY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + horizontalSpacing
            }
            y += rowHeight + verticalSpacing
        }
    }
}

/// 日语振假名文本视图
///
/// 支持 `漢字[かんじ]` 整体注音、标点避头禁则与多行底部基线对齐。
public struct NemoFuriganaText: View {
    public let text: String
    public let baseFont: Font
    public let baseColor: Color
    public let furiganaFontSize: CGFloat
    public let furiganaColor: Color
    public let verticalSpacing: CGFloat

    public init(
        _ text: String,
        baseFont: Font = .system(size: 15, weight: .medium, design: .serif),
        baseColor: Color = .primary,
        furiganaFontSize: CGFloat = 9,
        furiganaColor: Color = .secondary,
        verticalSpacing: CGFloat = 4
    ) {
        self.text = text
        self.baseFont = baseFont
        self.baseColor = baseColor
        self.furiganaFontSize = furiganaFontSize
        self.furiganaColor = furiganaColor
        self.verticalSpacing = verticalSpacing
    }

    private var furiganaHeaderHeight: CGFloat {
        furiganaFontSize + 5
    }

    private var units: [FuriganaSegment] {
        let parsed = FuriganaParser.parse(text)
        var flattened: [FuriganaSegment] = []

        for segment in parsed {
            switch segment {
            case .annotated:
                flattened.append(segment)
            case .plain(let raw):
                let chars = Array(raw)
                var index = 0
                while index < chars.count {
                    let current = chars[index]
                    let next = index + 1 < chars.count ? chars[index + 1] : nil
                    if let next, FuriganaParser.isKinsokuCharacter(next) {
                        flattened.append(.plain(String([current, next])))
                        index += 2
                    } else {
                        flattened.append(.plain(String(current)))
                        index += 1
                    }
                }
            }
        }
        return flattened
    }

    public var body: some View {
        FuriganaFlowLayout(horizontalSpacing: 0, verticalSpacing: verticalSpacing) {
            ForEach(Array(units.enumerated()), id: \.offset) { _, segment in
                switch segment {
                case .plain(let content):
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(width: 1, height: furiganaHeaderHeight)
                        Text(FuriganaParser.toFullWidthDigits(content))
                            .font(baseFont)
                            .foregroundStyle(baseColor)
                            .fixedSize()
                    }
                case .annotated(let kanji, let furigana):
                    VStack(spacing: 0) {
                        Text(furigana)
                            .font(.system(size: furiganaFontSize, weight: .medium, design: .serif))
                            .foregroundStyle(furiganaColor)
                            .lineLimit(1)
                            .fixedSize()
                            .frame(height: furiganaHeaderHeight, alignment: .bottom)
                        Text(FuriganaParser.toFullWidthDigits(kanji))
                            .font(baseFont)
                            .foregroundStyle(baseColor)
                            .fixedSize()
                    }
                }
            }
        }
        .accessibilityLabel(FuriganaParser.stripAnnotations(text))
    }
}
