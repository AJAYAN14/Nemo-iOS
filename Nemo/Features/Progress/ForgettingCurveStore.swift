import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
public final class ForgettingCurveStore {
    public private(set) var curveData: ForgettingCurveData? = nil
    public private(set) var isLoading: Bool = false
    public var selectedRange: CurveTimeRange = .medium
    public var selectedStage: CurveStage = .composite

    private var cachedStageStats: [StageStat] = []
    private var cachedStageMedians: [CurveStage: Double?] = [:]
    private var currentTargetRetention: Double = 0.90
    private var currentActualRetention: Double? = nil
    private var dataLoaded: Bool = false

    private let learningStorage: LearningLocalStorage
    private let dictionaryStorage: DictionaryLocalStorage

    public init(
        learningStorage: LearningLocalStorage = .shared,
        dictionaryStorage: DictionaryLocalStorage = .shared
    ) {
        self.learningStorage = learningStorage
        self.dictionaryStorage = dictionaryStorage
    }

    public func loadCurveData() async {
        isLoading = true
        defer { isLoading = false }

        do {
            async let wordStatesTask = learningStorage.getAllStudyStates()
            async let grammarStatesTask = learningStorage.getAllGrammarStudyStates()
            async let recentLogsTask = learningStorage.getRecentReviewLogs(limit: 200)
            async let wordsTask = dictionaryStorage.loadWords()
            async let grammarsTask = dictionaryStorage.loadGrammars()

            let wordStates = try await wordStatesTask
            let grammarStates = try await grammarStatesTask
            let recentLogs = try await recentLogsTask
            let allWords = ((try? await wordsTask) ?? []).filter { !$0.isDelisted }
            let allGrammars = ((try? await grammarsTask) ?? []).filter { !$0.isDelisted }

            let validWordIds = allWords.isEmpty ? nil : Set(allWords.map(\.id))
            let validGrammarIds = allGrammars.isEmpty ? nil : Set(allGrammars.map(\.id))

            let settings = MemoryAlgorithmConfig.load()
            currentTargetRetention = settings.targetRetention

            if !recentLogs.isEmpty {
                let successCount = recentLogs.filter { $0.rating >= 2 }.count
                currentActualRetention = Double(successCount) / Double(recentLogs.count)
            } else {
                currentActualRetention = nil
            }

            var allStabilities: [Double] = []
            allStabilities.reserveCapacity(wordStates.count + grammarStates.count)
            for state in wordStates.values where state.repetitionCount > 0 && state.stability > 0 {
                if let validWordIds, !validWordIds.contains(state.wordId) { continue }
                allStabilities.append(state.stability)
            }
            for state in grammarStates.values where state.repetitionCount > 0 && !state.isSkipped && state.stability > 0 {
                if let validGrammarIds, !validGrammarIds.contains(state.grammarId) { continue }
                allStabilities.append(state.stability)
            }

            let youngEarly = allStabilities.filter { $0 < 3.0 }
            let youngDev = allStabilities.filter { $0 >= 3.0 && $0 < 21.0 }
            let mature = allStabilities.filter { $0 >= 21.0 && $0 < 90.0 }
            let expert = allStabilities.filter { $0 >= 90.0 }

            let medians: [CurveStage: Double?] = [
                .composite: calculateMedian(allStabilities),
                .youngEarly: calculateMedian(youngEarly),
                .youngDeveloping: calculateMedian(youngDev),
                .mature: calculateMedian(mature),
                .expert: calculateMedian(expert)
            ]

            let stats: [StageStat] = [
                StageStat(stage: .composite, count: allStabilities.count, medianStability: (medians[.composite] ?? nil) ?? 0, isAvailable: !allStabilities.isEmpty),
                StageStat(stage: .youngEarly, count: youngEarly.count, medianStability: (medians[.youngEarly] ?? nil) ?? 0, isAvailable: !youngEarly.isEmpty),
                StageStat(stage: .youngDeveloping, count: youngDev.count, medianStability: (medians[.youngDeveloping] ?? nil) ?? 0, isAvailable: !youngDev.isEmpty),
                StageStat(stage: .mature, count: mature.count, medianStability: (medians[.mature] ?? nil) ?? 0, isAvailable: !mature.isEmpty),
                StageStat(stage: .expert, count: expert.count, medianStability: (medians[.expert] ?? nil) ?? 0, isAvailable: !expert.isEmpty)
            ]

            cachedStageMedians = medians
            cachedStageStats = stats
            dataLoaded = true

            refreshCurveData()
        } catch {
            // 读取失败时保持空状态
        }
    }

    public func setTimeRange(_ range: CurveTimeRange) {
        selectedRange = range
        if dataLoaded {
            refreshCurveData()
        }
    }

    public func setStage(_ stage: CurveStage) {
        if let stat = cachedStageStats.first(where: { $0.stage == stage }),
           !stat.isAvailable && stage != .composite {
            return
        }
        selectedStage = stage
        if dataLoaded {
            refreshCurveData()
        }
    }

    /// 自适应动态警戒线计算公式：
    /// 动态警戒线 = 目标保留率 + 0.5 * (目标保留率 - 实际回忆率)
    /// 钳位区间：[0.75, 0.95]
    private func calculateDynamicAlertThreshold(targetRetention: Double, actualRetention: Double?) -> Double {
        guard let actualRetention else { return targetRetention }
        let delta = targetRetention - actualRetention
        let rawThreshold = targetRetention + (0.5 * delta)
        return min(max(rawThreshold, 0.75), 0.95)
    }

    private func refreshCurveData() {
        let stageStability = cachedStageMedians[selectedStage] ?? nil
        let dynamicThreshold = calculateDynamicAlertThreshold(
            targetRetention: currentTargetRetention,
            actualRetention: currentActualRetention
        )
        curveData = generateCurveData(
            userStability: stageStability,
            maxDays: selectedRange.days,
            activeStage: selectedStage,
            stages: cachedStageStats,
            alertThreshold: dynamicThreshold,
            actualRetention: currentActualRetention,
            targetRetention: currentTargetRetention
        )
    }

    private func calculateMedian(_ list: [Double]) -> Double? {
        guard !list.isEmpty else { return nil }
        let sorted = list.sorted()
        let size = sorted.count
        if size % 2 == 0 {
            return (sorted[size / 2 - 1] + sorted[size / 2]) / 2.0
        } else {
            return sorted[size / 2]
        }
    }

    private func generateCurveData(
        userStability: Double?,
        maxDays: Int,
        activeStage: CurveStage,
        stages: [StageStat],
        alertThreshold: Double,
        actualRetention: Double?,
        targetRetention: Double
    ) -> ForgettingCurveData {
        let fsrs = FsrsAlgorithm(desiredRetention: targetRetention)
        let standardStability = FsrsAlgorithm.defaultParameters[2]
        let standardCurve = generateCurvePoints(fsrs: fsrs, stability: standardStability, maxDays: maxDays)

        let userCurve: [CurvePoint]
        if let userStability, userStability > 0 {
            userCurve = generateCurvePoints(fsrs: fsrs, stability: userStability, maxDays: maxDays)
        } else {
            userCurve = []
        }

        let alertInsight = generateAlertInsight(
            fsrs: fsrs,
            stage: activeStage,
            stability: userStability,
            alertThreshold: alertThreshold,
            actualRetention: actualRetention,
            targetRetention: targetRetention
        )

        return ForgettingCurveData(
            standardCurve: standardCurve,
            userCurve: userCurve,
            activeStage: activeStage,
            stages: stages,
            alertInsight: alertInsight,
            alertThreshold: alertThreshold,
            actualRetention: actualRetention,
            targetRetention: targetRetention
        )
    }

    private func generateCurvePoints(fsrs: FsrsAlgorithm, stability: Double, maxDays: Int) -> [CurvePoint] {
        (0...maxDays).map { day in
            CurvePoint(
                dayIndex: day,
                retentionRate: day == 0 ? 1.0 : fsrs.forgettingCurve(elapsedDays: Double(day), stability: stability)
            )
        }
    }

    private func generateAlertInsight(
        fsrs: FsrsAlgorithm,
        stage: CurveStage,
        stability: Double?,
        alertThreshold: Double,
        actualRetention: Double?,
        targetRetention: Double
    ) -> AlertInsight? {
        guard let stability, stability > 0 else { return nil }
        let rawDays = fsrs.nextInterval(stability: stability, retention: alertThreshold)
        let days = max(Int(rawDays.rounded()), 1)
        let thresholdPercent = Int((alertThreshold * 100).rounded())

        switch stage {
        case .youngEarly:
            return AlertInsight(
                level: .critical,
                title: "极速遗忘预警 · 脆弱初识期",
                message: "初识词群预计将在 \(days) 天后跌破 \(thresholdPercent)% 记忆安全阈值。海马体印记脆弱，需重点及时复习。",
                criticalDays: days,
                color: stage.themeColor,
                alertThreshold: alertThreshold,
                actualRetention: actualRetention,
                targetRetention: targetRetention
            )
        case .youngDeveloping:
            return AlertInsight(
                level: .warning,
                title: "稳步爬坡期 · 黄金巩固窗口",
                message: "发展期词汇约在 \(days) 天后进入遗忘加速区间（低于 \(thresholdPercent)% 阈值）。建议按时完成常规复习，避免知识回生。",
                criticalDays: days,
                color: stage.themeColor,
                alertThreshold: alertThreshold,
                actualRetention: actualRetention,
                targetRetention: targetRetention
            )
        case .mature:
            return AlertInsight(
                level: .safe,
                title: "稳固长时记忆 · 坚实知识屏障",
                message: "该群组词汇已进入长期突触储存，未来 \(days) 天内仍可稳定保持 \(thresholdPercent)% 以上高回忆率。",
                criticalDays: days,
                color: stage.themeColor,
                alertThreshold: alertThreshold,
                actualRetention: actualRetention,
                targetRetention: targetRetention
            )
        case .expert:
            return AlertInsight(
                level: .safe,
                title: "永久直觉印记 · 接近母语级",
                message: "长效知识已高度固化，预计维持 \(thresholdPercent)% 以上留存率长达 \(days) 天，无需频繁打扰。",
                criticalDays: days,
                color: stage.themeColor,
                alertThreshold: alertThreshold,
                actualRetention: actualRetention,
                targetRetention: targetRetention
            )
        case .composite:
            return AlertInsight(
                level: days < 10 ? .warning : .safe,
                title: "全库综合推演 · 整体记忆态",
                message: "当前全库中位数记忆保持在 \(thresholdPercent)% 警戒线以上的窗口约为 \(days) 天，整体抗遗忘表现健康平稳。",
                criticalDays: days,
                color: stage.themeColor,
                alertThreshold: alertThreshold,
                actualRetention: actualRetention,
                targetRetention: targetRetention
            )
        }
    }
}
