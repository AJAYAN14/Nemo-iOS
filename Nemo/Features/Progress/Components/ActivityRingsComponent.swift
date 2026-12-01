import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 大三环画布（支持超圈 Lap 投影、合环高亮微闪、多环联动高亮）
public struct ActivityRingsCanvas: View {
    public let rings: [ActivityRingItemData]
    public let animProgress: [Double]
    public let highlightedIndex: Int?
    public let flashIndex: Int?

    public init(
        rings: [ActivityRingItemData],
        animProgress: [Double],
        highlightedIndex: Int?,
        flashIndex: Int?
    ) {
        self.rings = rings
        self.animProgress = animProgress
        self.highlightedIndex = highlightedIndex
        self.flashIndex = flashIndex
    }

    public var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let center = CGPoint(x: w / 2.0, y: h / 2.0)
            let minDim = min(w, h)

            let strokeWidth = minDim * 0.105
            let radii = [
                minDim * 0.427,
                minDim * 0.311,
                minDim * 0.195
            ]

            for index in rings.indices where index < radii.count {
                let ring = rings[index]
                let radius = radii[index]
                let progress = index < animProgress.count ? animProgress[index] : 0.0

                let isDimmed = highlightedIndex != nil && highlightedIndex != index
                let ringAlpha = isDimmed ? 0.22 : 1.0

                // 1. 底环轨道
                var trackPath = Path()
                trackPath.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .degrees(0),
                    endAngle: .degrees(360),
                    clockwise: false
                )
                context.stroke(
                    trackPath,
                    with: .color(ring.color.opacity(0.20 * ringAlpha)),
                    lineWidth: strokeWidth
                )

                // 2. 第一圈（0 ~ 1.0）
                let firstLap = min(max(progress, 0.0), 1.0)
                if firstLap > 0.002 {
                    let fadeAlpha = firstLap < 0.05 ? (firstLap / 0.05) : 1.0
                    let effectiveAlpha = ringAlpha * fadeAlpha

                    var arcPath = Path()
                    arcPath.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + firstLap * 360.0),
                        clockwise: false
                    )

                    if flashIndex == index {
                        context.stroke(
                            arcPath,
                            with: .color(ring.color.opacity(0.35 * effectiveAlpha)),
                            style: StrokeStyle(lineWidth: strokeWidth * 1.35, lineCap: .round)
                        )
                    }

                    context.stroke(
                        arcPath,
                        with: .color(ring.color.opacity(effectiveAlpha)),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                    )
                }

                // 3. 第二圈（超圈 Lap > 1.0）
                if progress > 1.002 {
                    let secondLap = min(max(progress - 1.0, 0.0), 1.0)
                    if secondLap > 0.002 {
                        let fadeAlpha2 = secondLap < 0.05 ? (secondLap / 0.05) : 1.0
                        var secondArcPath = Path()
                        secondArcPath.addArc(
                            center: center,
                            radius: radius,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + secondLap * 360.0),
                            clockwise: false
                        )
                        context.stroke(
                            secondArcPath,
                            with: .color(ring.color.opacity(ringAlpha * fadeAlpha2)),
                            style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                        )
                    }

                    // 4. 超圈端点圆帽与投影
                    if progress > 1.02 {
                        let angleRad = (-90.0 + min(progress, 2.0) * 360.0) * .pi / 180.0
                        let capCenter = CGPoint(
                            x: center.x + radius * cos(angleRad),
                            y: center.y + radius * sin(angleRad)
                        )

                        let shadowRadius = (strokeWidth / 2.0) + 2.5
                        let shadowRect = CGRect(
                            x: capCenter.x - shadowRadius,
                            y: capCenter.y - shadowRadius,
                            width: shadowRadius * 2.0,
                            height: shadowRadius * 2.0
                        )
                        context.fill(
                            Path(ellipseIn: shadowRect),
                            with: .color(Color.black.opacity(0.40 * ringAlpha))
                        )

                        let capRadius = strokeWidth / 2.0
                        let capRect = CGRect(
                            x: capCenter.x - capRadius,
                            y: capCenter.y - capRadius,
                            width: capRadius * 2.0,
                            height: capRadius * 2.0
                        )
                        context.fill(
                            Path(ellipseIn: capRect),
                            with: .color(ring.color.opacity(ringAlpha))
                        )
                    }
                }
            }
        }
    }
}

/// 微型三环（用于周选择器胶囊和月历网格小单元格）
public struct MiniActivityRings: View {
    public let progresses: [Double]

    public init(progresses: [Double]) {
        self.progresses = progresses
    }

    public var body: some View {
        Canvas { context, size in
            let minDim = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
            let strokeWidth = minDim * 0.115

            let radii = [
                minDim * 0.43,
                minDim * 0.30,
                minDim * 0.17
            ]
            let colors = [
                ActivityRingColors.movePink,
                ActivityRingColors.exerciseGreen,
                ActivityRingColors.standCyan
            ]

            for index in 0..<3 {
                let radius = radii[index]
                let color = colors[index]
                let rawProgress = index < progresses.count ? progresses[index] : 0.0
                let progress = min(max(rawProgress, 0.0), 1.0)

                var trackPath = Path()
                trackPath.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .degrees(0),
                    endAngle: .degrees(360),
                    clockwise: false
                )
                context.stroke(
                    trackPath,
                    with: .color(color.opacity(0.22)),
                    lineWidth: strokeWidth
                )

                if progress > 0.005 {
                    let fadeAlpha = progress < 0.06 ? (progress / 0.06) : 1.0
                    var arcPath = Path()
                    arcPath.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + progress * 360.0),
                        clockwise: false
                    )
                    context.stroke(
                        arcPath,
                        with: .color(color.opacity(fadeAlpha)),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                    )
                }
            }
        }
    }
}

/// 右侧指标项按钮组件（可点击聚焦高亮对应环）
public struct ActivityRingItemRow: View {
    public let item: ActivityRingItemData
    public let animatedActual: Int
    public let isHighlighted: Bool
    public let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    public init(
        item: ActivityRingItemData,
        animatedActual: Int,
        isHighlighted: Bool,
        onTap: @escaping () -> Void
    ) {
        self.item = item
        self.animatedActual = animatedActual
        self.isHighlighted = isHighlighted
        self.onTap = onTap
    }

    public var body: some View {
        let highlightBg = colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.nemoGroupedBackground

        Button {
            performSelectionHaptic()
            onTap()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 8, height: 8)

                    Text(item.label)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(animatedActual)")
                        .font(.system(.title3, design: .rounded, weight: .black))
                        .monospacedDigit()
                        .foregroundStyle(item.color)

                    Text("/ \(item.goal)\(item.unit)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(isHighlighted ? highlightBg : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// 周模式 7 天胶囊选择器（带微型三环）
public struct ActivityWeekPicker: View {
    public let daysData: [DayRingSummary]
    public let selectedEpochDay: Int
    public let onSelectDay: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme

    public init(
        daysData: [DayRingSummary],
        selectedEpochDay: Int,
        onSelectDay: @escaping (Int) -> Void
    ) {
        self.daysData = daysData
        self.selectedEpochDay = selectedEpochDay
        self.onSelectDay = onSelectDay
    }

    public var body: some View {
        let containerBg = colorScheme == .dark
            ? Color.white.opacity(0.06)
            : Color.nemoGroupedBackground
        let activeBg = colorScheme == .dark
            ? Color.nemoTertiaryGroupedBackground
            : Color.white

        HStack(spacing: 2) {
            ForEach(daysData) { day in
                let isSelected = day.epochDay == selectedEpochDay

                Button {
                    performSelectionHaptic()
                    onSelectDay(day.epochDay)
                } label: {
                    VStack(spacing: 3) {
                        MiniActivityRings(progresses: day.progresses)
                            .frame(width: 28, height: 28)

                        Text(day.label)
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .padding(.horizontal, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(isSelected ? activeBg : Color.clear)
                            .shadow(
                                color: isSelected && colorScheme == .light ? Color.black.opacity(0.06) : Color.clear,
                                radius: 4,
                                x: 0,
                                y: 2
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(containerBg)
        )
    }
}

/// 月模式 7 列微型三环月历网格
public struct ActivityMonthGrid: View {
    public let displayedMonth: CalendarMonthIdentifier
    public let selectedEpochDay: Int
    public let todayEpochDay: Int
    public let recordsMap: [Int: StudyDailyRecord]
    public let forecastMap: [Int: LearningCalendarForecast]
    public let todayStats: LearningCalendarTodayStats?
    public let onPrevMonth: () -> Void
    public let onNextMonth: () -> Void
    public let onSelectEpochDay: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let weekDayLabels = ["一", "二", "三", "四", "五", "六", "日"]

    public init(
        displayedMonth: CalendarMonthIdentifier,
        selectedEpochDay: Int,
        todayEpochDay: Int,
        recordsMap: [Int: StudyDailyRecord],
        forecastMap: [Int: LearningCalendarForecast],
        todayStats: LearningCalendarTodayStats?,
        onPrevMonth: @escaping () -> Void,
        onNextMonth: @escaping () -> Void,
        onSelectEpochDay: @escaping (Int) -> Void
    ) {
        self.displayedMonth = displayedMonth
        self.selectedEpochDay = selectedEpochDay
        self.todayEpochDay = todayEpochDay
        self.recordsMap = recordsMap
        self.forecastMap = forecastMap
        self.todayStats = todayStats
        self.onPrevMonth = onPrevMonth
        self.onNextMonth = onNextMonth
        self.onSelectEpochDay = onSelectEpochDay
    }

    public var body: some View {
        let surfaceBg = colorScheme == .dark
            ? Color.white.opacity(0.05)
            : Color.nemoGroupedBackground
        let selectedCellBg = colorScheme == .dark
            ? Color.nemoTertiaryGroupedBackground
            : Color.white

        let firstDayEpoch = LearningCalendarDateHelper.epochDay(
            year: displayedMonth.year,
            month: displayedMonth.month,
            day: 1
        )
        let offset = LearningCalendarDateHelper.mondayBasedWeekdayIndex(fromEpochDay: firstDayEpoch)
        let daysInMonth = LearningCalendarDateHelper.daysInMonth(
            year: displayedMonth.year,
            month: displayedMonth.month
        )
        let totalSlots = offset + daysInMonth
        let rowCount = (totalSlots + 6) / 7

        VStack(spacing: 8) {
            // 月份切换控制栏
            HStack {
                Button {
                    performSelectionHaptic()
                    onPrevMonth()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("上一月")

                Spacer()

                Text("\(displayedMonth.year)年 \(displayedMonth.month)月")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(.primary)

                Spacer()

                Button {
                    performSelectionHaptic()
                    onNextMonth()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("下一月")
            }
            .padding(.horizontal, 4)

            // 月历网格卡片
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    ForEach(weekDayLabels, id: \.self) { label in
                        Text(label)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.bottom, 4)

                ForEach(0..<rowCount, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(0..<7, id: \.self) { col in
                            let cellIndex = row * 7 + col
                            let dayNumber = cellIndex - offset + 1

                            if dayNumber >= 1 && dayNumber <= daysInMonth {
                                let epochDay = firstDayEpoch + (dayNumber - 1)
                                let isSelected = epochDay == selectedEpochDay
                                let isToday = epochDay == todayEpochDay
                                let rings = calculateActivityRingsForDay(
                                    epochDay: epochDay,
                                    todayEpochDay: todayEpochDay,
                                    todayStats: todayStats,
                                    record: recordsMap[epochDay],
                                    forecast: forecastMap[epochDay]
                                )
                                let progresses = rings.map(\.progress)

                                let cellBg: Color = {
                                    if isSelected { return selectedCellBg }
                                    if isToday { return Color.accentColor.opacity(0.08) }
                                    return .clear
                                }()

                                let textColor: Color = {
                                    if isSelected || isToday { return Color.accentColor }
                                    return Color.secondary
                                }()

                                Button {
                                    performSelectionHaptic()
                                    onSelectEpochDay(epochDay)
                                } label: {
                                    VStack(spacing: 2) {
                                        MiniActivityRings(progresses: progresses)
                                            .frame(width: 24, height: 24)

                                        Text("\(dayNumber)")
                                            .font(.system(size: 11, weight: (isSelected || isToday) ? .black : .bold))
                                            .foregroundStyle(textColor)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .padding(.horizontal, 1)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(cellBg)
                                            .shadow(
                                                color: isSelected && colorScheme == .light ? Color.black.opacity(0.06) : Color.clear,
                                                radius: 4,
                                                x: 0,
                                                y: 2
                                            )
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                            }
                        }
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(surfaceBg)
            )
        }
    }
}

/// 核心活动三环卡片（包含大三环、指标高亮联动、周/月选择器与周期合环天数总结）
public struct ActivityRingsCard: View {
    public let isMonthMode: Bool
    public let selectedEpochDay: Int
    public let todayEpochDay: Int
    public let todayStats: LearningCalendarTodayStats?
    public let recordsMap: [Int: StudyDailyRecord]
    public let forecastMap: [Int: LearningCalendarForecast]
    public let onSelectEpochDay: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var highlightedIndex: Int? = nil
    @State private var flashIndex: Int? = nil
    @State private var displayedMonth: CalendarMonthIdentifier
    @State private var animP0: Double = 0
    @State private var animP1: Double = 0
    @State private var animP2: Double = 0
    @State private var flashResetTask: Task<Void, Never>? = nil

    private let weekDayLabels = ["一", "二", "三", "四", "五", "六", "日"]

    public init(
        isMonthMode: Bool,
        selectedEpochDay: Int,
        todayEpochDay: Int,
        todayStats: LearningCalendarTodayStats?,
        recordsMap: [Int: StudyDailyRecord],
        forecastMap: [Int: LearningCalendarForecast],
        onSelectEpochDay: @escaping (Int) -> Void
    ) {
        self.isMonthMode = isMonthMode
        self.selectedEpochDay = selectedEpochDay
        self.todayEpochDay = todayEpochDay
        self.todayStats = todayStats
        self.recordsMap = recordsMap
        self.forecastMap = forecastMap
        self.onSelectEpochDay = onSelectEpochDay
        _displayedMonth = State(
            initialValue: LearningCalendarDateHelper.monthIdentifier(fromEpochDay: selectedEpochDay)
        )
    }

    private var currentRings: [ActivityRingItemData] {
        calculateActivityRingsForDay(
            epochDay: selectedEpochDay,
            todayEpochDay: todayEpochDay,
            todayStats: todayStats,
            record: recordsMap[selectedEpochDay],
            forecast: forecastMap[selectedEpochDay]
        )
    }

    private var weekDays: [DayRingSummary] {
        let mondayOffset = LearningCalendarDateHelper.mondayBasedWeekdayIndex(fromEpochDay: todayEpochDay)
        let weekStart = todayEpochDay - mondayOffset

        return (0..<7).map { index in
            let epoch = weekStart + index
            let ymd = LearningCalendarDateHelper.yearMonthDay(fromEpochDay: epoch)
            let rings = calculateActivityRingsForDay(
                epochDay: epoch,
                todayEpochDay: todayEpochDay,
                todayStats: todayStats,
                record: recordsMap[epoch],
                forecast: forecastMap[epoch]
            )
            return DayRingSummary(
                label: weekDayLabels[index],
                dayNumber: "\(ymd.day)",
                epochDay: epoch,
                progresses: rings.map(\.progress)
            )
        }
    }

    private var closedDaysCount: Int {
        if !isMonthMode {
            return weekDays.filter { $0.progresses.count == 3 && $0.progresses.allSatisfy { $0 >= 1.0 } }.count
        }
        let daysInMonth = LearningCalendarDateHelper.daysInMonth(
            year: displayedMonth.year,
            month: displayedMonth.month
        )
        let firstEpoch = LearningCalendarDateHelper.epochDay(
            year: displayedMonth.year,
            month: displayedMonth.month,
            day: 1
        )
        var count = 0
        for offset in 0..<daysInMonth {
            let epoch = firstEpoch + offset
            let rings = calculateActivityRingsForDay(
                epochDay: epoch,
                todayEpochDay: todayEpochDay,
                todayStats: todayStats,
                record: recordsMap[epoch],
                forecast: forecastMap[epoch]
            )
            if rings.allSatisfy({ $0.progress >= 1.0 }) {
                count += 1
            }
        }
        return count
    }

    private var selectedDateText: String {
        let ymd = LearningCalendarDateHelper.yearMonthDay(fromEpochDay: selectedEpochDay)
        if selectedEpochDay == todayEpochDay {
            return "今天 · \(ymd.month)月\(ymd.day)日"
        }
        return "\(ymd.month)月\(ymd.day)日"
    }

    private var ringAnimationKey: String {
        let p = currentRings.map { String(format: "%.4f", $0.progress) }.joined(separator: ",")
        return "\(selectedEpochDay)|\(p)"
    }

    public var body: some View {
        NemoCard(cornerRadius: 24, padding: 20) {
            VStack(alignment: .leading, spacing: 0) {
                // 顶部标题与所选日期
                HStack {
                    Text("活动进度")
                        .font(.title3.weight(.black))
                        .foregroundStyle(.primary)

                    Spacer()

                    Text(selectedDateText)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }

                Spacer().frame(height: 18)

                // 上半部分：左侧大三环 + 右侧 3 项指标（120Hz Animatable 同步插值）
                ActivityRingsAnimatedBody(
                    p0: animP0,
                    p1: animP1,
                    p2: animP2,
                    rings: currentRings,
                    highlightedIndex: highlightedIndex,
                    flashIndex: flashIndex,
                    onToggleHighlight: { index in
                        highlightedIndex = (highlightedIndex == index) ? nil : index
                    }
                )

                Spacer().frame(height: 20)

                // 下半部分：周视图 7 天胶囊 或 月视图微型三环网格
                Group {
                    if !isMonthMode {
                        ActivityWeekPicker(
                            daysData: weekDays,
                            selectedEpochDay: selectedEpochDay,
                            onSelectDay: onSelectEpochDay
                        )
                        .transition(.opacity)
                    } else {
                        ActivityMonthGrid(
                            displayedMonth: displayedMonth,
                            selectedEpochDay: selectedEpochDay,
                            todayEpochDay: todayEpochDay,
                            recordsMap: recordsMap,
                            forecastMap: forecastMap,
                            todayStats: todayStats,
                            onPrevMonth: {
                                displayedMonth = displayedMonth.addingMonths(-1)
                            },
                            onNextMonth: {
                                displayedMonth = displayedMonth.addingMonths(1)
                            },
                            onSelectEpochDay: onSelectEpochDay
                        )
                        .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: isMonthMode)

                Spacer().frame(height: 14)

                // 底部总结信息
                Text("\(isMonthMode ? "本月" : "本周")三环全合上天数：\(closedDaysCount) 天")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .contentTransition(.numericText())
                    .animation(.easeInOut(duration: 0.2), value: isMonthMode)
            }
        }
        .onChange(of: selectedEpochDay) { _, newEpochDay in
            displayedMonth = LearningCalendarDateHelper.monthIdentifier(fromEpochDay: newEpochDay)
        }
        .task(id: ringAnimationKey) {
            await animateRingsToCurrentTargets()
        }
    }

    private func animateRingsToCurrentTargets() async {
        let rings = currentRings
        guard rings.count == 3 else { return }
        let target0 = rings[0].progress
        let target1 = rings[1].progress
        let target2 = rings[2].progress

        flashResetTask?.cancel()

        if reduceMotion {
            flashIndex = nil
            animP0 = target0
            animP1 = target1
            animP2 = target2
            return
        }

        let triggeredFlash: Int? = {
            if animP0 < 1.0 && target0 >= 1.0 { return 0 }
            if animP1 < 1.0 && target1 >= 1.0 { return 1 }
            if animP2 < 1.0 && target2 >= 1.0 { return 2 }
            return nil
        }()

        if let triggeredFlash {
            flashIndex = triggeredFlash
            flashResetTask = Task {
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                flashIndex = nil
            }
        } else {
            flashIndex = nil
        }

        let curve = Animation.timingCurve(0.2, 0.8, 0.2, 1.0, duration: 1.1)
        withAnimation(curve) {
            animP0 = target0
        }
        withAnimation(curve.delay(0.11)) {
            animP1 = target1
        }
        withAnimation(curve.delay(0.22)) {
            animP2 = target2
        }
    }
}

/// 同步驱动大三环弧度与右侧数值滚动的 Animatable 视图
private struct ActivityRingsAnimatedBody: View, Animatable {
    var p0: Double
    var p1: Double
    var p2: Double
    let rings: [ActivityRingItemData]
    let highlightedIndex: Int?
    let flashIndex: Int?
    let onToggleHighlight: (Int) -> Void

    nonisolated var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(p0, AnimatablePair(p1, p2)) }
        set {
            p0 = newValue.first
            p1 = newValue.second.first
            p2 = newValue.second.second
        }
    }

    var body: some View {
        let progressList = [p0, p1, p2]

        HStack(spacing: 14) {
            ActivityRingsCanvas(
                rings: rings,
                animProgress: progressList,
                highlightedIndex: highlightedIndex,
                flashIndex: flashIndex
            )
            .frame(width: 172, height: 172)
            .padding(4)

            VStack(spacing: 4) {
                ForEach(Array(rings.enumerated()), id: \.element.id) { index, ringItem in
                    let animatedActual = Int(progressList[index] * Double(ringItem.goal))
                    ActivityRingItemRow(
                        item: ringItem,
                        animatedActual: animatedActual,
                        isHighlighted: highlightedIndex == index,
                        onTap: {
                            onToggleHighlight(index)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.leading, 2)
        }
    }
}

private func performSelectionHaptic() {
    #if canImport(UIKit)
    let generator = UISelectionFeedbackGenerator()
    generator.selectionChanged()
    #endif
}
