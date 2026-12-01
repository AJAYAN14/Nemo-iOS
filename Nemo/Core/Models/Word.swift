import Foundation

/// 日语单词实体数据模型。
public struct Word: Identifiable, Codable, Sendable, Hashable {
    public let id: Int
    public let rawId: String?
    public let japanese: String
    public let hiragana: String
    public let chinese: String
    public let level: String
    public let pos: String?
    public let example1: String?
    public let gloss1: String?
    public let example2: String?
    public let gloss2: String?
    public let example3: String?
    public let gloss3: String?
    public let isDelisted: Bool
    public let updatedAt: String?

    public init(
        id: Int,
        rawId: String? = nil,
        japanese: String,
        hiragana: String,
        chinese: String,
        level: String,
        pos: String? = nil,
        example1: String? = nil,
        gloss1: String? = nil,
        example2: String? = nil,
        gloss2: String? = nil,
        example3: String? = nil,
        gloss3: String? = nil,
        isDelisted: Bool = false,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.rawId = rawId
        self.japanese = Self.resolveDisplayedJapanese(japanese: japanese, hiragana: hiragana)
        self.hiragana = hiragana
        self.chinese = chinese
        self.level = level
        self.pos = pos
        self.example1 = example1
        self.gloss1 = gloss1
        self.example2 = example2
        self.gloss2 = gloss2
        self.example3 = example3
        self.gloss3 = gloss3
        self.isDelisted = isDelisted
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedJapanese = try container.decode(String.self, forKey: .japanese)
        let decodedHiragana = try container.decode(String.self, forKey: .hiragana)

        self.id = try container.decode(Int.self, forKey: .id)
        self.rawId = try container.decodeIfPresent(String.self, forKey: .rawId)
        self.japanese = Self.resolveDisplayedJapanese(japanese: decodedJapanese, hiragana: decodedHiragana)
        self.hiragana = decodedHiragana
        self.chinese = try container.decode(String.self, forKey: .chinese)
        self.level = try container.decode(String.self, forKey: .level)
        self.pos = try container.decodeIfPresent(String.self, forKey: .pos)
        self.example1 = try container.decodeIfPresent(String.self, forKey: .example1)
        self.gloss1 = try container.decodeIfPresent(String.self, forKey: .gloss1)
        self.example2 = try container.decodeIfPresent(String.self, forKey: .example2)
        self.gloss2 = try container.decodeIfPresent(String.self, forKey: .gloss2)
        self.example3 = try container.decodeIfPresent(String.self, forKey: .example3)
        self.gloss3 = try container.decodeIfPresent(String.self, forKey: .gloss3)
        self.isDelisted = try container.decodeIfPresent(Bool.self, forKey: .isDelisted) ?? false
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
    }

    public static func isEnglishLoanwordSource(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var hasLatinLetter = false
        let allowedSymbols = CharacterSet(charactersIn: " -/._()&'\"·・~～〜（）‘’“”")

        for scalar in trimmed.unicodeScalars {
            let value = scalar.value
            if (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value) {
                return false
            }
            if (0x3040...0x30FF).contains(value) {
                return false
            }
            let isLatin = (0x41...0x5A).contains(value) || (0x61...0x7A).contains(value)
            let isDigit = (0x30...0x39).contains(value)
            if isLatin {
                hasLatinLetter = true
            } else if !isDigit && !allowedSymbols.contains(scalar) {
                return false
            }
        }
        return hasLatinLetter
    }

    private static func resolveDisplayedJapanese(japanese: String, hiragana: String) -> String {
        if isEnglishLoanwordSource(japanese),
           !hiragana.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return hiragana
        }
        return japanese
    }

    enum CodingKeys: String, CodingKey {
        case id
        case rawId = "raw_id"
        case japanese
        case hiragana
        case chinese
        case level
        case pos
        case example1 = "example_1"
        case gloss1 = "gloss_1"
        case example2 = "example_2"
        case gloss2 = "gloss_2"
        case example3 = "example_3"
        case gloss3 = "gloss_3"
        case isDelisted = "is_delisted"
        case updatedAt = "updated_at"
    }

    /// 映射对应的 JLPT 等级枚举
    public var jlptLevel: JLPTLevel {
        JLPTLevel(rawValue: level.uppercased()) ?? .all
    }

    /// 本地多维模糊搜索匹配
    public func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return japanese.localizedCaseInsensitiveContains(trimmed) ||
            hiragana.localizedCaseInsensitiveContains(trimmed) ||
            chinese.localizedCaseInsensitiveContains(trimmed)
    }
}
