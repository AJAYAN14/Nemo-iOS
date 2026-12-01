import Foundation

/// 语法例句结构模型。
public struct GrammarExample: Codable, Sendable, Hashable {
    public let sentence: String
    public let translation: String
    public let source: String?
    public let isDialog: Bool

    public init(
        sentence: String,
        translation: String,
        source: String? = nil,
        isDialog: Bool = false
    ) {
        self.sentence = sentence
        self.translation = translation
        self.source = source
        self.isDialog = isDialog
    }

    private enum CodingKeys: String, CodingKey {
        case sentence
        case translation
        case source
        case isDialog
        case isDialogSnake = "is_dialog"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.sentence = try container.decodeIfPresent(String.self, forKey: .sentence) ?? ""
        self.translation = try container.decodeIfPresent(String.self, forKey: .translation) ?? ""
        self.source = try container.decodeIfPresent(String.self, forKey: .source)
        if let camel = try container.decodeIfPresent(Bool.self, forKey: .isDialog) {
            self.isDialog = camel
        } else {
            self.isDialog = try container.decodeIfPresent(Bool.self, forKey: .isDialogSnake) ?? false
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(sentence, forKey: .sentence)
        try container.encode(translation, forKey: .translation)
        try container.encodeIfPresent(source, forKey: .source)
        try container.encode(isDialog, forKey: .isDialog)
    }
}

/// 语法具体用法结构模型。
public struct GrammarUsage: Codable, Sendable, Hashable {
    public let subtype: String?
    public let connection: String?
    public let explanation: String?
    public let notes: String?
    public let examples: [GrammarExample]

    public init(
        subtype: String? = nil,
        connection: String? = nil,
        explanation: String? = nil,
        notes: String? = nil,
        examples: [GrammarExample] = []
    ) {
        self.subtype = subtype
        self.connection = connection
        self.explanation = explanation
        self.notes = notes
        self.examples = examples
    }

    private enum CodingKeys: String, CodingKey {
        case subtype
        case connection
        case explanation
        case notes
        case examples
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.subtype = try container.decodeIfPresent(String.self, forKey: .subtype)
        self.connection = try container.decodeIfPresent(String.self, forKey: .connection)
        self.explanation = try container.decodeIfPresent(String.self, forKey: .explanation)
        self.notes = try container.decodeIfPresent(String.self, forKey: .notes)
        self.examples = try container.decodeIfPresent([GrammarExample].self, forKey: .examples) ?? []
    }
}

/// 语法内容包装结构模型。
public struct GrammarContent: Codable, Sendable, Hashable {
    public let usages: [GrammarUsage]?

    public init(usages: [GrammarUsage]? = nil) {
        self.usages = usages
    }
}

/// 日语语法实体数据模型。
public struct Grammar: Identifiable, Codable, Sendable, Hashable {
    public let id: Int
    public let rawId: String?
    public let level: String
    public let title: String
    public let content: GrammarContent?
    public let isDelisted: Bool
    public let updatedAt: String?

    public init(
        id: Int,
        rawId: String? = nil,
        level: String,
        title: String,
        content: GrammarContent? = nil,
        isDelisted: Bool = false,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.rawId = rawId
        self.level = level
        self.title = title
        self.content = content
        self.isDelisted = isDelisted
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case rawId = "raw_id"
        case level
        case title
        case content
        case isDelisted = "is_delisted"
        case updatedAt = "updated_at"
    }

    /// 映射对应的 JLPT 等级枚举
    public var jlptLevel: JLPTLevel {
        JLPTLevel(rawValue: level.uppercased()) ?? .all
    }

    /// 首选接续形态描述
    public var connectionText: String {
        content?.usages?.first?.connection ?? ""
    }

    /// 首选核心释义说明
    public var explanationText: String {
        content?.usages?.first?.explanation ?? ""
    }

    /// 本地多维模糊搜索匹配
    public func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return title.localizedCaseInsensitiveContains(trimmed) ||
            explanationText.localizedCaseInsensitiveContains(trimmed) ||
            connectionText.localizedCaseInsensitiveContains(trimmed)
    }
}
