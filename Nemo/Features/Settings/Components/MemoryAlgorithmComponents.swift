import SwiftUI

// MARK: - 自适应流式布局（用于阶梯时间胶囊自动换行）

struct NemoFlowLayout: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }

        return CGSize(width: proposal.width ?? currentX, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - 模块 1：记忆动力沙盘卡片

struct MemorySimulationHudCard: View {
    let targetRetention: Double
    var accentColor: Color = .purple

    private var halfLifeText: String {
        let days = MemoryAlgorithmConfig.estimatedHalfLifeDays(targetRetention: targetRetention)
        return String(format: "%.1f", days)
    }

    private var burdenInfo: (title: String, color: Color) {
        if targetRetention < 0.82 {
            return ("清爽微负荷", .cyan)
        } else if targetRetention <= 0.91 {
            return ("黄金平衡态", .purple)
        } else {
            return ("极客高密度", .orange)
        }
    }

    var body: some View {
        NemoCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(accentColor.opacity(0.14))
                            .frame(width: 36, height: 36)
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(accentColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("记忆动力沙盘")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("FSRS 遗忘曲面与复习负荷实时映射")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(burdenInfo.title)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(burdenInfo.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(burdenInfo.color.opacity(0.12))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(burdenInfo.color.opacity(0.3), lineWidth: 1)
                        )
                }

                ZStack(alignment: .bottomTrailing) {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                        let phase = timeline.date.timeIntervalSinceReferenceDate * 1.6
                        Canvas { context, size in
                            let width = size.width
                            let height = size.height
                            let retentionRatio = min(max((targetRetention - 0.70) / 0.29, 0.0), 1.0)

                            // 1. 底部负荷蓄水池波浪
                            let waterLevel = height * (0.85 - retentionRatio * 0.45)
                            var wavePath = Path()
                            wavePath.move(to: CGPoint(x: 0, y: height))
                            wavePath.addLine(to: CGPoint(x: 0, y: waterLevel))
                            var x: CGFloat = 0
                            while x <= width {
                                let angle = Double(x / max(width, 1)) * 3.0 * .pi + phase
                                let y = waterLevel + CGFloat(sin(angle) * 5.5)
                                wavePath.addLine(to: CGPoint(x: x, y: y))
                                x += 8
                            }
                            wavePath.addLine(to: CGPoint(x: width, y: height))
                            wavePath.closeSubpath()

                            context.fill(
                                wavePath,
                                with: .linearGradient(
                                    Gradient(colors: [
                                        burdenInfo.color.opacity(0.24),
                                        burdenInfo.color.opacity(0.04)
                                    ]),
                                    startPoint: CGPoint(x: 0, y: waterLevel),
                                    endPoint: CGPoint(x: 0, y: height)
                                )
                            )

                            // 2. 期望保留率水平参考线
                            let targetY = height * 0.45
                            var refLine = Path()
                            refLine.move(to: CGPoint(x: 0, y: targetY))
                            refLine.addLine(to: CGPoint(x: width, y: targetY))
                            context.stroke(
                                refLine,
                                with: .color(accentColor.opacity(0.32)),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                            )

                            // 3. FSRS 衰减曲线及渐变填充
                            let decayFactor = min(max(1.05 - targetRetention, 0.06), 0.40)
                            var curvePath = Path()
                            curvePath.move(to: CGPoint(x: 0, y: height * 0.16))
                            let steps = 40
                            for i in 1...steps {
                                let ratio = Double(i) / Double(steps)
                                let px = CGFloat(ratio) * width
                                let t = ratio * 4.0
                                let py = (height * 0.16) + (height * 0.72) * CGFloat(1.0 - exp(-t * decayFactor))
                                curvePath.addLine(to: CGPoint(x: px, y: py))
                            }

                            var glowPath = curvePath
                            glowPath.addLine(to: CGPoint(x: width, y: height))
                            glowPath.addLine(to: CGPoint(x: 0, y: height))
                            glowPath.closeSubpath()

                            context.fill(
                                glowPath,
                                with: .linearGradient(
                                    Gradient(colors: [
                                        accentColor.opacity(0.18),
                                        accentColor.opacity(0.0)
                                    ]),
                                    startPoint: CGPoint(x: 0, y: 0),
                                    endPoint: CGPoint(x: 0, y: height)
                                )
                            )

                            context.stroke(
                                curvePath,
                                with: .color(accentColor),
                                style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
                            )
                        }
                    }
                    .frame(height: 112)
                    .background(Color.nemoTertiaryGroupedBackground.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("参考记忆半衰期")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("≈ \(halfLifeText) 天")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                    }
                    .padding(12)
                }
            }
        }
    }
}

// MARK: - 模块 2：目标保留率精密标尺卡片

struct RetentionRulerCard: View {
    @Binding var targetRetention: Double
    var accentColor: Color = .purple

    @State private var dragStartRetention: Double? = nil
    @State private var hapticStepTrigger: Int = 0

    private let stepWidth: CGFloat = 11
    private let presets: [(Double, String)] = [
        (0.80, "80% 宽松"),
        (0.85, "85% 平衡"),
        (0.90, "90% 黄金"),
        (0.95, "95% 冲刺")
    ]

    private var percentageValue: Int {
        Int((targetRetention * 100).rounded())
    }

    var body: some View {
        NemoCard(cornerRadius: 20, padding: 18) {
            VStack(spacing: 18) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("目标保留率")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("滑动刻度微调 · 建议设定于 85% ~ 92%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Button {
                            adjustRetention(by: -0.01)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(accentColor)
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("减少 1%")

                        Text("\(percentageValue)%")
                            .font(.system(.title3, design: .rounded, weight: .black))
                            .foregroundStyle(accentColor)
                            .contentTransition(.numericText())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(accentColor.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(accentColor.opacity(0.32), lineWidth: 1)
                            )

                        Button {
                            adjustRetention(by: 0.01)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(accentColor)
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("增加 1%")
                    }
                }

                // 水平精密标尺
                GeometryReader { geo in
                    let width = geo.size.width
                    let height = geo.size.height
                    let centerX = width / 2

                    ZStack {
                        Canvas { context, size in
                            let centerY = size.height / 2
                            for i in 70...99 {
                                let tickVal = Double(i) / 100.0
                                let offsetSteps = (tickVal - targetRetention) * 100.0
                                let tickX = centerX + CGFloat(offsetSteps) * stepWidth
                                guard tickX >= -16 && tickX <= width + 16 else { continue }

                                let isMajor = (i % 5 == 0)
                                let isMagnet = (i == 85 || i == 90 || i == 95)
                                let tickHeight: CGFloat = isMajor ? 26 : 14
                                let tickLineWidth: CGFloat = isMajor ? 2 : 1

                                let tickColor: Color
                                if isMagnet {
                                    tickColor = accentColor.opacity(0.85)
                                } else if isMajor {
                                    tickColor = Color.primary.opacity(0.45)
                                } else {
                                    tickColor = Color.secondary.opacity(0.28)
                                }

                                var path = Path()
                                path.move(to: CGPoint(x: tickX, y: centerY - tickHeight / 2))
                                path.addLine(to: CGPoint(x: tickX, y: centerY + tickHeight / 2))
                                context.stroke(
                                    path,
                                    with: .color(tickColor),
                                    style: StrokeStyle(lineWidth: tickLineWidth, lineCap: .round)
                                )
                            }

                            // 中心卡尺指针
                            let indicatorHeight: CGFloat = 42
                            var indicator = Path()
                            indicator.move(to: CGPoint(x: centerX, y: centerY - indicatorHeight / 2))
                            indicator.addLine(to: CGPoint(x: centerX, y: centerY + indicatorHeight / 2))
                            context.stroke(
                                indicator,
                                with: .color(accentColor),
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                            )

                            let topDot = CGRect(x: centerX - 4, y: centerY - indicatorHeight / 2 - 4, width: 8, height: 8)
                            let bottomDot = CGRect(x: centerX - 4, y: centerY + indicatorHeight / 2 - 4, width: 8, height: 8)
                            context.fill(Path(ellipseIn: topDot), with: .color(accentColor))
                            context.fill(Path(ellipseIn: bottomDot), with: .color(accentColor))
                        }
                    }
                    .frame(width: width, height: height)
                    .background(Color.nemoTertiaryGroupedBackground.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                if dragStartRetention == nil {
                                    dragStartRetention = targetRetention
                                }
                                let startVal = dragStartRetention ?? targetRetention
                                let deltaRetention = -Double(value.translation.width) / (Double(stepWidth) * 100.0)
                                let next = min(max(startVal + deltaRetention, 0.70), 0.99)
                                let oldPercent = Int((targetRetention * 100).rounded())
                                targetRetention = next
                                let newPercent = Int((next * 100).rounded())
                                if oldPercent != newPercent {
                                    hapticStepTrigger += 1
                                }
                            }
                            .onEnded { _ in
                                dragStartRetention = nil
                                let magnets = [0.85, 0.90, 0.95]
                                for target in magnets where abs(targetRetention - target) < 0.008 {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                        targetRetention = target
                                    }
                                    break
                                }
                                let snapped = Double(Int((targetRetention * 100).rounded())) / 100.0
                                targetRetention = min(max(snapped, 0.70), 0.99)
                            }
                    )
                    .onTapGesture { location in
                        let stepOffset = Int(((location.x - centerX) / stepWidth).rounded())
                        if stepOffset != 0 {
                            adjustRetention(by: Double(stepOffset) * 0.01)
                        }
                    }
                }
                .frame(height: 66)
                .sensoryFeedback(.selection, trigger: hapticStepTrigger)

                HStack {
                    ForEach(presets, id: \.0) { value, label in
                        let isSelected = percentageValue == Int((value * 100).rounded())
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                targetRetention = value
                                hapticStepTrigger += 1
                            }
                        } label: {
                            Text(label)
                                .font(.caption2.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? accentColor : .secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(isSelected ? accentColor.opacity(0.12) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        if value != presets.last?.0 {
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    private func adjustRetention(by delta: Double) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            let next = Double(Int(((targetRetention + delta) * 100).rounded())) / 100.0
            targetRetention = min(max(next, 0.70), 0.99)
            hapticStepTrigger += 1
        }
    }
}

// MARK: - 模块 3 & 4：阶梯管道编辑器卡片

struct StepPipelineCard: View {
    let title: String
    let subtitle: String
    @Binding var stepsString: String
    let accentColor: Color

    @State private var editingIndex: Int? = nil
    @State private var isAddingStep: Bool = false

    private var stepsList: [Int] {
        MemoryAlgorithmConfig.parseSteps(stepsString)
    }

    var body: some View {
        NemoCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                NemoFlowLayout(spacing: 10) {
                    ForEach(Array(stepsList.enumerated()), id: \.offset) { index, minutes in
                        stepCapsule(minutes: minutes, index: index)
                    }

                    Button {
                        isAddingStep = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                            Text("增加阶梯")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background(accentColor.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 19, style: .continuous)
                                .strokeBorder(accentColor.opacity(0.28), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { editingIndex != nil },
            set: { if !$0 { editingIndex = nil } }
        )) {
            if let index = editingIndex, index < stepsList.count {
                AlgorithmNumberEditorSheet(
                    title: "调整复习阶段时长",
                    subtitle: "设定记忆间隔时长（1 ~ 1440 分钟）",
                    initialValue: stepsList[index],
                    range: 1...1440,
                    step: 1,
                    presets: [1, 5, 10, 15, 30, 60],
                    accentColor: accentColor,
                    valueFormatter: { MemoryAlgorithmConfig.formatStepDuration(minutes: $0) },
                    onConfirm: { newValue in
                        var updated = stepsList
                        updated[index] = newValue
                        stepsString = updated.map(String.init).joined(separator: " ")
                        editingIndex = nil
                    }
                )
            }
        }
        .sheet(isPresented: $isAddingStep) {
            let suggested = min((stepsList.last ?? 10) * 2, 1440)
            AlgorithmNumberEditorSheet(
                title: "新增复习阶段",
                subtitle: "设定记忆间隔时长（1 ~ 1440 分钟）",
                initialValue: suggested,
                range: 1...1440,
                step: 1,
                presets: [1, 5, 10, 15, 30, 60],
                accentColor: accentColor,
                valueFormatter: { MemoryAlgorithmConfig.formatStepDuration(minutes: $0) },
                onConfirm: { newValue in
                    var updated = stepsList
                    updated.append(newValue)
                    stepsString = updated.map(String.init).joined(separator: " ")
                    isAddingStep = false
                }
            )
        }
    }

    private func stepCapsule(minutes: Int, index: Int) -> some View {
        HStack(spacing: 8) {
            Button {
                editingIndex = index
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(accentColor.opacity(0.20))
                            .frame(width: 20, height: 20)
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(accentColor)
                    }

                    Text(MemoryAlgorithmConfig.formatStepDuration(minutes: minutes))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                }
            }
            .buttonStyle(.plain)

            if stepsList.count > 1 {
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        var updated = stepsList
                        updated.remove(at: index)
                        stepsString = updated.map(String.init).joined(separator: " ")
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除该阶段")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, stepsList.count > 1 ? 6 : 12)
        .frame(height: 38)
        .background(accentColor.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .strokeBorder(accentColor.opacity(0.28), lineWidth: 1)
        )
    }
}

// MARK: - 模块 5：积压排产与微会话控制卡片

struct BacklogControllerCard: View {
    @Binding var sessionBatchSize: Int
    @Binding var maxDailyReviews: Int
    @Binding var strategy: BacklogNewItemStrategy
    var accentColor: Color = .green

    @State private var showBatchEditor: Bool = false
    @State private var showReviewLimitEditor: Bool = false

    private let batchPresets = [10, 15, 20, 25, 30]
    private let reviewLimitPresets = [0, 40, 60, 80]

    var body: some View {
        NemoCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("积压排产与微会话")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("物理防滚雪球收敛，3~5 分钟微会话保底打卡")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // 1. 单组微会话容量
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("单组微会话容量")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(sessionBatchSize) 词 / 组")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accentColor)
                    }

                    Text("每组只排少量词汇，极速完成即点亮今日连续打卡")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        ForEach(batchPresets, id: \.self) { size in
                            optionChip(
                                title: "\(size)",
                                isSelected: sessionBatchSize == size,
                                accentColor: accentColor
                            ) {
                                sessionBatchSize = size
                            }
                        }

                        let isCustomBatch = !batchPresets.contains(sessionBatchSize)
                        optionChip(
                            title: isCustomBatch ? "\(sessionBatchSize)" : "自定义",
                            isSelected: isCustomBatch,
                            accentColor: accentColor
                        ) {
                            showBatchEditor = true
                        }
                    }
                }

                // 2. 每日复习上限
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("每日复习上限")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(maxDailyReviews == 0 ? "不设限制" : "\(maxDailyReviews) 词")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accentColor)
                    }

                    Text("设定单日复习最大安全负荷，超出部分由系统智能平滑后推")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        ForEach(reviewLimitPresets, id: \.self) { limit in
                            optionChip(
                                title: limit == 0 ? "不限" : "\(limit) 词",
                                isSelected: maxDailyReviews == limit,
                                accentColor: accentColor
                            ) {
                                maxDailyReviews = limit
                            }
                        }

                        let isCustomLimit = !reviewLimitPresets.contains(maxDailyReviews)
                        optionChip(
                            title: isCustomLimit ? "\(maxDailyReviews) 词" : "自定义",
                            isSelected: isCustomLimit,
                            accentColor: accentColor
                        ) {
                            showReviewLimitEditor = true
                        }
                    }
                }

                // 3. 积压期新词策略
                VStack(alignment: .leading, spacing: 8) {
                    Text("积压期新词策略")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("当待复习队列积压时，每日首组会话的新词投放策略")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        ForEach(BacklogNewItemStrategy.allCases) { item in
                            let selected = strategy == item
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    strategy = item
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.title)
                                        .font(.caption.weight(selected ? .bold : .semibold))
                                        .foregroundStyle(selected ? accentColor : .primary)
                                    Text(item.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(selected ? accentColor.opacity(0.12) : Color.nemoTertiaryGroupedBackground.opacity(0.55))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(selected ? accentColor.opacity(0.75) : Color.clear, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showBatchEditor) {
            AlgorithmNumberEditorSheet(
                title: "单组微会话容量",
                subtitle: "自定义每组排产词数，极速完成即点亮连续打卡",
                initialValue: sessionBatchSize,
                range: 5...100,
                step: 1,
                presets: [10, 15, 20, 25, 30, 50],
                accentColor: accentColor,
                valueFormatter: { "\($0) 词" },
                onConfirm: { newValue in
                    sessionBatchSize = newValue
                    showBatchEditor = false
                }
            )
        }
        .sheet(isPresented: $showReviewLimitEditor) {
            AlgorithmNumberEditorSheet(
                title: "每日复习上限",
                subtitle: "设定单日最大安全负荷（设为 0 表示不设限制）",
                initialValue: maxDailyReviews,
                range: 0...500,
                step: 5,
                presets: [0, 30, 50, 80, 100, 150],
                accentColor: accentColor,
                valueFormatter: { $0 == 0 ? "不限" : "\($0) 词" },
                onConfirm: { newValue in
                    maxDailyReviews = newValue
                    showReviewLimitEditor = false
                }
            )
        }
    }

    private func optionChip(
        title: String,
        isSelected: Bool,
        accentColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                action()
            }
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? accentColor : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(isSelected ? accentColor.opacity(0.16) : Color.nemoTertiaryGroupedBackground.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isSelected ? accentColor : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 模块 6：顽固卡片防爆哨兵卡片

struct LeechSentinelCard: View {
    @Binding var leechThreshold: Int
    @Binding var leechAction: LeechAction
    var accentColor: Color = .red

    @State private var hapticStepTrigger: Int = 0

    var body: some View {
        NemoCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("顽固卡片判定阈值")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("某张卡片累计遗忘此次数后自动触发防爆防护")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Button {
                            if leechThreshold > 1 {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    leechThreshold -= 1
                                    hapticStepTrigger += 1
                                }
                            }
                        } label: {
                            Image(systemName: "minus")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(.plain)
                        .disabled(leechThreshold <= 1)

                        Text("\(leechThreshold) 次")
                            .font(.system(.callout, design: .rounded, weight: .black))
                            .foregroundStyle(accentColor)
                            .contentTransition(.numericText())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.nemoSecondaryGroupedBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                        Button {
                            if leechThreshold < 12 {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    leechThreshold += 1
                                    hapticStepTrigger += 1
                                }
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(.plain)
                        .disabled(leechThreshold >= 12)
                    }
                    .padding(3)
                    .background(Color.nemoTertiaryGroupedBackground.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .sensoryFeedback(.selection, trigger: hapticStepTrigger)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("防爆触发后的处置策略")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)

                    ForEach(LeechAction.allCases) { action in
                        let selected = leechAction == action
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                leechAction = action
                                hapticStepTrigger += 1
                            }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(selected ? accentColor : Color.nemoTertiaryGroupedBackground)
                                        .frame(width: 24, height: 24)
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(action.title)
                                        .font(.subheadline.weight(selected ? .bold : .semibold))
                                        .foregroundStyle(.primary)
                                    Text(action.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()
                            }
                            .padding(14)
                            .background(selected ? accentColor.opacity(0.10) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(
                                        selected ? accentColor.opacity(0.45) : Color.secondary.opacity(0.18),
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - 模块 7：提前复习容差窗口卡片

struct EarlyReviewHorizonCard: View {
    @Binding var learnAheadMinutes: Int
    var accentColor: Color = .cyan

    private var sliderBinding: Binding<Double> {
        Binding(
            get: { Double(learnAheadMinutes) },
            set: { learnAheadMinutes = Int($0.rounded()) }
        )
    }

    var body: some View {
        NemoCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("提前复习容差窗口")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("卡片冷却剩余低于此时间时，允许提前温习")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("\(learnAheadMinutes) 分钟")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(accentColor.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(accentColor.opacity(0.3), lineWidth: 1)
                        )
                }

                Slider(value: sliderBinding, in: 0...60, step: 1) {
                    Text("提前复习容差窗口")
                } minimumValueLabel: {
                    Text("0")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } maximumValueLabel: {
                    Text("60")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .tint(accentColor)
            }
        }
    }
}

// MARK: - 底部悬浮应用操作岛

struct FloatingAlgorithmApplyIsland: View {
    let accentColor: Color
    let onApply: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(accentColor)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text("算法参数已更新")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                Text("点击应用以同步生效至引擎")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: onApply) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                    Text("立即应用")
                        .font(.subheadline.weight(.bold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .nemoPrimaryActionButtonStyle()
            .nemoCapsuleButtonBorderShape()
            .tint(accentColor)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .modifier(IslandGlassSurfaceModifier())
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }
}

private struct IslandGlassSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
        } else {
            content
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.12), radius: 12, y: 4)
        }
    }
}

// MARK: - 通用数值微调 Sheet（步长 / 微会话容量 / 复习上限共用）

struct AlgorithmNumberEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let subtitle: String
    let range: ClosedRange<Int>
    let step: Int
    let presets: [Int]
    let accentColor: Color
    let valueFormatter: (Int) -> String
    let onConfirm: (Int) -> Void

    @State private var currentValue: Int

    init(
        title: String,
        subtitle: String,
        initialValue: Int,
        range: ClosedRange<Int>,
        step: Int,
        presets: [Int],
        accentColor: Color,
        valueFormatter: @escaping (Int) -> String,
        onConfirm: @escaping (Int) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.range = range
        self.step = step
        self.presets = presets
        self.accentColor = accentColor
        self.valueFormatter = valueFormatter
        self.onConfirm = onConfirm
        _currentValue = State(initialValue: min(max(initialValue, range.lowerBound), range.upperBound))
    }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: { Double(currentValue) },
            set: { newVal in
                let stepped = Int((newVal / Double(step)).rounded()) * step
                currentValue = min(max(stepped, range.lowerBound), range.upperBound)
            }
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Text(valueFormatter(currentValue))
                        .font(.system(size: 38, weight: .black, design: .rounded))
                        .foregroundStyle(accentColor)
                        .contentTransition(.numericText())

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)

                HStack(spacing: 16) {
                    Button {
                        currentValue = max(currentValue - step, range.lowerBound)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(currentValue <= range.lowerBound)

                    Slider(
                        value: sliderBinding,
                        in: Double(range.lowerBound)...Double(range.upperBound),
                        step: Double(step)
                    )
                    .tint(accentColor)

                    Button {
                        currentValue = min(currentValue + step, range.upperBound)
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(currentValue >= range.upperBound)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("快捷预设")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(presets, id: \.self) { preset in
                            let selected = currentValue == preset
                            Button {
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                                    currentValue = preset
                                }
                            } label: {
                                Text(valueFormatter(preset))
                                    .font(.subheadline.weight(selected ? .bold : .medium))
                                    .foregroundStyle(selected ? accentColor : .primary)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(selected ? accentColor.opacity(0.14) : Color.nemoTertiaryGroupedBackground.opacity(0.6))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(selected ? accentColor : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer()

                Button {
                    onConfirm(currentValue)
                } label: {
                    Text("确认保存")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .nemoPrimaryActionButtonStyle()
                .nemoCapsuleButtonBorderShape()
                .tint(accentColor)
            }
            .padding(20)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
