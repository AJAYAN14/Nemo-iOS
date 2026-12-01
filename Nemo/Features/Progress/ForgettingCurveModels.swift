import SwiftUI

/// 记忆分层阶段
public enum CurveStage: String, CaseIterable, Identifiable, Sendable {
    case composite
    case youngEarly
    case youngDeveloping
    case mature
    case expert

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .composite: return "全库综合"
        case .youngEarly: return "初识新词"
        case .youngDeveloping: return "发展巩固"
        case .mature: return "深度稳固"
        case .expert: return "永久长效"
        }
    }

    public var description: String {
        switch self {
        case .composite: return "全量已学项目的综合记忆抗遗忘水平"
        case .youngEarly: return "刚学习1~2次，海马体临时印记，极易遗忘"
        case .youngDeveloping: return "建立初步记忆突触，处于快速生长期"
        case .mature: return "已进入长时记忆区，具备极高抗遗忘韧性"
        case .expert: return "深度固化为直觉记忆，接近母语级永久留存"
        }
    }

    public var themeColor: Color {
        switch self {
        case .composite: return Color(red: 1.0, green: 0.584, blue: 0.0)       // #FF9500
        case .youngEarly: return Color(red: 1.0, green: 0.231, blue: 0.188)    // #FF3B30
        case .youngDeveloping: return Color(red: 0.0, green: 0.478, blue: 1.0) // #007AFF
        case .mature: return Color(red: 0.204, green: 0.780, blue: 0.349)      // #34C759
        case .expert: return Color(red: 0.686, green: 0.322, blue: 0.871)      // #AF52DE
        }
    }
}

/// 时间范围选项
public enum CurveTimeRange: Int, CaseIterable, Identifiable, Sendable {
    case short = 7
    case medium = 30
    case long = 90
    case extended = 365

    public var id: Int { rawValue }
    public var days: Int { rawValue }

    public var label: String {
        "\(rawValue)天"
    }

    public var themeColor: Color {
        switch self {
        case .short: return CurveStage.youngDeveloping.themeColor
        case .medium: return CurveStage.mature.themeColor
        case .long: return CurveStage.composite.themeColor
        case .extended: return CurveStage.expert.themeColor
        }
    }
}

/// 阶段聚合统计信息
public struct StageStat: Identifiable, Sendable, Equatable {
    public let stage: CurveStage
    public let count: Int
    public let medianStability: Double
    public let isAvailable: Bool

    public var id: CurveStage { stage }

    public init(stage: CurveStage, count: Int, medianStability: Double, isAvailable: Bool? = nil) {
        self.stage = stage
        self.count = count
        self.medianStability = medianStability
        self.isAvailable = isAvailable ?? (count > 0)
    }
}

/// 预警等级
public enum AlertLevel: Sendable, Equatable {
    case critical
    case warning
    case safe
}

/// 记忆警戒推演洞察
public struct AlertInsight: Sendable, Equatable {
    public let level: AlertLevel
    public let title: String
    public let message: String
    public let criticalDays: Int
    public let color: Color
    public let alertThreshold: Double
    public let actualRetention: Double?
    public let targetRetention: Double
}

/// 遗忘曲线单个数据点
public struct CurvePoint: Identifiable, Sendable, Equatable {
    public let dayIndex: Int
    public let retentionRate: Double

    public var id: Int { dayIndex }
}

/// 遗忘曲线数据模型
public struct ForgettingCurveData: Equatable, Sendable {
    public let standardCurve: [CurvePoint]
    public let userCurve: [CurvePoint]
    public let activeStage: CurveStage
    public let stages: [StageStat]
    public let alertInsight: AlertInsight?
    public let alertThreshold: Double
    public let actualRetention: Double?
    public let targetRetention: Double

    public static let alertGoldColor = Color(red: 1.0, green: 0.839, blue: 0.039) // #FFD60A
    public static let alertCardBgLight = Color(red: 0.949, green: 0.949, blue: 0.969) // #F2F2F7
}

/// 精确对齐 Android NemoNeutrals 色板
public enum CurveNeutralPalette {
    public static let gray50 = Color(red: 0.976, green: 0.980, blue: 0.984)   // #F9FAFB
    public static let gray200 = Color(red: 0.898, green: 0.906, blue: 0.922)  // #E5E7EB
    public static let gray300 = Color(red: 0.820, green: 0.835, blue: 0.859)  // #D1D5DB
    public static let gray400 = Color(red: 0.612, green: 0.639, blue: 0.686)  // #9CA3AF
    public static let gray500 = Color(red: 0.420, green: 0.447, blue: 0.502)  // #6B7280
    public static let gray600 = Color(red: 0.294, green: 0.333, blue: 0.388)  // #4B5563
    public static let gray700 = Color(red: 0.216, green: 0.255, blue: 0.318)  // #374151
    public static let gray900 = Color(red: 0.067, green: 0.094, blue: 0.153)  // #111827
}
