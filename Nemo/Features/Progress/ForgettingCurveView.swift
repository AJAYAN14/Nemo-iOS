import SwiftUI

public struct ForgettingCurveView: View {
    @State private var store = ForgettingCurveStore()
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ScrollView {
            if store.isLoading || store.curveData == nil {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 420)
            } else if let data = store.curveData {
                VStack(alignment: .leading, spacing: 0) {
                    Picker(
                        "时间范围",
                        selection: Binding(
                            get: { store.selectedRange },
                            set: { newRange in
                                if newRange != store.selectedRange {
                                    store.setTimeRange(newRange)
                                    #if canImport(UIKit)
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    #endif
                                }
                            }
                        )
                    ) {
                        ForEach(CurveTimeRange.allCases) { range in
                            Text(range.label).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    if !data.stages.isEmpty {
                        CurveStageSelector(
                            stages: data.stages,
                            selectedStage: store.selectedStage,
                            onStageSelected: { store.setStage($0) }
                        )
                        .padding(.top, 10)
                    }

                    ForgettingCurveChartView(data: data)
                        .padding(.horizontal, 8)
                        .padding(.top, 8)

                    CurveLegend(
                        selectedStage: store.selectedStage,
                        alertThreshold: data.alertThreshold
                    )
                    .padding(.horizontal, 24)
                    .padding(.top, 16)

                    CurveAlertCard(alertInsight: data.alertInsight)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                }
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
        .background(Color.nemoGroupedBackground.ignoresSafeArea())
        .navigationTitle("遗忘曲线")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await store.loadCurveData()
        }
    }
}

// MARK: - 记忆分层阶段选择器
private struct CurveStageSelector: View {
    let stages: [StageStat]
    let selectedStage: CurveStage
    let onStageSelected: (CurveStage) -> Void

    @Environment(\.colorScheme) private var colorScheme
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(stages) { stat in
                    let stage = stat.stage
                    let isSelected = stage == selectedStage
                    let isAvailable = stat.isAvailable || stage == .composite
                    let stageColor = stage.themeColor

                    let bgColor: Color = {
                        if isSelected { return stageColor.opacity(isDark ? 0.22 : 0.14) }
                        if !isAvailable { return isDark ? Color.white.opacity(0.03) : Color.black.opacity(0.02) }
                        return isDark ? Color(uiColor: .secondarySystemGroupedBackground) : .white
                    }()

                    let borderColor: Color = isSelected ? stageColor.opacity(0.6) : .clear

                    let textColor: Color = {
                        if isSelected { return stageColor }
                        if !isAvailable { return isDark ? CurveNeutralPalette.gray600 : CurveNeutralPalette.gray400 }
                        return isDark ? CurveNeutralPalette.gray300 : CurveNeutralPalette.gray700
                    }()

                    Button {
                        if isAvailable && stage != selectedStage {
                            onStageSelected(stage)
                            #if canImport(UIKit)
                            UISelectionFeedbackGenerator().selectionChanged()
                            #endif
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(isAvailable ? stageColor : stageColor.opacity(0.3))
                                .frame(width: 6, height: 6)

                            Text(stage.label)
                                .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(textColor)

                            if stage != .composite {
                                Text("\(stat.count)")
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(textColor.opacity(0.75))
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(bgColor)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(borderColor, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!isAvailable)
                }
            }
            .padding(.horizontal, 16)
            .animation(.easeInOut(duration: 0.25), value: selectedStage)
        }
    }
}

// MARK: - 图例组件
private struct CurveLegend: View {
    let selectedStage: CurveStage
    let alertThreshold: Double

    var body: some View {
        let thresholdPercent = Int((alertThreshold * 100).rounded())
        VStack(alignment: .leading, spacing: 8) {
            LegendItem(
                color: selectedStage.themeColor,
                text: "\(selectedStage.label)遗忘曲线",
                isDashed: false
            )
            LegendItem(
                color: CurveStage.mature.themeColor,
                text: "艾宾浩斯遗忘曲线 (标准参考)",
                isDashed: true
            )
            LegendItem(
                color: ForgettingCurveData.alertGoldColor,
                text: "自适应警戒线 (\(thresholdPercent)%)",
                isDashed: true
            )
        }
    }
}

private struct LegendItem: View {
    let color: Color
    let text: String
    let isDashed: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)

            if isDashed {
                Canvas { context, size in
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: size.height / 2))
                    path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                    context.stroke(
                        path,
                        with: .color(color),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 6])
                    )
                }
                .frame(width: 20, height: 2)
            } else {
                RoundedRectangle(cornerRadius: 1)
                    .fill(color)
                    .frame(width: 20, height: 2)
            }

            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 记忆警戒推演卡片
private struct CurveAlertCard: View {
    let alertInsight: AlertInsight?

    @Environment(\.colorScheme) private var colorScheme
    private var isDark: Bool { colorScheme == .dark }

    private var cardBackground: Color {
        isDark
            ? Color(uiColor: .secondarySystemGroupedBackground)
            : ForgettingCurveData.alertCardBgLight
    }

    var body: some View {
        Group {
            if let insight = alertInsight {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(insight.color)
                            .frame(width: 8, height: 8)

                        Text(insight.title)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(insight.color)

                        Spacer()

                        let thresholdPercent = Int((insight.alertThreshold * 100).rounded())
                        Text("\(thresholdPercent)%临界: \(insight.criticalDays)天")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(insight.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(insight.color.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    Text(insight.message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineSpacing(3)

                    diagnosisBar(insight: insight)
                        .padding(.top, 4)
                }
                .padding(16)
            } else {
                Text("学习的时间越久，你的遗忘曲线统计将越精准。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func diagnosisBar(insight: AlertInsight) -> some View {
        let target = insight.targetRetention
        let targetPercent = Int((target * 100).rounded())

        let (displayText, statusLabel, statusColor): (String, String, Color) = {
            if let actual = insight.actualRetention {
                let delta = target - actual
                let actualPercent = Int((actual * 100).rounded())
                let (label, color): (String, Color) = {
                    if abs(delta) <= 0.02 { return ("表现平稳", CurveStage.mature.themeColor) }
                    if delta > 0.02 && target <= 0.90 { return ("负荷偏高", CurveStage.composite.themeColor) }
                    if target >= 0.92 && actual < target { return ("强化监控", CurveStage.youngEarly.themeColor) }
                    if actual - target > 0.02 { return ("掌握扎实", CurveStage.mature.themeColor) }
                    if target <= 0.85 { return ("轻量维护", CurveStage.youngDeveloping.themeColor) }
                    return ("自适应微调", .accentColor)
                }()
                return ("目标保留率: \(targetPercent)%  |  实际回忆率: \(actualPercent)%", label, color)
            } else {
                return ("目标保留率: \(targetPercent)%  |  实际回忆率: 采集中", "样本不足(需≥10条)", .accentColor)
            }
        }()

        return HStack {
            Text(displayText)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Spacer()

            Text(statusLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(statusColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(statusColor.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
