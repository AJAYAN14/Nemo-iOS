import Foundation

/// 卡片评分后调度结果
public enum LearningScheduleResult: Sendable, Equatable {
    /// 重新入队继续短时阶梯学习
    case requeue(nextStepIndex: Int, dueTimeMillis: Int64, isLapse: Bool)
    /// 从短时阶梯毕业，进入跨天复习
    case graduate(rating: SRSRatingQuality)
    /// 触发水蛭（Leech）防爆处置
    case leech(totalLapses: Int)
}

/// 时间感知队列下一项选择结果
public enum QueueSelectionResult<T: Sendable>: Sendable {
    case next(index: Int, item: T)
    case wait(untilMillis: Int64)
    case empty
}

/// 卡片步长调度器与 Anki 风格队列管理器
public struct LearningScheduler: Sendable {
    public init() {}

    /// 调度失败评分（Again）：检测水蛭阈值，未触发则重置至 Step 0 并按首步设置冷却到期时间
    public func scheduleFailure(
        currentLapseCount: Int,
        stepConfig: [Int],
        leechThreshold: Int,
        nowMillis: Int64 = currentEpochMillis()
    ) -> LearningScheduleResult {
        let newLapseCount = currentLapseCount + 1
        if newLapseCount >= max(leechThreshold, 1) {
            return .leech(totalLapses: newLapseCount)
        }

        let firstStepMin = max(stepConfig.first ?? 1, 1)
        let dueTime = nowMillis + Int64(firstStepMin) * 60_000
        return .requeue(nextStepIndex: 0, dueTimeMillis: dueTime, isLapse: true)
    }

    /// 调度通过评分（Hard / Good / Easy）
    public func schedulePass(
        rating: SRSRatingQuality,
        currentStep: Int,
        stepConfig: [Int],
        nowMillis: Int64 = currentEpochMillis()
    ) -> LearningScheduleResult {
        switch rating {
        case .again:
            return scheduleFailure(
                currentLapseCount: 0,
                stepConfig: stepConfig,
                leechThreshold: Int.max,
                nowMillis: nowMillis
            )

        case .hard:
            let hardDelayMillis: Int64
            if currentStep == 0 {
                let againSecs = Int64(max(stepConfig.first ?? 1, 1)) * 60
                if stepConfig.count > 1 {
                    let nextSecs = Int64(max(stepConfig[1], 1)) * 60
                    hardDelayMillis = ((againSecs + nextSecs) / 2) * 1000
                } else {
                    hardDelayMillis = min(Int64(Double(againSecs) * 1.5), againSecs + 86_400) * 1000
                }
            } else {
                let stepMin = currentStep < stepConfig.count ? stepConfig[currentStep] : 1
                hardDelayMillis = Int64(max(stepMin, 1)) * 60_000
            }
            return .requeue(
                nextStepIndex: currentStep,
                dueTimeMillis: nowMillis + hardDelayMillis,
                isLapse: false
            )

        case .good:
            if currentStep < stepConfig.count - 1 {
                let nextStep = currentStep + 1
                let nextStepMin = nextStep < stepConfig.count ? stepConfig[nextStep] : 10
                let dueTime = nowMillis + Int64(max(nextStepMin, 1)) * 60_000
                return .requeue(
                    nextStepIndex: nextStep,
                    dueTimeMillis: dueTime,
                    isLapse: false
                )
            }
            return .graduate(rating: .good)

        case .easy:
            return .graduate(rating: .easy)
        }
    }

    /// 按 Anki 优先级重排队列（已到期在学项 > 常规待学项 > 冷却中项），并防止刚评分卡片连续两次立即出现
    public func reorderQueueAnkiStyle<T: Equatable>(
        items: [T],
        currentIndex: Int,
        itemToRequeue: T,
        getDueTime: (T) -> Int64,
        nowMillis: Int64 = currentEpochMillis()
    ) -> [T] {
        var remaining = items
        if currentIndex >= 0 && currentIndex < remaining.count {
            remaining.remove(at: currentIndex)
        }
        if remaining.isEmpty {
            return [itemToRequeue]
        }

        var dueLearning: [T] = []
        var regular: [T] = []
        var futureLearning: [T] = []

        for item in remaining {
            let due = getDueTime(item)
            if due > 0 && due <= nowMillis {
                dueLearning.append(item)
            } else if due > nowMillis {
                futureLearning.append(item)
            } else {
                regular.append(item)
            }
        }

        let currentDue = getDueTime(itemToRequeue)
        if currentDue > 0 && currentDue <= nowMillis {
            dueLearning.append(itemToRequeue)
        } else {
            futureLearning.append(itemToRequeue)
        }

        dueLearning.sort { getDueTime($0) < getDueTime($1) }
        futureLearning.sort { getDueTime($0) < getDueTime($1) }

        var result = dueLearning + regular + futureLearning

        if result.count > 1 && result.first == itemToRequeue {
            result.removeFirst()
            var inserted = false
            for idx in result.indices {
                if getDueTime(result[idx]) > currentDue {
                    result.insert(itemToRequeue, at: max(idx, 1))
                    inserted = true
                    break
                }
            }
            if !inserted {
                result.append(itemToRequeue)
            }
        }

        return result
    }

    /// 按 Anki 优先级对当前队列排序
    public func sortAnkiStyle<T>(
        items: [T],
        getDueTime: (T) -> Int64,
        nowMillis: Int64 = currentEpochMillis()
    ) -> [T] {
        guard items.count > 1 else { return items }

        var dueLearning: [T] = []
        var regular: [T] = []
        var futureLearning: [T] = []

        for item in items {
            let due = getDueTime(item)
            if due > 0 && due <= nowMillis {
                dueLearning.append(item)
            } else if due > nowMillis {
                futureLearning.append(item)
            } else {
                regular.append(item)
            }
        }

        dueLearning.sort { getDueTime($0) < getDueTime($1) }
        futureLearning.sort { getDueTime($0) < getDueTime($1) }

        return dueLearning + regular + futureLearning
    }

    /// 时间感知选择下一个可展示卡片，结合提前复习容差窗口判定是否进入等待冷却
    public func selectNextItem<T: Sendable>(
        items: [T],
        getDueTime: (T) -> Int64,
        nowMillis: Int64 = currentEpochMillis(),
        learnAheadLimitMillis: Int64 = 20 * 60_000,
        preferredIndex: Int = 0
    ) -> QueueSelectionResult<T> {
        guard !items.isEmpty else { return .empty }

        let count = items.count
        let start = min(max(preferredIndex, 0), count - 1)
        for offset in 0..<count {
            let idx = (start + offset) % count
            let due = getDueTime(items[idx])
            if due == 0 || due <= nowMillis {
                return .next(index: idx, item: items[idx])
            }
        }

        var earliestIndex = 0
        var minDue = Int64.max
        for idx in items.indices {
            let due = getDueTime(items[idx])
            if due < minDue {
                minDue = due
                earliestIndex = idx
            }
        }

        let waitMillis = minDue - nowMillis
        if learnAheadLimitMillis <= 0 || waitMillis > learnAheadLimitMillis {
            return .wait(untilMillis: minDue)
        }

        return .next(index: earliestIndex, item: items[earliestIndex])
    }

    public static func currentEpochMillis() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000.0)
    }
}
