import SwiftUI

private struct TooltipInfo {
    let day: Int
    let userRate: Double
    let stdRate: Double
    let alertThreshold: Double
    let targetX: CGFloat
    let chartTop: CGFloat
    let chartLeft: CGFloat
    let chartRight: CGFloat
}

public struct ForgettingCurveChartView: View {
    public let data: ForgettingCurveData

    @Environment(\.colorScheme) private var colorScheme
    @State private var animationProgress: CGFloat = 0
    @State private var animatedThreshold: Double = 0.90
    @State private var touchX: CGFloat? = nil
    @State private var tooltipSize: CGSize = .zero

    public init(data: ForgettingCurveData) {
        self.data = data
    }

    private var isDark: Bool { colorScheme == .dark }
    private var standardLineColor: Color { CurveStage.mature.themeColor }
    private var userLineColor: Color { data.activeStage.themeColor }
    private var alertLineColor: Color { ForgettingCurveData.alertGoldColor }

    private var maxDayIndex: Int {
        max(
            data.standardCurve.map(\.dayIndex).max() ?? 0,
            data.userCurve.map(\.dayIndex).max() ?? 0
        )
    }

    public var body: some View {
        GeometryReader { geometry in
            let totalWidth = geometry.size.width
            let totalHeight = geometry.size.height

            let yLabelWidth: CGFloat = 32
            let leftPadding = yLabelWidth + 8
            let rightPadding: CGFloat = 16
            let topPadding: CGFloat = 24
            let bottomPadding: CGFloat = 40

            let chartLeft = leftPadding
            let chartRight = totalWidth - rightPadding
            let chartTop = topPadding
            let chartBottom = totalHeight - bottomPadding
            let chartWidth = max(chartRight - chartLeft, 1)
            let chartHeight = max(chartBottom - chartTop, 1)
            let maxX = max(maxDayIndex, 1)

            let activeTooltip = computeTooltip(
                touchX: touchX,
                chartLeft: chartLeft,
                chartRight: chartRight,
                chartTop: chartTop,
                chartWidth: chartWidth,
                maxX: maxX
            )

            ZStack(alignment: .topLeading) {
                ForgettingCurveCanvas(
                    data: data,
                    isDark: isDark,
                    maxDayIndex: maxDayIndex,
                    chartLeft: chartLeft,
                    chartRight: chartRight,
                    chartTop: chartTop,
                    chartBottom: chartBottom,
                    chartWidth: chartWidth,
                    chartHeight: chartHeight,
                    maxX: maxX,
                    activeTooltip: activeTooltip,
                    progress: animationProgress,
                    threshold: animatedThreshold
                )
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            touchX = value.location.x
                        }
                        .onEnded { _ in
                            touchX = nil
                        }
                )

                // 悬浮毛玻璃 Tooltip
                if let tip = activeTooltip {
                    tooltipView(tip: tip)
                        .background(
                            GeometryReader { proxy in
                                Color.clear
                                    .onAppear { tooltipSize = proxy.size }
                                    .onChange(of: proxy.size) { _, newSize in tooltipSize = newSize }
                            }
                        )
                        .offset(
                            x: clampedTooltipX(tip: tip),
                            y: clampedTooltipY(tip: tip)
                        )
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: 600)
        .onAppear {
            animatedThreshold = data.alertThreshold
            startCurveAnimation()
        }
        .onChange(of: data) { _, newData in
            withAnimation(.easeInOut(duration: 0.4)) {
                animatedThreshold = newData.alertThreshold
            }
            startCurveAnimation()
        }
    }

    private func startCurveAnimation() {
        animationProgress = 0
        withAnimation(.easeInOut(duration: 0.8)) {
            animationProgress = 1
        }
    }

    private func computeTooltip(
        touchX: CGFloat?,
        chartLeft: CGFloat,
        chartRight: CGFloat,
        chartTop: CGFloat,
        chartWidth: CGFloat,
        maxX: Int
    ) -> TooltipInfo? {
        guard let currentTouchX = touchX,
              !data.userCurve.isEmpty,
              !data.standardCurve.isEmpty else {
            return nil
        }

        var minDiff = CGFloat.greatestFiniteMagnitude
        var bestDayIndex = 0
        for day in 0...maxDayIndex {
            let cx = chartLeft + (CGFloat(day) / CGFloat(maxX)) * chartWidth
            let diff = abs(cx - currentTouchX)
            if diff < minDiff {
                minDiff = diff
                bestDayIndex = day
            }
        }

        guard let userPt = data.userCurve.min(by: { abs($0.dayIndex - bestDayIndex) < abs($1.dayIndex - bestDayIndex) }),
              let stdPt = data.standardCurve.min(by: { abs($0.dayIndex - bestDayIndex) < abs($1.dayIndex - bestDayIndex) }) else {
            return nil
        }

        let targetX = chartLeft + (CGFloat(bestDayIndex) / CGFloat(maxX)) * chartWidth
        return TooltipInfo(
            day: bestDayIndex,
            userRate: userPt.retentionRate,
            stdRate: stdPt.retentionRate,
            alertThreshold: data.alertThreshold,
            targetX: targetX,
            chartTop: chartTop,
            chartLeft: chartLeft,
            chartRight: chartRight
        )
    }

    private func clampedTooltipX(tip: TooltipInfo) -> CGFloat {
        var boxLeft = tip.targetX - tooltipSize.width / 2
        if boxLeft < tip.chartLeft { boxLeft = tip.chartLeft }
        if tooltipSize.width > 0 && boxLeft + tooltipSize.width > tip.chartRight {
            boxLeft = tip.chartRight - tooltipSize.width
        }
        return boxLeft
    }

    private func clampedTooltipY(tip: TooltipInfo) -> CGFloat {
        var boxTop = tip.chartTop - tooltipSize.height - 8
        if boxTop < 0 {
            boxTop = tip.chartTop + 12
        }
        return boxTop
    }

    private func tooltipView(tip: TooltipInfo) -> some View {
        let titleColor = isDark ? CurveNeutralPalette.gray50 : CurveNeutralPalette.gray900
        let bodyColor = isDark ? CurveNeutralPalette.gray300 : CurveNeutralPalette.gray700

        return VStack(alignment: .leading, spacing: 4) {
            Text("第 \(tip.day) 天")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(titleColor)

            HStack(spacing: 6) {
                Circle()
                    .fill(userLineColor)
                    .frame(width: 7, height: 7)
                Text("\(data.activeStage.label)留存: \(Int(tip.userRate * 100))%")
                    .font(.system(size: 11))
                    .foregroundStyle(bodyColor)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(standardLineColor)
                    .frame(width: 7, height: 7)
                Text("标准参考: \(Int(tip.stdRate * 100))%")
                    .font(.system(size: 11))
                    .foregroundStyle(bodyColor)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(alertLineColor)
                    .frame(width: 7, height: 7)
                Text("动态警戒: \(Int(tip.alertThreshold * 100))%")
                    .font(.system(size: 11))
                    .foregroundStyle(bodyColor)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(isDark ? 0.2 : 0.6), lineWidth: 1)
        )
    }
}

// MARK: - 支持帧插值动画的 Canvas 绘图视图
private struct ForgettingCurveCanvas: View, Animatable {
    let data: ForgettingCurveData
    let isDark: Bool
    let maxDayIndex: Int
    let chartLeft: CGFloat
    let chartRight: CGFloat
    let chartTop: CGFloat
    let chartBottom: CGFloat
    let chartWidth: CGFloat
    let chartHeight: CGFloat
    let maxX: Int
    let activeTooltip: TooltipInfo?
    var progress: CGFloat
    var threshold: Double

    var animatableData: AnimatablePair<CGFloat, Double> {
        get { AnimatablePair(progress, threshold) }
        set {
            progress = newValue.first
            threshold = newValue.second
        }
    }

    private var gridColor: Color {
        isDark ? CurveNeutralPalette.gray700.opacity(0.4) : CurveNeutralPalette.gray200
    }
    private var axisLabelColor: Color {
        isDark ? CurveNeutralPalette.gray400 : CurveNeutralPalette.gray500
    }
    private var standardLineColor: Color { CurveStage.mature.themeColor }
    private var userLineColor: Color { data.activeStage.themeColor }
    private var alertLineColor: Color { ForgettingCurveData.alertGoldColor }

    var body: some View {
        Canvas { context, _ in
            // 1. 背景网格线与 Y 轴百分比标签
            let ySteps = 10
            for i in 0...ySteps {
                let yRatio = CGFloat(i) / CGFloat(ySteps)
                let y = chartBottom - yRatio * chartHeight

                var gridPath = Path()
                gridPath.move(to: CGPoint(x: chartLeft, y: y))
                gridPath.addLine(to: CGPoint(x: chartRight, y: y))
                context.stroke(gridPath, with: .color(gridColor), lineWidth: 0.5)

                let label = Text("\(i * 10)%")
                    .font(.system(size: 10))
                    .foregroundStyle(axisLabelColor)
                context.draw(
                    label,
                    at: CGPoint(x: chartLeft - 4, y: y),
                    anchor: .trailing
                )
            }

            // 2. X 轴网格线与居中对齐日期标签
            let xLabelStep: Int = {
                if maxDayIndex <= 7 { return 1 }
                if maxDayIndex <= 30 { return 5 }
                if maxDayIndex <= 90 { return 15 }
                return 60
            }()

            for dayValue in stride(from: 0, through: maxDayIndex, by: xLabelStep) {
                let xRatio = CGFloat(dayValue) / CGFloat(maxX)
                let x = chartLeft + xRatio * chartWidth

                var vPath = Path()
                vPath.move(to: CGPoint(x: x, y: chartTop))
                vPath.addLine(to: CGPoint(x: x, y: chartBottom))
                context.stroke(vPath, with: .color(gridColor), lineWidth: 0.5)

                let dayLabelText = formatDayLabel(dayIndex: dayValue, maxDays: maxDayIndex)
                let lines = dayLabelText.split(separator: "\n", omittingEmptySubsequences: false)
                var currentY = chartBottom + 4
                for line in lines {
                    let lineText = Text(String(line))
                        .font(.system(size: 10))
                        .foregroundStyle(axisLabelColor)
                    let resolvedLine = context.resolve(lineText)
                    let lineSize = resolvedLine.measure(in: CGSize(width: 80, height: 40))
                    context.draw(
                        resolvedLine,
                        at: CGPoint(x: x, y: currentY),
                        anchor: .top
                    )
                    currentY += lineSize.height
                }
            }

            // 3. 三元自适应记忆警戒线
            let yThresholdRatio = CGFloat(min(max(threshold, 0), 1))
            let yThreshold = chartBottom - yThresholdRatio * chartHeight
            var alertPath = Path()
            alertPath.move(to: CGPoint(x: chartLeft, y: yThreshold))
            alertPath.addLine(to: CGPoint(x: chartRight, y: yThreshold))
            context.stroke(
                alertPath,
                with: .color(alertLineColor.opacity(0.75)),
                style: StrokeStyle(lineWidth: 1, dash: [8, 6])
            )

            let thresholdPercent = Int((threshold * 100).rounded())
            let thresholdLabel = Text("\(thresholdPercent)% 警戒线")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(alertLineColor.opacity(0.9))
            context.draw(
                thresholdLabel,
                at: CGPoint(x: chartRight - 4, y: yThreshold - 2),
                anchor: .bottomTrailing
            )

            // 4. 标准遗忘曲线（虚线）
            drawCurveLine(
                in: &context,
                points: data.standardCurve,
                color: standardLineColor,
                lineWidth: 2,
                drawDots: false,
                dotRadius: 0,
                dash: [15, 15],
                fillGradient: false
            )

            // 5. 用户实际曲线（实线 + 渐变填充）
            let showUserDots = maxDayIndex <= 7
            drawCurveLine(
                in: &context,
                points: data.userCurve,
                color: userLineColor,
                lineWidth: 3,
                drawDots: showUserDots,
                dotRadius: 4,
                dash: nil,
                fillGradient: true
            )

            // 6. 手势反馈 Crosshair 与焦点圆圈
            if let tip = activeTooltip {
                let targetX = tip.targetX
                let userY = chartBottom - CGFloat(min(max(tip.userRate, 0), 1)) * chartHeight * progress
                let stdY = chartBottom - CGFloat(min(max(tip.stdRate, 0), 1)) * chartHeight * progress

                var crossPath = Path()
                crossPath.move(to: CGPoint(x: targetX, y: chartTop))
                crossPath.addLine(to: CGPoint(x: targetX, y: chartBottom))
                context.stroke(
                    crossPath,
                    with: .color(axisLabelColor.opacity(0.5)),
                    style: StrokeStyle(lineWidth: 1, dash: [10, 10])
                )

                drawFocusDot(in: &context, center: CGPoint(x: targetX, y: userY), color: userLineColor, radius: 4)
                drawFocusDot(in: &context, center: CGPoint(x: targetX, y: stdY), color: standardLineColor, radius: 4)
            }
        }
    }

    private func drawCurveLine(
        in context: inout GraphicsContext,
        points: [CurvePoint],
        color: Color,
        lineWidth: CGFloat,
        drawDots: Bool,
        dotRadius: CGFloat,
        dash: [CGFloat]?,
        fillGradient: Bool
    ) {
        guard points.count >= 2 else { return }

        let canvasPoints: [CGPoint] = points.map { point in
            let xRatio = CGFloat(point.dayIndex) / CGFloat(maxX)
            let yRatio = CGFloat(min(max(point.retentionRate, 0), 1)) * progress
            return CGPoint(
                x: chartLeft + xRatio * chartWidth,
                y: chartBottom - yRatio * chartHeight
            )
        }

        var path = Path()
        for (index, pt) in canvasPoints.enumerated() {
            if index == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }

        if fillGradient, let first = canvasPoints.first, let last = canvasPoints.last {
            var fillPath = path
            fillPath.addLine(to: CGPoint(x: last.x, y: chartBottom))
            fillPath.addLine(to: CGPoint(x: first.x, y: chartBottom))
            fillPath.closeSubpath()

            context.fill(
                fillPath,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.25), color.opacity(0)]),
                    startPoint: CGPoint(x: 0, y: chartTop),
                    endPoint: CGPoint(x: 0, y: chartBottom)
                )
            )
        }

        let style = StrokeStyle(
            lineWidth: lineWidth,
            lineCap: .round,
            lineJoin: .round,
            dash: dash ?? []
        )
        context.stroke(path, with: .color(color), style: style)

        if drawDots {
            for pt in canvasPoints {
                let rect = CGRect(
                    x: pt.x - dotRadius,
                    y: pt.y - dotRadius,
                    width: dotRadius * 2,
                    height: dotRadius * 2
                )
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }
        }
    }

    private func drawFocusDot(in context: inout GraphicsContext, center: CGPoint, color: Color, radius: CGFloat) {
        let outerR = radius * 1.5
        let innerR = radius * 0.8
        let outerRect = CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)
        let innerRect = CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)
        context.fill(Path(ellipseIn: outerRect), with: .color(color))
        context.fill(Path(ellipseIn: innerRect), with: .color(.white))
    }

    private func formatDayLabel(dayIndex: Int, maxDays: Int) -> String {
        if maxDays <= 7 {
            switch dayIndex {
            case 0: return "今\n天"
            case 1: return "明\n天"
            case 2: return "后\n天"
            default: return "\(dayIndex)\n天\n后"
            }
        } else {
            return "\(dayIndex)天"
        }
    }
}
