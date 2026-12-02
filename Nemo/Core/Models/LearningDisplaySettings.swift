//
//  LearningDisplaySettings.swift
//  Nemo
//

import Foundation
import SwiftUI

/// 学习界面通用字重选项（对齐 Android LearningFontWeightOption）
public enum LearningFontWeightOption: String, Codable, CaseIterable, Sendable {
    case regular
    case medium
    case semiBold
    case bold
    case extraBold

    public var weight: Font.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semiBold: return .semibold
        case .bold: return .bold
        case .extraBold: return .heavy
        }
    }

    public var displayName: String {
        switch self {
        case .regular: return "常规"
        case .medium: return "适中"
        case .semiBold: return "半粗"
        case .bold: return "粗体"
        case .extraBold: return "特粗"
        }
    }
}

/// 正文释义字重选项（对齐 Android LearningBodyWeight）
public enum LearningBodyWeight: String, Codable, CaseIterable, Sendable {
    case lighter
    case standard
    case bold

    public var weight: Font.Weight {
        switch self {
        case .lighter: return .regular
        case .standard: return .medium
        case .bold: return .bold
        }
    }

    public var displayName: String {
        switch self {
        case .lighter: return "轻盈"
        case .standard: return "标准"
        case .bold: return "加粗"
        }
    }
}

/// 日语字体风格（对齐 Android LearningJapaneseFontStyle）
public enum LearningJapaneseFontStyle: String, Codable, CaseIterable, Sendable {
    case serif
    case sansSerif

    public var fontDesign: Font.Design {
        switch self {
        case .serif: return .serif
        case .sansSerif: return .default
        }
    }

    public var displayName: String {
        switch self {
        case .serif: return "衬线体"
        case .sansSerif: return "无衬线"
        }
    }
}

/// 字间距选项（对齐 Android LearningLetterSpacing）
public enum LearningLetterSpacing: String, Codable, CaseIterable, Sendable {
    case tight
    case standard
    case wide

    public var deltaPoints: CGFloat {
        switch self {
        case .tight: return -0.4
        case .standard: return 0
        case .wide: return 0.8
        }
    }

    public var displayName: String {
        switch self {
        case .tight: return "紧凑"
        case .standard: return "标准"
        case .wide: return "宽松"
        }
    }
}

/// 学习界面字体与排版设置模型（100% 对齐 Android LearningDisplaySettings）
public struct LearningDisplaySettings: Codable, Equatable, Sendable {
    public var globalFontScale: Double
    public var wordTitleScale: Double
    public var readingScale: Double
    public var meaningScale: Double
    public var exampleScale: Double
    public var furiganaScale: Double
    public var lineSpacingScale: Double
    public var titleWeight: LearningFontWeightOption
    public var readingWeight: LearningFontWeightOption
    public var meaningWeight: LearningBodyWeight
    public var exampleWeight: LearningFontWeightOption
    public var japaneseFontStyle: LearningJapaneseFontStyle
    public var letterSpacing: LearningLetterSpacing

    public static let defaultScale: Double = 1.0
    public static let minGlobalScale: Double = 0.85
    public static let maxGlobalScale: Double = 1.35
    public static let minItemScale: Double = 0.85
    public static let maxTitleScale: Double = 1.35
    public static let maxItemScale: Double = 1.40
    public static let minFuriganaScale: Double = 0.80
    public static let minLineSpacingScale: Double = 0.90
    public static let maxLineSpacingScale: Double = 1.30

    public static let `default` = LearningDisplaySettings()

    public init(
        globalFontScale: Double = defaultScale,
        wordTitleScale: Double = defaultScale,
        readingScale: Double = defaultScale,
        meaningScale: Double = defaultScale,
        exampleScale: Double = defaultScale,
        furiganaScale: Double = defaultScale,
        lineSpacingScale: Double = defaultScale,
        titleWeight: LearningFontWeightOption = .bold,
        readingWeight: LearningFontWeightOption = .medium,
        meaningWeight: LearningBodyWeight = .standard,
        exampleWeight: LearningFontWeightOption = .regular,
        japaneseFontStyle: LearningJapaneseFontStyle = .serif,
        letterSpacing: LearningLetterSpacing = .standard
    ) {
        self.globalFontScale = globalFontScale
        self.wordTitleScale = wordTitleScale
        self.readingScale = readingScale
        self.meaningScale = meaningScale
        self.exampleScale = exampleScale
        self.furiganaScale = furiganaScale
        self.lineSpacingScale = lineSpacingScale
        self.titleWeight = titleWeight
        self.readingWeight = readingWeight
        self.meaningWeight = meaningWeight
        self.exampleWeight = exampleWeight
        self.japaneseFontStyle = japaneseFontStyle
        self.letterSpacing = letterSpacing
    }

    public var effectiveTitleScale: CGFloat {
        CGFloat(min(max(globalFontScale * wordTitleScale, 0.75), 1.45))
    }

    public var effectiveReadingScale: CGFloat {
        CGFloat(min(max(globalFontScale * readingScale, 0.75), 1.60))
    }

    public var effectiveMeaningScale: CGFloat {
        CGFloat(min(max(globalFontScale * meaningScale, 0.75), 1.60))
    }

    public var effectiveExampleScale: CGFloat {
        CGFloat(min(max(globalFontScale * exampleScale, 0.75), 1.60))
    }

    public var effectiveFuriganaScale: CGFloat {
        CGFloat(min(max(globalFontScale * exampleScale * furiganaScale, 0.75), 1.70))
    }

    public var effectiveLabelScale: CGFloat {
        CGFloat(min(max(globalFontScale, 0.90), 1.25))
    }

    public var effectiveLineSpacingScale: CGFloat {
        CGFloat(min(max(lineSpacingScale, Self.minLineSpacingScale), Self.maxLineSpacingScale))
    }

    public func resolvedTracking(_ baseTracking: CGFloat = 0) -> CGFloat {
        baseTracking + letterSpacing.deltaPoints
    }

    /// 根据当前字体风格与字重生成日文专用字体（衬线体采用 iOS 原生内置日文明朝体 HiraMinProN）
    public func japaneseFont(size: CGFloat, weight: Font.Weight) -> Font {
        switch japaneseFontStyle {
        case .serif:
            let fontName: String
            switch weight {
            case .semibold, .bold, .heavy, .black:
                fontName = "HiraMinProN-W6"
            default:
                fontName = "HiraMinProN-W3"
            }
            return .custom(fontName, size: size)
        case .sansSerif:
            return .system(size: size, weight: weight, design: .default)
        }
    }

    public var isDefault: Bool {
        abs(globalFontScale - Self.defaultScale) < 0.001 &&
        abs(wordTitleScale - Self.defaultScale) < 0.001 &&
        abs(readingScale - Self.defaultScale) < 0.001 &&
        abs(meaningScale - Self.defaultScale) < 0.001 &&
        abs(exampleScale - Self.defaultScale) < 0.001 &&
        abs(furiganaScale - Self.defaultScale) < 0.001 &&
        abs(lineSpacingScale - Self.defaultScale) < 0.001 &&
        titleWeight == .bold &&
        readingWeight == .medium &&
        meaningWeight == .standard &&
        exampleWeight == .regular &&
        japaneseFontStyle == .serif &&
        letterSpacing == .standard
    }

    public func sanitized() -> LearningDisplaySettings {
        var copy = self
        copy.globalFontScale = min(max(globalFontScale, Self.minGlobalScale), Self.maxGlobalScale)
        copy.wordTitleScale = min(max(wordTitleScale, Self.minItemScale), Self.maxTitleScale)
        copy.readingScale = min(max(readingScale, Self.minItemScale), Self.maxItemScale)
        copy.meaningScale = min(max(meaningScale, Self.minItemScale), Self.maxItemScale)
        copy.exampleScale = min(max(exampleScale, Self.minItemScale), Self.maxItemScale)
        copy.furiganaScale = min(max(furiganaScale, Self.minFuriganaScale), Self.maxItemScale)
        copy.lineSpacingScale = min(max(lineSpacingScale, Self.minLineSpacingScale), Self.maxLineSpacingScale)
        return copy
    }
}

/// 学习排版设置持久化与全局可观察状态中心
@MainActor
@Observable
public final class LearningDisplaySettingsStore {
    public static let shared = LearningDisplaySettingsStore()
    private static let storageKey = "settings_learning_display_json"

    public private(set) var settings: LearningDisplaySettings

    private init() {
        self.settings = Self.loadFromDefaults()
    }

    public func update(_ newSettings: LearningDisplaySettings) {
        let sanitized = newSettings.sanitized()
        self.settings = sanitized
        Self.saveToDefaults(sanitized)
    }

    public func reset() {
        update(.default)
    }

    private static func loadFromDefaults() -> LearningDisplaySettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(LearningDisplaySettings.self, from: data) else {
            return .default
        }
        return decoded.sanitized()
    }

    private static func saveToDefaults(_ settings: LearningDisplaySettings) {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
