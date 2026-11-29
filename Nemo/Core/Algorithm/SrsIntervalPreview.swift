import Foundation

/// SRS 按钮间隔预览计算器
///
/// 结合初学/重学阶梯配置、当前步进索引与 FSRS 引擎，计算 4 档评分按钮的下次复习间隔文本。
public struct SrsIntervalPreview: Sendable {
    private let srsCalculator: SrsCalculatorProtocol

    public init(srsCalculator: SrsCalculatorProtocol = SrsCalculatorImpl()) {
        self.srsCalculator = srsCalculator
    }

    /// 计算四档评分按钮的预览间隔字典
    /// - Parameters:
    ///   - item: 当前卡片 SRS 状态
    ///   - itemId: 卡片唯一 ID
    ///   - currentStep: 当前所处学习/重学阶梯索引（未在短时阶梯中时为 nil）
    ///   - learningSteps: 新卡初学阶梯（分钟）
    ///   - relearningSteps: 遗忘重学阶梯（分钟）
    ///   - today: 当前逻辑学习日 EpochDay
    public func calculate(
        item: SrsItem,
        itemId: Int,
        currentStep: Int?,
        learningSteps: [Int],
        relearningSteps: [Int],
        today: Int
    ) -> [SRSRatingQuality: String] {
        let isNew = item.repetitionCount == 0
        let isLearning = isNew || currentStep != nil
        var intervalSeconds: [SRSRatingQuality: Int64] = [:]

        for rating in SRSRatingQuality.allCases {
            // 1. Again: 返回对应初学/重学序列第一步
            if rating == .again {
                let firstStepMin = isNew
                    ? (learningSteps.first ?? 1)
                    : (relearningSteps.first ?? 1)
                intervalSeconds[rating] = Int64(max(firstStepMin, 1)) * 60
                continue
            }

            // 2. 处于短时学习或重学阶梯内
            if isLearning {
                let config = isNew ? learningSteps : relearningSteps
                let stepIndex = currentStep ?? 0

                switch rating {
                case .hard:
                    let hardSecs: Int64
                    if stepIndex == 0 {
                        let againSecs = Int64(max(config.first ?? 1, 1)) * 60
                        if config.count > 1 {
                            let nextSecs = Int64(max(config[1], 1)) * 60
                            hardSecs = (againSecs + nextSecs) / 2
                        } else {
                            hardSecs = min(Int64(Double(againSecs) * 1.5), againSecs + 86_400)
                        }
                    } else {
                        let stepMin = stepIndex < config.count ? config[stepIndex] : 1
                        hardSecs = Int64(max(stepMin, 1)) * 60
                    }
                    intervalSeconds[rating] = hardSecs
                    continue

                case .good:
                    if stepIndex < config.count - 1 {
                        let nextStepMin = stepIndex + 1 < config.count ? config[stepIndex + 1] : 10
                        intervalSeconds[rating] = Int64(max(nextStepMin, 1)) * 60
                        continue
                    } else if !isNew {
                        // 重学毕业保持原惩罚后间隔（至少 1 天）
                        intervalSeconds[rating] = Int64(max(item.interval, 1)) * 86_400
                        continue
                    }

                case .easy:
                    break

                case .again:
                    break
                }
            }

            // 3. FSRS 跨天毕业或常规复习推演
            let result = srsCalculator.calculate(item: item, ratingQuality: rating, today: today, itemId: itemId)
            intervalSeconds[rating] = Int64(max(result.interval, 1)) * 86_400
        }

        // 单调性约束：Hard <= Good <= Easy
        if let hardSec = intervalSeconds[.hard], let goodSec = intervalSeconds[.good], hardSec > goodSec {
            intervalSeconds[.hard] = goodSec
        }
        if let easySec = intervalSeconds[.easy], let goodSec = intervalSeconds[.good], easySec < goodSec {
            intervalSeconds[.easy] = goodSec
        }

        var formatted: [SRSRatingQuality: String] = [:]
        for rating in SRSRatingQuality.allCases {
            let secs = intervalSeconds[rating] ?? 60
            formatted[rating] = SrsTimeFormatter.formatSeconds(secs)
        }
        return formatted
    }
}
