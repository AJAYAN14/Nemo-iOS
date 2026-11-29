import SwiftUI

/// 学习会话完成结算战报视图
public struct LearningFinishedView: View {
    public let stats: LearningSessionStats
    public let isWordMode: Bool
    public let onFinish: () -> Void
    public let onRestart: () -> Void
    public let onStartBonus: ((Int, BonusStudyMode) -> Void)?

    @State private var displayedTotalCount: Int = 0
    @State private var displayedCombo: Int = 0
    @State private var barProgress: CGFloat = 0
    @State private var showBonusSheet: Bool = false
    @State private var showConfetti: Bool = false
    @State private var confettiStartTime: Date = Date()

    public init(
        stats: LearningSessionStats,
        isWordMode: Bool = true,
        onFinish: @escaping () -> Void,
        onRestart: @escaping () -> Void,
        onStartBonus: ((Int, BonusStudyMode) -> Void)? = nil
    ) {
        self.stats = stats
        self.isWordMode = isWordMode
        self.onFinish = onFinish
        self.onRestart = onRestart
        self.onStartBonus = onStartBonus
    }

    private var unitLabel: String {
        isWordMode ? "词" : "项"
    }

    private var scenarioTitle: String {
        switch stats.finishScenario {
        case .allCompleted:
            return "今日任务全部达成！"
        case .newGoalMetReviewPending:
            return isWordMode ? "今日新词目标达成！" : "今日新学语法达成！"
        case .microSessionCompleted:
            return "本组微会话完成！"
        case .empty:
            return isWordMode ? "暂无单词任务" : "暂无语法任务"
        }
    }

    private var scenarioSubtitle: String {
        switch stats.finishScenario {
        case .allCompleted:
            return isWordMode
                ? "太棒了！今日新词与复习计划已全部完成，继续保持！"
                : "太棒了！今日新学语法与复习计划已全部完成，继续保持！"
        case .newGoalMetReviewPending(let remainingReview):
            return isWordMode
                ? "新词任务已完成，今日还剩 \(remainingReview) 词待复习，继续加油！"
                : "新学任务已完成，今日还剩 \(remainingReview) 项待复习，继续加油！"
        case .microSessionCompleted(let remainingGoal):
            return isWordMode
                ? "已连续打卡 \(max(stats.dailyStreak, 1)) 天，继续完成今日目标吧（还差 \(remainingGoal) 词）"
                : "已连续打卡 \(max(stats.dailyStreak, 1)) 天，继续完成今日目标吧（还差 \(remainingGoal) 项）"
        case .empty:
            return isWordMode
                ? "目前没有需要学习或复习的单词"
                : "目前没有需要学习或复习的语法"
        }
    }

    private var shouldShowBonusCard: Bool {
        stats.finishScenario == .allCompleted && onStartBonus != nil
    }

    private var shouldShowNextGroupButton: Bool {
        switch stats.finishScenario {
        case .newGoalMetReviewPending, .microSessionCompleted:
            return true
        case .allCompleted, .empty:
            return false
        }
    }

    private var isGrandAchievement: Bool {
        stats.finishScenario == .allCompleted && !stats.isBonusSession
    }

    public var body: some View {
        ZStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 18) {
                    heroSection
                    breakdownSection
                    statsGridSection
                    reviewForecastSection

                    if shouldShowBonusCard {
                        bonusEntryCard
                    }

                    actionButtonsSection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            }
            .background(Color.nemoGroupedBackground)

            if isGrandAchievement && showConfetti {
                CelebrationConfettiOverlay(startTime: confettiStartTime)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .task(id: stats.totalLearnedCount) {
            displayedTotalCount = 0
            displayedCombo = 0
            barProgress = 0

            withAnimation(.easeOut(duration: 0.55)) {
                displayedTotalCount = stats.totalLearnedCount
            }
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.65)) {
                barProgress = 1
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.78)) {
                displayedCombo = stats.maxCombo
            }

            if isGrandAchievement {
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled else { return }
                confettiStartTime = Date()
                withAnimation(.easeIn(duration: 0.25)) {
                    showConfetti = true
                }
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.7)) {
                    showConfetti = false
                }
            }
        }
        .sheet(isPresented: $showBonusSheet) {
            BonusStudySheet(unitTitle: unitLabel) { count, bonusMode in
                onStartBonus?(count, bonusMode)
            }
        }
    }

    // MARK: - Hero 核心成就区

    private var heroSection: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.12))
                    .frame(width: 70, height: 70)

                Image(systemName: stats.finishScenario == .empty ? "checkmark.circle.fill" : "checkmark.seal.fill")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.green)
            }
            .padding(.bottom, 2)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(displayedTotalCount)")
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())

                Text(unitLabel)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.secondary)
            }

            Text(scenarioTitle)
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)

            Text(scenarioSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)

            if stats.durationSeconds > 0 && stats.totalLearnedCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.caption.bold())
                    Text(String(format: "平均每%@ %.1f 秒", unitLabel, stats.averageSecondsPerWord))
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.05))
                .clipShape(Capsule())
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - 今日词量构成与分段比例条

    private var breakdownSection: some View {
        let total = max(stats.newCount + stats.smoothReviewCount + stats.relearnCount, 1)
        let smoothPct = Int(((Double(stats.smoothReviewCount) / Double(total)) * 100.0).rounded())
        let newPct = Int(((Double(stats.newCount) / Double(total)) * 100.0).rounded())
        let relearnPct = Int(((Double(stats.relearnCount) / Double(total)) * 100.0).rounded())

        return NemoCard(cornerRadius: 22, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(isWordMode ? "词量掌握构成" : "语法掌握构成")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Text("100% 达成")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.12))
                        .clipShape(Capsule())
                }

                segmentedBar(total: total)

                HStack(alignment: .center) {
                    metricItem(
                        title: isWordMode ? "旧词巩固" : "旧项巩固",
                        count: stats.smoothReviewCount,
                        percent: smoothPct,
                        color: .green
                    )
                    Divider().frame(height: 28)
                    metricItem(
                        title: isWordMode ? "新词拓展" : "新学拓展",
                        count: stats.newCount,
                        percent: newPct,
                        color: .blue
                    )
                    if stats.relearnCount > 0 {
                        Divider().frame(height: 28)
                        metricItem(
                            title: "反复攻克",
                            count: stats.relearnCount,
                            percent: relearnPct,
                            color: .orange
                        )
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private func segmentedBar(total: Int) -> some View {
        let smoothFrac = CGFloat(stats.smoothReviewCount) / CGFloat(total)
        let newFrac = CGFloat(stats.newCount) / CGFloat(total)
        let relearnFrac = CGFloat(stats.relearnCount) / CGFloat(total)

        return GeometryReader { geo in
            let availableWidth = geo.size.width * barProgress
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.06))

                HStack(spacing: 2) {
                    if smoothFrac > 0 {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.green)
                            .frame(width: max(availableWidth * smoothFrac - 2, 4))
                    }
                    if newFrac > 0 {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.blue)
                            .frame(width: max(availableWidth * newFrac - 2, 4))
                    }
                    if relearnFrac > 0 {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.orange)
                            .frame(width: max(availableWidth * relearnFrac - 2, 4))
                    }
                }
            }
        }
        .frame(height: 10)
        .clipShape(Capsule())
    }

    private func metricItem(title: String, count: Int, percent: Int, color: Color) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(count)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Text(unitLabel)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)

                Text("\(percent)%")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Bento Grid 战报指标

    private var statsGridSection: some View {
        HStack(spacing: 12) {
            NemoCard(cornerRadius: 20, padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.orange.opacity(0.12))
                            .frame(width: 32, height: 32)
                        Image(systemName: "flame.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(displayedCombo)")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                        Text("次")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }

                    Text("最高连击")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            NemoCard(cornerRadius: 20, padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.blue.opacity(0.12))
                            .frame(width: 32, height: 32)
                        Image(systemName: "clock.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.blue)
                    }

                    Text(stats.formattedDuration)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text("专注用时")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            NemoCard(cornerRadius: 20, padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.purple.opacity(0.12))
                            .frame(width: 32, height: 32)
                        Image(systemName: "calendar")
                            .font(.caption.bold())
                            .foregroundStyle(.purple)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(stats.dailyStreak)")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                        Text("天")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }

                    Text("连续打卡")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 今日待复习与明日到期预估卡片

    private var reviewForecastSection: some View {
        NemoCard(cornerRadius: 18, padding: 16) {
            VStack(spacing: 12) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.blue)
                        Text(isWordMode ? "今日待复习词量" : "今日待复习语法")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(max(stats.todayDueReviewCount, 0))")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text(unitLabel)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.teal)
                        Text("明日自然到期预估")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(max(stats.tomorrowReviewForecastCount, 0))")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text(unitLabel)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - 今日加餐入口卡片

    private var bonusEntryCard: some View {
        Button {
            showBonusSheet = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.orange.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: "flag.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.orange)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("今日加餐")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("突破常规，额外追加一组巩固或新学")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("去加餐")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.orange)
                    .clipShape(Capsule())
            }
            .padding(16)
            .background(Color.orange.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 底部行动按钮

    private var actionButtonsSection: some View {
        Group {
            if shouldShowNextGroupButton {
                HStack(spacing: 12) {
                    Button(action: onFinish) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.bold))
                            Text("完成今日学习")
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.bordered)
                    .nemoCapsuleButtonBorderShape()
                    .tint(.blue)

                    Button(action: onRestart) {
                        HStack(spacing: 6) {
                            Text("学习下一组")
                                .font(.subheadline.weight(.bold))
                            Image(systemName: "arrow.right")
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.blue)
                }
            } else {
                Button(action: onFinish) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.subheadline.weight(.bold))
                        Text("完成今日学习")
                            .font(.headline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                }
                .nemoPrimaryActionButtonStyle()
                .nemoCapsuleButtonBorderShape()
                .tint(.blue)
            }
        }
        .padding(.top, 4)
    }
}

/// 纯 SwiftUI 原生庆祝礼花粒子层
private struct CelebrationConfettiOverlay: View {
    let startTime: Date

    private struct ConfettiParticle {
        let startXFraction: Double
        let speedY: Double
        let driftX: Double
        let phase: Double
        let size: Double
        let color: Color
    }

    private let particles: [ConfettiParticle] = {
        let palette: [Color] = [.blue, .green, .orange, .pink, .purple, .yellow, .cyan]
        return (0..<42).map { idx in
            let seed = Double(idx) * 1.37
            return ConfettiParticle(
                startXFraction: abs(sin(seed * 3.1)).truncatingRemainder(dividingBy: 1.0),
                speedY: 160.0 + Double(idx % 5) * 45.0,
                driftX: sin(seed * 2.3) * 48.0,
                phase: seed,
                size: 6.0 + Double(idx % 4) * 2.0,
                color: palette[idx % palette.count]
            )
        }
    }()

    var body: some View {
        TimelineView(.animation) { context in
            let elapsed = max(context.date.timeIntervalSince(startTime), 0)
            Canvas { canvasContext, size in
                for particle in particles {
                    let x = particle.startXFraction * size.width + sin(elapsed * 3.0 + particle.phase) * particle.driftX
                    let y = -20 + elapsed * particle.speedY
                    guard y <= size.height + 20 else { continue }
                    let rect = CGRect(x: x, y: y, width: particle.size, height: particle.size * 0.65)
                    canvasContext.fill(
                        Path(roundedRect: rect, cornerRadius: 2),
                        with: .color(particle.color.opacity(max(1.0 - elapsed / 2.6, 0)))
                    )
                }
            }
        }
    }
}

#Preview("Learning Finished View") {
    LearningFinishedView(
        stats: LearningMockData.mockStats,
        onFinish: {},
        onRestart: {},
        onStartBonus: { _, _ in }
    )
}
