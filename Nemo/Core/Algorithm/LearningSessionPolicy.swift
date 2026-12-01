import Foundation

/// FSRS 四级互斥逾期切片分流结果
public struct OverduePartition<T: SrsItem>: Sendable where T: Sendable {
    /// P0 临界抢救级 (0.6 <= R < 0.9，按回忆率升序)
    public let p0UrgentRescue: [T]
    /// P1 深度逾期级 (R < 0.6，按相对逾期率降序)
    public let p1DeepOverdue: [T]
    /// P2 常规当期级 (R >= 0.9，按到期日期 FIFO 升序)
    public let p2RegularCurrent: [T]
    /// P3 长期断更休眠池 (逾期 >= 30 天且经过天数 >= 3 倍原间隔)
    public let p3Stale: [T]

    public var activeItems: [T] {
        p0UrgentRescue + p2RegularCurrent + p1DeepOverdue
    }
}

/// 微会话排产规划结果
public struct SessionPlan<Due: SrsItem, New>: Sendable where Due: Sendable, New: Sendable {
    public let dueItems: [Due]
    public let newItems: [New]
    public let isBacklogState: Bool
    public let activeDueTotalCount: Int
    public let staleDueCount: Int
}

/// 学习会话策略（FSRS 客观切片、积压配额规划与 Sandwich Mix 穿插排序）
public struct LearningSessionPolicy: Sendable {
    private let fsrsAlgorithm: FsrsAlgorithm

    public init(fsrsAlgorithm: FsrsAlgorithm = FsrsAlgorithm()) {
        self.fsrsAlgorithm = fsrsAlgorithm
    }

    /// 计算客观回忆率 R(t, S)
    public func calculateRetrievability<T: SrsItem>(item: T, today: Int) -> Double {
        guard let lastDate = item.lastReviewedDate ?? item.firstLearnedDate else {
            return 0.0
        }
        let elapsedDays = max(Double(today - lastDate), 0.0)
        let stability = item.stability
        if stability <= 0.0 { return 0.0 }
        if elapsedDays <= 0.0 { return 1.0 }
        return min(max(fsrsAlgorithm.forgettingCurve(elapsedDays: elapsedDays, stability: stability), 0.0), 1.0)
    }

    /// 计算相对逾期率 RO = 逾期天数 / 原计划间隔
    public func calculateRelativeOverdue<T: SrsItem>(item: T, today: Int) -> Double {
        let interval = Double(max(item.interval, 1))
        let overdueDays = Double(max(today - item.nextReviewDate, 0))
        return overdueDays / interval
    }

    /// 判定卡片是否属于长期断更休眠项
    public func isItemStale<T: SrsItem>(item: T, today: Int) -> Bool {
        guard let lastDate = item.lastReviewedDate ?? item.firstLearnedDate else {
            return false
        }
        let overdueDays = today - item.nextReviewDate
        let elapsedDays = today - lastDate
        let interval = max(item.interval, 1)
        return overdueDays >= 30 && elapsedDays >= (3 * interval)
    }

    /// 对待复习项目执行四级全域互斥切片分流
    public func partitionOverdueItems<T: SrsItem>(_ items: [T], today: Int) -> OverduePartition<T> {
        var p0List: [(T, Double)] = []
        var p1List: [(T, Double)] = []
        var p2List: [T] = []
        var p3List: [T] = []

        for item in items {
            if isItemStale(item: item, today: today) {
                p3List.append(item)
            } else {
                let r = calculateRetrievability(item: item, today: today)
                if r >= 0.6 && r < 0.9 {
                    p0List.append((item, r))
                } else if r < 0.6 {
                    let ro = calculateRelativeOverdue(item: item, today: today)
                    p1List.append((item, ro))
                } else {
                    p2List.append(item)
                }
            }
        }

        let sortedP0 = p0List.sorted(by: { $0.1 < $1.1 }).map(\.0)
        let sortedP1 = p1List.sorted(by: { $0.1 > $1.1 }).map(\.0)
        let sortedP2 = p2List.sorted(by: { $0.nextReviewDate < $1.nextReviewDate })

        return OverduePartition(
            p0UrgentRescue: sortedP0,
            p1DeepOverdue: sortedP1,
            p2RegularCurrent: sortedP2,
            p3Stale: p3List
        )
    }

    /// 根据算法配置规划单组微会话中的复习项与新学项配额
    public func planMicroSession<Due: SrsItem, New>(
        dueStates: [Due],
        availableNewItems: [New],
        dailyGoal: Int,
        completedNewToday: Int,
        todayReviewedCount: Int,
        settings: MemoryAlgorithmSettings,
        today: Int,
        learningItems: [Due] = []
    ) -> SessionPlan<Due, New> {
        let partition = partitionOverdueItems(dueStates, today: today)
        let activeDueItems = learningItems + partition.activeItems
        let activeDueCount = activeDueItems.count

        let effectiveBatchSize = min(max(settings.sessionBatchSize, 5), 100)
        let rawRemainingQuota = max(dailyGoal - completedNewToday, 0)

        let remainingReviewQuota: Int
        if settings.maxDailyReviews > 0 {
            remainingReviewQuota = max(settings.maxDailyReviews - todayReviewedCount, 0)
        } else {
            remainingReviewQuota = Int.max
        }

        let isBacklogState = activeDueCount >= effectiveBatchSize && remainingReviewQuota > 0

        let newItemsQuota: Int
        if remainingReviewQuota <= 0 {
            newItemsQuota = min(effectiveBatchSize, rawRemainingQuota)
        } else if !isBacklogState {
            let remainingCapacity = max(effectiveBatchSize - activeDueCount, 0)
            newItemsQuota = min(remainingCapacity, rawRemainingQuota)
        } else if settings.backlogNewItemStrategy == .reviewOnly {
            newItemsQuota = 0
        } else {
            newItemsQuota = min(3, rawRemainingQuota)
        }

        let curatedDueItems: [Due]
        if remainingReviewQuota <= 0 {
            curatedDueItems = []
        } else if isBacklogState {
            let dueCapacity = min(max(effectiveBatchSize - newItemsQuota, 0), remainingReviewQuota)
            curatedDueItems = Array(activeDueItems.prefix(dueCapacity))
        } else {
            curatedDueItems = Array(activeDueItems.prefix(remainingReviewQuota))
        }

        let selectedNewItems = newItemsQuota > 0 ? Array(availableNewItems.prefix(newItemsQuota)) : []

        return SessionPlan(
            dueItems: curatedDueItems,
            newItems: selectedNewItems,
            isBacklogState: isBacklogState,
            activeDueTotalCount: activeDueCount,
            staleDueCount: partition.p3Stale.count
        )
    }

    /// 智能穿插排序 (Sandwich Mix): 高危复习优先，其余新项均匀分布于普通复习之间
    public func mixSessionItems<T>(dueItems: [T], newItems: [T]) -> [T] {
        if dueItems.isEmpty { return newItems }
        if newItems.isEmpty { return dueItems }

        let urgentCount = min(max(Int(Double(dueItems.count) * 0.2), 3), dueItems.count)
        let urgentReviews = Array(dueItems.prefix(urgentCount))
        let normalReviews = Array(dueItems.dropFirst(urgentCount))

        if normalReviews.isEmpty {
            return urgentReviews + newItems
        }

        var mixed: [T] = []
        let reviewCount = normalReviews.count
        let newCount = newItems.count

        var insertPositions: Set<Int> = []
        if newCount > 0 {
            let step = Double(reviewCount + 1) / Double(newCount)
            for i in 0..<newCount {
                let pos = min(Int(Double(i + 1) * step), reviewCount)
                insertPositions.insert(pos)
            }
        }

        var newIndex = 0
        for (index, review) in normalReviews.enumerated() {
            mixed.append(review)
            if insertPositions.contains(index + 1), newIndex < newItems.count {
                mixed.append(newItems[newIndex])
                newIndex += 1
            }
        }

        while newIndex < newItems.count {
            mixed.append(newItems[newIndex])
            newIndex += 1
        }

        return urgentReviews + mixed
    }
}
