import Foundation

/// 用于个性化参数微调的轻量复习日志样本
public struct FsrsReviewLogSample: Sendable, Equatable {
    public let rating: Int

    public init(rating: Int) {
        self.rating = rating
    }
}

/// 个性化参数微调结果
public struct FsrsOptimizationResult: Sendable, Equatable {
    public let parameters: [Double]
    public let sampleSize: Int
    public let againRate: Double
    public let hardRate: Double

    public init(
        parameters: [Double],
        sampleSize: Int,
        againRate: Double,
        hardRate: Double
    ) {
        self.parameters = parameters
        self.sampleSize = sampleSize
        self.againRate = againRate
        self.hardRate = hardRate
    }
}

/// 轻量个性化参数微调器
public enum FsrsParameterOptimizer {
    public static let minLogsForTuning = 400

    public static func optimize(
        logs: [FsrsReviewLogSample],
        base: [Double] = FsrsAlgorithm.defaultParameters
    ) -> FsrsOptimizationResult? {
        guard logs.count >= minLogsForTuning, base.count >= 21 else {
            return nil
        }

        var tuned = base
        let total = Double(logs.count)
        let againCount = logs.reduce(into: 0) { count, log in
            if log.rating <= 2 { count += 1 }
        }
        let hardCount = logs.reduce(into: 0) { count, log in
            if log.rating == 3 { count += 1 }
        }

        let againRate = Double(againCount) / total
        let hardRate = Double(hardCount) / total

        // 基于遗忘率 (Again) 的微调
        let againDrift = againRate - 0.25
        tuned[11] *= clamp(1.0 + againDrift * 0.50, min: 0.92, max: 1.08)
        tuned[8] *= clamp(1.0 - againDrift * 0.35, min: 0.92, max: 1.08)
        tuned[16] *= clamp(1.0 - againDrift * 0.25, min: 0.94, max: 1.06)
        tuned[0] *= clamp(1.0 + againDrift * 0.30, min: 0.90, max: 1.10)
        tuned[2] *= clamp(1.0 - againDrift * 0.25, min: 0.92, max: 1.08)
        tuned[9] *= clamp(1.0 + againDrift * 0.20, min: 0.94, max: 1.06)

        // 基于 Hard 率的微调
        let hardDrift = hardRate - 0.20
        tuned[15] *= clamp(1.0 - hardDrift * 0.40, min: 0.90, max: 1.10)
        tuned[6] *= clamp(1.0 + hardDrift * 0.25, min: 0.94, max: 1.06)

        // 硬性边界保护
        tuned[0] = max(0.05, tuned[0])
        tuned[2] = max(0.5, tuned[2])
        tuned[6] = max(1.0, tuned[6])
        tuned[9] = max(0.05, tuned[9])
        tuned[11] = max(0.5, tuned[11])
        tuned[16] = max(1.1, tuned[16])

        return FsrsOptimizationResult(
            parameters: tuned,
            sampleSize: logs.count,
            againRate: againRate,
            hardRate: hardRate
        )
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        min(max(value, lower), upper)
    }
}
