import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 统计共享数据模型

/// 统计条目当日来源类型
public enum StatisticSource: String, Sendable, Hashable {
    case learned
    case reviewed

    public var badgeTitle: String {
        switch self {
        case .learned: return "新学"
        case .reviewed: return "复习"
        }
    }

    public var badgeColor: Color {
        switch self {
        case .learned: return .blue
        case .reviewed: return .green
        }
    }
}

/// 统计列表统一展示项
public struct StatisticDisplayItem: Identifiable, Hashable, Sendable {
    public let id: Int
    public let japanese: String
    public let hiragana: String
    public let chinese: String
    public let level: String
    public let source: StatisticSource

    public init(
        id: Int,
        japanese: String,
        hiragana: String,
        chinese: String,
        level: String,
        source: StatisticSource = .learned
    ) {
        self.id = id
        self.japanese = japanese
        self.hiragana = hiragana
        self.chinese = chinese
        self.level = level
        self.source = source
    }
}

/// 各等级预测与达成信息
public struct LevelPredictionInfo: Sendable, Hashable {
    public let level: String
    public let isCompleted: Bool
    public let completionDateText: String?
    public let predictedDateText: String?
    public let remainingDays: Int
    public let remainingCount: Int

    public init(
        level: String,
        isCompleted: Bool,
        completionDateText: String?,
        predictedDateText: String?,
        remainingDays: Int,
        remainingCount: Int
    ) {
        self.level = level
        self.isCompleted = isCompleted
        self.completionDateText = completionDateText
        self.predictedDateText = predictedDateText
        self.remainingDays = remainingDays
        self.remainingCount = remainingCount
    }
}

/// 全等级通关预测概览
public struct OverallPredictionSummary: Sendable, Hashable {
    public let totalRemainingDays: Int
    public let estimatedCompletionDateText: String?
    public let isAllCompleted: Bool
    public let dailyGoal: Int

    public init(
        totalRemainingDays: Int,
        estimatedCompletionDateText: String?,
        isAllCompleted: Bool,
        dailyGoal: Int
    ) {
        self.totalRemainingDays = totalRemainingDays
        self.estimatedCompletionDateText = estimatedCompletionDateText
        self.isAllCompleted = isAllCompleted
        self.dailyGoal = dailyGoal
    }
}

// MARK: - 通关预测计算与达成记录持久化

public enum StatisticsPredictionCalculator {
    public static let standardLevels: [String] = ["N5", "N4", "N3", "N2", "N1"]

    private static let wordCompletionDatesKey = "stats_word_level_completion_dates"
    private static let grammarCompletionDatesKey = "stats_grammar_level_completion_dates"

    public static func loadWordCompletionDates(from defaults: UserDefaults = .standard) -> [String: Int] {
        loadCompletionDates(forKey: wordCompletionDatesKey, from: defaults)
    }

    public static func saveWordCompletionDate(level: String, epochDay: Int, to defaults: UserDefaults = .standard) {
        saveCompletionDate(level: level, epochDay: epochDay, forKey: wordCompletionDatesKey, to: defaults)
    }

    public static func loadGrammarCompletionDates(from defaults: UserDefaults = .standard) -> [String: Int] {
        loadCompletionDates(forKey: grammarCompletionDatesKey, from: defaults)
    }

    public static func saveGrammarCompletionDate(level: String, epochDay: Int, to defaults: UserDefaults = .standard) {
        saveCompletionDate(level: level, epochDay: epochDay, forKey: grammarCompletionDatesKey, to: defaults)
    }

    private static func loadCompletionDates(forKey key: String, from defaults: UserDefaults) -> [String: Int] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: Int].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private static func saveCompletionDate(level: String, epochDay: Int, forKey key: String, to defaults: UserDefaults) {
        var current = loadCompletionDates(forKey: key, from: defaults)
        current[level] = epochDay
        if let encoded = try? JSONEncoder().encode(current) {
            defaults.set(encoded, forKey: key)
        }
    }

    /// 推算 N5~N1 各等级通关预测及全等级汇总，并在首次达成时回调持久化达成日
    public static func calculatePredictions(
        levels: [String] = standardLevels,
        learnedCountMap: [String: Int],
        totalCountMap: [String: Int],
        recordedCompletionDates: [String: Int],
        fallbackCompletionDates: [String: Int],
        dailyGoal: Int,
        todayEpochDay: Int,
        onLevelCompletedFirstTime: (String, Int) -> Void
    ) -> (predictions: [String: LevelPredictionInfo], overall: OverallPredictionSummary) {
        let effectiveDailyGoal = max(dailyGoal, 1)
        let calendar = Calendar(identifier: .gregorian)
        let todayStart = calendar.startOfDay(for: Date())

        var predictionMap: [String: LevelPredictionInfo] = [:]
        var cumulativeDays = 0
        var hasAnyUncompleted = false

        for level in levels {
            let learned = learnedCountMap[level] ?? 0
            let total = totalCountMap[level] ?? 0
            let isCompleted = total > 0 && learned >= total
            let remaining = max(0, total - learned)

            if isCompleted {
                var resolvedEpochDay = recordedCompletionDates[level]
                if resolvedEpochDay == nil {
                    let fallback = fallbackCompletionDates[level] ?? 0
                    let targetDay = fallback > 0 ? fallback : todayEpochDay
                    resolvedEpochDay = targetDay
                    onLevelCompletedFirstTime(level, targetDay)
                }

                let dateText: String
                if let epochDay = resolvedEpochDay, epochDay > 0 {
                    dateText = "\(formatEpochDayYMD(epochDay)) 达成"
                } else {
                    dateText = "已达成"
                }

                predictionMap[level] = LevelPredictionInfo(
                    level: level,
                    isCompleted: true,
                    completionDateText: dateText,
                    predictedDateText: nil,
                    remainingDays: 0,
                    remainingCount: 0
                )
            } else {
                hasAnyUncompleted = true
                let daysNeeded = max(1, Int(ceil(Double(remaining) / Double(effectiveDailyGoal))))
                cumulativeDays += daysNeeded

                let predictedDate = calendar.date(byAdding: .day, value: cumulativeDays, to: todayStart) ?? todayStart
                let predictedText = formatLocalDateYMD(predictedDate)

                predictionMap[level] = LevelPredictionInfo(
                    level: level,
                    isCompleted: false,
                    completionDateText: nil,
                    predictedDateText: predictedText,
                    remainingDays: cumulativeDays,
                    remainingCount: remaining
                )
            }
        }

        let estimatedText: String? = if hasAnyUncompleted {
            formatLocalDateYMD(calendar.date(byAdding: .day, value: cumulativeDays, to: todayStart) ?? todayStart)
        } else {
            nil
        }

        let overallSummary = OverallPredictionSummary(
            totalRemainingDays: cumulativeDays,
            estimatedCompletionDateText: estimatedText,
            isAllCompleted: !hasAnyUncompleted,
            dailyGoal: effectiveDailyGoal
        )

        return (predictionMap, overallSummary)
    }

    private static func formatEpochDayYMD(_ epochDay: Int) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(epochDay) * 86400.0)
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    private static func formatLocalDateYMD(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }
}

// MARK: - 公共统计列表与空状态组件

/// 统计页面分组标题
public struct StatisticsSectionTitle: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.headline.weight(.heavy))
            .foregroundStyle(.secondary)
            .padding(.vertical, 4)
    }
}

/// 可折叠分页展示的统计列表卡片
public struct StatisticsListCard<Destination: View>: View {
    private let items: [StatisticDisplayItem]
    private let isWord: Bool
    private let showSourceBadge: Bool
    private let destination: (StatisticDisplayItem) -> Destination

    @State private var visibleCount: Int = 5

    private let defaultShowCount = 5
    private let pageSize = 30

    private let avatarPalette: [Color] = [
        .blue, .orange, .green, .indigo, .teal, .purple, .pink, .cyan
    ]

    public init(
        items: [StatisticDisplayItem],
        isWord: Bool,
        showSourceBadge: Bool = true,
        @ViewBuilder destination: @escaping (StatisticDisplayItem) -> Destination
    ) {
        self.items = items
        self.isWord = isWord
        self.showSourceBadge = showSourceBadge
        self.destination = destination
    }

    private var shouldCollapse: Bool {
        items.count > defaultShowCount + 1
    }

    private var displayedItems: [StatisticDisplayItem] {
        if !shouldCollapse {
            return items
        }
        return Array(items.prefix(visibleCount))
    }

    private var remainingCount: Int {
        max(0, items.count - visibleCount)
    }

    private var isFullyExpanded: Bool {
        visibleCount >= items.count
    }

    public var body: some View {
        NemoCard(cornerRadius: 22, padding: 16) {
            VStack(spacing: 4) {
                ForEach(Array(displayedItems.enumerated()), id: \.element.id) { index, item in
                    let avatarColor = avatarPalette[index % avatarPalette.count]
                    NavigationLink {
                        destination(item)
                    } label: {
                        StatisticsItemRow(
                            item: item,
                            avatarColor: avatarColor,
                            showSourceBadge: showSourceBadge,
                            isWord: isWord
                        )
                    }
                    .buttonStyle(.nemoPressable)

                    if index < displayedItems.count - 1 {
                        Divider()
                            .padding(.leading, 62)
                            .opacity(0.6)
                    }
                }

                if shouldCollapse {
                    Divider()
                        .padding(.top, 6)
                        .opacity(0.6)

                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                            if visibleCount < items.count {
                                visibleCount = min(items.count, visibleCount + pageSize)
                            } else {
                                visibleCount = defaultShowCount
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(isFullyExpanded ? "收起" : "展开查看更多 (剩余 \(remainingCount) 项)")
                                .font(.subheadline.weight(.bold))
                            Image(systemName: isFullyExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .padding(.bottom, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onChange(of: items.count) { _, newCount in
            if newCount <= defaultShowCount + 1 {
                visibleCount = defaultShowCount
            } else if visibleCount > newCount {
                visibleCount = max(defaultShowCount, newCount)
            }
        }
    }
}

/// 统计列表单行视图
public struct StatisticsItemRow: View {
    public let item: StatisticDisplayItem
    public let avatarColor: Color
    public let showSourceBadge: Bool
    public let isWord: Bool

    @Environment(\.colorScheme) private var colorScheme

    public init(
        item: StatisticDisplayItem,
        avatarColor: Color,
        showSourceBadge: Bool = true,
        isWord: Bool = true
    ) {
        self.item = item
        self.avatarColor = avatarColor
        self.showSourceBadge = showSourceBadge
        self.isWord = isWord
    }

    private var avatarChar: String {
        String(item.japanese.first ?? "?")
    }

    private var secondaryText: String {
        if !item.hiragana.isEmpty && !item.chinese.isEmpty {
            return "\(item.hiragana) · \(item.chinese)"
        }
        return item.hiragana.isEmpty ? item.chinese : item.hiragana
    }

    public var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(avatarColor.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    .frame(width: 48, height: 48)

                Text(avatarChar)
                    .font(.system(size: 20, weight: .black, design: .serif))
                    .foregroundStyle(avatarColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if showSourceBadge {
                        Text(item.source.badgeTitle)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(item.source.badgeColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                item.source.badgeColor.opacity(colorScheme == .dark ? 0.2 : 0.12),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                    }

                    if !item.level.isEmpty {
                        Text(item.level)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Color.nemoTertiaryGroupedBackground,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                    }

                    Text(item.japanese)
                        .font(.system(size: 16, weight: .heavy, design: isWord ? .serif : .default))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                if !secondaryText.isEmpty {
                    Text(secondaryText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// 统计列表加载态骨架卡片
public struct StatisticsListSkeletonCard: View {
    private let titleWidths: [CGFloat] = [110, 140, 96, 128, 106]
    private let subtitleWidths: [CGFloat] = [190, 160, 210, 175, 195]

    public init() {}

    public var body: some View {
        NemoCard(cornerRadius: 22, padding: 16) {
            VStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { index in
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                            .frame(width: 48, height: 48)

                        VStack(alignment: .leading, spacing: 6) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.08))
                                .frame(width: titleWidths[index], height: 15)

                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                                .frame(width: subtitleWidths[index], height: 12)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 10)

                    if index < 4 {
                        Divider()
                            .padding(.leading, 62)
                            .opacity(0.4)
                    }
                }
            }
            .redacted(reason: .placeholder)
        }
    }
}

/// 统计列表空状态卡片
public struct StatisticsEmptyStateCard: View {
    private let message: String
    private let subtitle: String
    private let systemImage: String
    private let accentColor: Color

    @Environment(\.colorScheme) private var colorScheme

    public init(
        message: String,
        subtitle: String,
        systemImage: String,
        accentColor: Color = .green
    ) {
        self.message = message
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.accentColor = accentColor
    }

    public var body: some View {
        NemoCard(cornerRadius: 22, padding: 28) {
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accentColor.opacity(colorScheme == .dark ? 0.2 : 0.14))
                        .frame(width: 48, height: 48)

                    Image(systemName: systemImage)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(accentColor)
                }

                VStack(spacing: 4) {
                    Text(message)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)

                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        }
    }
}

// MARK: - 等级分布与通关预测弹窗

/// 等级分布与通关预测弹窗（对齐 Android LevelBreakdownDialog）
public struct LevelBreakdownSheet: View {
    public let title: String
    public let data: [String: Int]
    public let totalData: [String: Int]
    public let themeColor: Color
    public let predictions: [String: LevelPredictionInfo]
    public let overallPrediction: OverallPredictionSummary?
    public let itemUnit: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var expandedLevel: String? = nil
    @State private var isPinned: Bool = false
    @State private var isProgressAnimated: Bool = false

    private let levelList = ["N5", "N4", "N3", "N2", "N1"]

    public init(
        title: String,
        data: [String: Int],
        totalData: [String: Int],
        themeColor: Color,
        predictions: [String: LevelPredictionInfo],
        overallPrediction: OverallPredictionSummary?,
        itemUnit: String
    ) {
        self.title = title
        self.data = data
        self.totalData = totalData
        self.themeColor = themeColor
        self.predictions = predictions
        self.overallPrediction = overallPrediction
        self.itemUnit = itemUnit
    }

    private var totalCount: Int {
        data.values.reduce(0, +)
    }

    private var grandTotalCount: Int {
        totalData.values.reduce(0, +)
    }

    private var grandPercentage: Int {
        guard grandTotalCount > 0 else { return 0 }
        return Int(Double(totalCount) / Double(grandTotalCount) * 100.0)
    }

    private var grandProgressFraction: Double {
        guard isProgressAnimated, grandTotalCount > 0 else { return 0 }
        return min(max(Double(totalCount) / Double(grandTotalCount), 0), 1)
    }

    private func levelColor(for level: String) -> Color {
        switch level {
        case "N1": return .red
        case "N2": return .orange
        case "N3": return .yellow
        case "N4": return .green
        case "N5": return .blue
        default: return themeColor
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 16) {
                    overallProgressCard

                    VStack(spacing: 8) {
                        ForEach(levelList, id: \.self) { level in
                            levelRow(level: level)
                        }
                    }

                    if let overall = overallPrediction {
                        overallPredictionCard(overall: overall)
                    }

                    Divider()
                        .padding(.top, 2)

                    HStack {
                        Text("已掌握总计")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text("\(totalCount)")
                            .font(.title2.weight(.black))
                            .fontDesign(.rounded)
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 6)
                }
                .padding(20)
            }
            .background(Color.nemoGroupedBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NemoSheetCloseButton {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
                isProgressAnimated = true
            }
        }
        .task(id: "\(expandedLevel ?? "")_\(isPinned)") {
            guard expandedLevel != nil, !isPinned else { return }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                expandedLevel = nil
            }
        }
    }

    private var overallProgressCard: some View {
        NemoCard(cornerRadius: 16, padding: 14) {
            VStack(spacing: 8) {
                HStack {
                    Text("整体掌握比: \(totalCount) / \(grandTotalCount)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text("\(grandPercentage)%")
                        .font(.headline.weight(.bold))
                        .fontDesign(.rounded)
                        .foregroundStyle(themeColor)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.nemoTertiaryGroupedBackground)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [themeColor.opacity(0.7), themeColor],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: proxy.size.width * grandProgressFraction)
                    }
                }
                .frame(height: 6)
            }
        }
    }

    @ViewBuilder
    private func levelRow(level: String) -> some View {
        let count = data[level] ?? 0
        let total = totalData[level] ?? 0
        let color = levelColor(for: level)
        let prediction = predictions[level]
        let isExpanded = expandedLevel == level
        let actualProgress = total > 0 ? min(max(Double(count) / Double(total), 0), 1) : 0
        let animatedFraction = isProgressAnimated ? actualProgress : 0
        let percent = Int(actualProgress * 100.0)

        VStack(spacing: 0) {
            ZStack(alignment: .leading) {
                GeometryReader { proxy in
                    if animatedFraction > 0 {
                        LinearGradient(
                            colors: [color.opacity(0.04), color.opacity(0.16)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: proxy.size.width * animatedFraction)
                    }
                }

                HStack(spacing: 12) {
                    Text(level)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(color)
                        .frame(width: 38, height: 22)
                        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(color.opacity(0.3), lineWidth: 0.5)
                        )

                    Text("已学 \(count) / \(total)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    HStack(spacing: 3) {
                        Text("\(percent)%")
                            .font(.subheadline.weight(.bold))
                            .fontDesign(.rounded)
                            .foregroundStyle(percent > 0 ? color : Color.secondary.opacity(0.45))

                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(isExpanded ? Color.primary.opacity(0.7) : Color.secondary.opacity(0.5))
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                triggerSelectionHaptic()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                    if isExpanded {
                        expandedLevel = nil
                        isPinned = false
                    } else {
                        expandedLevel = level
                        isPinned = false
                    }
                }
            }
            .onLongPressGesture {
                triggerImpactHaptic()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                    if isExpanded && isPinned {
                        expandedLevel = nil
                        isPinned = false
                    } else {
                        expandedLevel = level
                        isPinned = true
                    }
                }
            }

            if isExpanded, let prediction {
                HStack {
                    if prediction.isCompleted {
                        Text("达成记录：\(prediction.completionDateText ?? "已达成")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(color)

                        Spacer()

                        if isPinned {
                            Text("固定中")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(color.opacity(0.9))
                        }
                    } else {
                        Text("预计学完：\(prediction.predictedDateText ?? "—")")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.primary)

                        Spacer()

                        HStack(spacing: 4) {
                            Text("约需 \(prediction.remainingDays) 天 (余 \(prediction.remainingCount)\(itemUnit))")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(color)

                            if isPinned {
                                Text("固定")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(color.opacity(0.85))
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(color.opacity(0.08))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(Color.nemoSecondaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isExpanded
                        ? color.opacity(isPinned ? 0.85 : 0.6)
                        : Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                    lineWidth: isExpanded ? (isPinned ? 1.5 : 1.0) : 0.5
                )
        )
    }

    private func overallPredictionCard(overall: OverallPredictionSummary) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(overall.isAllCompleted
                    ? "全等级已圆满达成"
                    : "通关预计：\(overall.estimatedCompletionDateText ?? "—")"
                )
                .font(.footnote.weight(.bold))
                .foregroundStyle(.primary)

                if !overall.isAllCompleted {
                    Text("按每日 \(overall.dailyGoal)\(itemUnit) 目标推算")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if !overall.isAllCompleted {
                Text("约\(overall.totalRemainingDays)天")
                    .font(.subheadline.weight(.bold))
                    .fontDesign(.rounded)
                    .foregroundStyle(themeColor)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(themeColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(themeColor.opacity(0.22), lineWidth: 0.5)
        )
    }

    private func triggerSelectionHaptic() {
        #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    private func triggerImpactHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }
}

// MARK: - 统计条目原生详情视图

/// 从统计列表进入的单词详情视图（复用既有 WordCardBackView 与全局 TTS 发音服务）
public struct StatisticsWordDetailView: View {
    public let word: Word

    @ObservedObject private var ttsService = TtsSpeechService.shared

    public init(word: Word) {
        self.word = word
    }

    public var body: some View {
        WordCardBackView(
            word: word,
            onSpeak: { text in
                ttsService.speak(text: text, language: "ja-JP", id: text)
            },
            isPlaying: ttsService.isSpeaking,
            playingText: ttsService.currentPlayingId
        )
        .padding(16)
        .background(Color.nemoGroupedBackground.ignoresSafeArea())
        .background {
            NemoTabBarFollowsThePush()
        }
        .navigationTitle(word.japanese)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onDisappear {
            ttsService.stop()
        }
    }
}

/// 从统计列表进入的语法详情视图
public struct StatisticsGrammarDetailView: View {
    public let grammar: Grammar

    @ObservedObject private var ttsService = TtsSpeechService.shared

    public init(grammar: Grammar) {
        self.grammar = grammar
    }

    private var usages: [GrammarUsage] {
        grammar.content?.usages ?? []
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                NemoCard(cornerRadius: 22, padding: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        if !grammar.level.isEmpty {
                            Text(grammar.level.uppercased())
                                .font(.caption.weight(.bold))
                                .foregroundStyle(grammar.jlptLevel.accentColor)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(grammar.jlptLevel.accentColor.opacity(0.14), in: Capsule())
                        }

                        Text(grammar.title)
                            .font(.title2.weight(.heavy))
                            .foregroundStyle(.primary)
                    }
                }

                if usages.isEmpty {
                    NemoCard(cornerRadius: 22, padding: 18) {
                        Text("暂无详细语法解析")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(Array(usages.enumerated()), id: \.offset) { usageIndex, usage in
                        usageSection(usageIndex: usageIndex, usage: usage)
                    }
                }
            }
            .padding(16)
        }
        .background(Color.nemoGroupedBackground.ignoresSafeArea())
        .background {
            NemoTabBarFollowsThePush()
        }
        .nemoTopAppBarEffect()
        .navigationTitle(grammar.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onDisappear {
            ttsService.stop()
        }
    }

    @ViewBuilder
    private func usageSection(usageIndex: Int, usage: GrammarUsage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if usages.count > 1 {
                HStack(spacing: 8) {
                    Text("用法 \(usageIndex + 1)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.indigo)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    if let subtype = usage.subtype, !subtype.isEmpty {
                        Text(subtype)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                    }
                }
                .padding(.horizontal, 4)
            }

            if let connection = usage.connection, !connection.isEmpty {
                NemoCard(cornerRadius: 20, padding: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("接续", systemImage: "link")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.secondary)

                        Text(connection)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                }
            }

            NemoCard(cornerRadius: 20, padding: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("说明", systemImage: "lightbulb.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.indigo)

                    let explanation = (usage.explanation?.isEmpty == false) ? usage.explanation! : "暂无详细释义"
                    Text(explanation)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineSpacing(4)
                }
            }

            if let notes = usage.notes, !notes.isEmpty {
                NemoCard(cornerRadius: 20, padding: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("注意", systemImage: "exclamationmark.circle.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.orange)

                        Text(notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineSpacing(4)
                    }
                }
            }

            if !usage.examples.isEmpty {
                NemoCard(cornerRadius: 20, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("例句", systemImage: "text.quote")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.secondary)

                        ForEach(Array(usage.examples.enumerated()), id: \.offset) { exampleIndex, example in
                            HStack(alignment: .center, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(example.sentence)
                                        .font(.subheadline.weight(.medium))
                                        .fontDesign(.serif)
                                        .foregroundStyle(.primary)

                                    if !example.translation.isEmpty {
                                        Text(example.translation)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                let audioId = "grammar_\(grammar.id)_\(usageIndex)_\(exampleIndex)"
                                Button {
                                    ttsService.speak(text: example.sentence, language: "ja-JP", id: audioId)
                                } label: {
                                    Image(systemName: ttsService.isSpeaking && ttsService.currentPlayingId == audioId ? "waveform" : "speaker.wave.2.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 34, height: 34)
                                        .background(Color.primary.opacity(0.05), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }

                            if exampleIndex < usage.examples.count - 1 {
                                Divider()
                                    .opacity(0.5)
                            }
                        }
                    }
                }
            }
        }
    }
}
