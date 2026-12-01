import Foundation

struct MemoryAlgoAssertionFailure: Error, CustomStringConvertible {
    let message: String
    let file: String
    let line: Int

    var description: String {
        "❌ 断言失败 [\(URL(fileURLWithPath: file).lastPathComponent):\(line)]: \(message)"
    }
}

func mAssert(_ condition: @autoclosure () -> Bool, _ message: String = "", file: String = #file, line: Int = #line) throws {
    if !condition() {
        throw MemoryAlgoAssertionFailure(message: message.isEmpty ? "预期为 true" : message, file: file, line: line)
    }
}

func mAssertEqual<T: Equatable>(_ actual: @autoclosure () -> T, _ expected: @autoclosure () -> T, _ message: String = "", file: String = #file, line: Int = #line) throws {
    let a = actual()
    let e = expected()
    if a != e {
        throw MemoryAlgoAssertionFailure(message: "\(message) [期望: <\(e)>, 实际: <\(a)>]", file: file, line: line)
    }
}

@main
struct MemoryAlgorithmTests {
    static func main() async {
        var passed = 0
        var failed = 0

        func run(_ name: String, _ block: () async throws -> Void) async {
            do {
                try await block()
                print("✅ [PASS] \(name)")
                passed += 1
            } catch {
                print("❌ [FAIL] \(name): \(error)")
                failed += 1
            }
        }

        await run("T01: MemoryAlgorithmConfig 默认值、解析与 UserDefaults 往返保存") {
            let suiteName = "MemoryAlgoTest_\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suiteName)!
            defer { defaults.removePersistentDomain(forName: suiteName) }

            let initial = MemoryAlgorithmConfig.load(from: defaults)
            try mAssert(initial.isDefault, "未写入时应返回系统默认黄金配置")
            try mAssertEqual(MemoryAlgorithmConfig.parseSteps("  2   15  60 "), [2, 15, 60], "步长解析失败")
            try mAssertEqual(MemoryAlgorithmConfig.formatStepDuration(minutes: 120), "2 小时", "小时格式化错误")
            try mAssertEqual(MemoryAlgorithmConfig.formatStepDuration(minutes: 1440), "1 天", "天数格式化错误")

            let custom = MemoryAlgorithmSettings(
                targetRetention: 0.94,
                learningSteps: "2 15 30",
                relearningSteps: "5 20",
                sessionBatchSize: 25,
                maxDailyReviews: 80,
                backlogNewItemStrategy: .reviewOnly,
                leechThreshold: 7,
                leechAction: .buryToday,
                learnAheadLimitMinutes: 15
            )
            MemoryAlgorithmConfig.save(custom, to: defaults)
            let loaded = MemoryAlgorithmConfig.load(from: defaults)
            try mAssertEqual(loaded, custom, "配置保存后读取不一致")
            try mAssert(!loaded.isDefault, "自定义配置不应判定为默认")
        }

        await run("T02: SrsCalculatorImpl 目标保留率动态联动影响复习间隔") {
            let lowRetentionCalc = SrsCalculatorImpl(desiredRetention: 0.80)
            let highRetentionCalc = SrsCalculatorImpl(desiredRetention: 0.95)
            let card = WordStudyState(
                wordId: 101,
                repetitionCount: 3,
                stability: 12.0,
                difficulty: 5.0,
                interval: 10,
                nextReviewDate: 20010,
                lastReviewedDate: 20000,
                firstLearnedDate: 19980,
                type: 2
            )
            let lowResult = lowRetentionCalc.calculate(item: card, ratingQuality: .good, today: 20010, itemId: 101)
            let highResult = highRetentionCalc.calculate(item: card, ratingQuality: .good, today: 20010, itemId: 101)
            try mAssert(lowResult.interval > highResult.interval, "较低保留率应推演出更长间隔")
        }

        await run("T03: SrsIntervalPreview 阶梯预测与单调性约束") {
            let preview = SrsIntervalPreview(srsCalculator: SrsCalculatorImpl(desiredRetention: 0.90))
            let newCard = WordStudyState.newCard(wordId: 1)
            let intervals = preview.calculate(
                item: newCard,
                itemId: 1,
                currentStep: nil,
                learningSteps: [1, 10],
                relearningSteps: [5, 20],
                today: 20000
            )
            try mAssertEqual(intervals[.again], "1m", "新卡 Again 应为第一步 1 分钟")
            try mAssertEqual(intervals[.hard], "6m", "新卡 Step 0 Hard 应为 (1+10)/2 = 5.5m，四舍五入为 6m")
            try mAssertEqual(intervals[.good], "10m", "新卡 Step 0 Good 应推进至第二步 10 分钟")
            try mAssert(intervals[.easy] != nil, "Easy 应有有效天数间隔")

            let relearnCard = WordStudyState(
                wordId: 2,
                repetitionCount: 2,
                stability: 8.0,
                difficulty: 5.0,
                interval: 6,
                nextReviewDate: 20006,
                lastReviewedDate: 20000,
                firstLearnedDate: 19990,
                type: 3
            )
            let relearnIntervals = preview.calculate(
                item: relearnCard,
                itemId: 2,
                currentStep: 1,
                learningSteps: [1, 10],
                relearningSteps: [5, 20],
                today: 20006
            )
            try mAssertEqual(relearnIntervals[.again], "5m", "重学卡 Again 应为重学第一步 5m")
            try mAssertEqual(relearnIntervals[.good], "6d", "重学卡最后一步 Good 毕业应保持 6d 间隔")
        }

        await run("T04: LearningSessionPolicy 积压排产、休眠隔离与上限配额") {
            let policy = LearningSessionPolicy()
            let today = 20050

            let stale = WordStudyState(
                wordId: 1,
                repetitionCount: 2,
                stability: 5.0,
                difficulty: 5.0,
                interval: 5,
                nextReviewDate: today - 35,
                lastReviewedDate: today - 40,
                firstLearnedDate: today - 50,
                type: 2
            )
            var activeDue: [WordStudyState] = []
            for id in 2...30 {
                activeDue.append(WordStudyState(
                    wordId: id,
                    repetitionCount: 2,
                    stability: 10.0,
                    difficulty: 5.0,
                    interval: 10,
                    nextReviewDate: today - 1,
                    lastReviewedDate: today - 11,
                    firstLearnedDate: today - 30,
                    type: 2
                ))
            }

            let newIds = Array(100...130)
            let tasteSettings = MemoryAlgorithmSettings(
                sessionBatchSize: 20,
                maxDailyReviews: 0,
                backlogNewItemStrategy: .taste
            )
            let tastePlan = policy.planMicroSession(
                dueStates: [stale] + activeDue,
                availableNewItems: newIds,
                dailyGoal: 20,
                completedNewToday: 0,
                todayReviewedCount: 0,
                settings: tasteSettings,
                today: today
            )
            try mAssertEqual(tastePlan.staleDueCount, 1, "应识别出 1 个休眠沉睡项")
            try mAssert(tastePlan.isBacklogState, "活跃积压 29 >= 20 应触发积压态")
            try mAssertEqual(tastePlan.newItems.count, 3, "积压期微量尝鲜策略应配额 3 个新词")
            try mAssertEqual(tastePlan.dueItems.count, 17, "本组微会话复习项应为 20 - 3 = 17")

            var reviewOnlySettings = tasteSettings
            reviewOnlySettings.backlogNewItemStrategy = .reviewOnly
            let reviewOnlyPlan = policy.planMicroSession(
                dueStates: [stale] + activeDue,
                availableNewItems: newIds,
                dailyGoal: 20,
                completedNewToday: 0,
                todayReviewedCount: 0,
                settings: reviewOnlySettings,
                today: today
            )
            try mAssertEqual(reviewOnlyPlan.newItems.count, 0, "纯复习优先策略新词应为 0")
            try mAssertEqual(reviewOnlyPlan.dueItems.count, 20, "纯复习优先策略应全额排产 20 个复习")

            var cappedSettings = tasteSettings
            cappedSettings.maxDailyReviews = 10
            let cappedPlan = policy.planMicroSession(
                dueStates: activeDue,
                availableNewItems: newIds,
                dailyGoal: 20,
                completedNewToday: 0,
                todayReviewedCount: 10,
                settings: cappedSettings,
                today: today
            )
            try mAssertEqual(cappedPlan.dueItems.count, 0, "达到每日复习上限后不再排产复习项")
            try mAssertEqual(cappedPlan.newItems.count, 20, "达到复习上限后剩余容量给新词")
        }

        await run("T05: LearningScheduler 步长推进、水蛭检测与提前复习窗口") {
            let scheduler = LearningScheduler()
            let now: Int64 = 1_000_000_000

            let leechRes = scheduler.scheduleFailure(
                currentLapseCount: 4,
                stepConfig: [1, 10],
                leechThreshold: 5,
                nowMillis: now
            )
            try mAssertEqual(leechRes, .leech(totalLapses: 5), "第 5 次失败应触发 Leech")

            let passStep0 = scheduler.schedulePass(
                rating: .good,
                currentStep: 0,
                stepConfig: [1, 10],
                nowMillis: now
            )
            try mAssertEqual(passStep0, .requeue(nextStepIndex: 1, dueTimeMillis: now + 600_000, isLapse: false), "Good 应推进至 Step 1")

            let passGraduate = scheduler.schedulePass(
                rating: .good,
                currentStep: 1,
                stepConfig: [1, 10],
                nowMillis: now
            )
            try mAssertEqual(passGraduate, .graduate(rating: .good), "最后一步 Good 应毕业")

            // 提前复习容差判定
            let dueMap: [Int: Int64] = [1: now + 10 * 60_000]
            let withinWindow = scheduler.selectNextItem(
                items: [1],
                getDueTime: { dueMap[$0] ?? 0 },
                nowMillis: now,
                learnAheadLimitMillis: 20 * 60_000
            )
            if case .next(let idx, let item) = withinWindow {
                try mAssertEqual(idx, 0, "容差内应提前选出")
                try mAssertEqual(item, 1, "容差内应返回项目 1")
            } else {
                try mAssert(false, "容差内不应进入等待状态")
            }

            let outOfWindow = scheduler.selectNextItem(
                items: [1],
                getDueTime: { dueMap[$0] ?? 0 },
                nowMillis: now,
                learnAheadLimitMillis: 5 * 60_000
            )
            if case .wait(let until) = outOfWindow {
                try mAssertEqual(until, now + 10 * 60_000, "等待时间应等于卡片到期时间")
            } else {
                try mAssert(false, "超出容差应进入等待状态")
            }

            // 防连续两次立即重复
            let reordered = scheduler.reorderQueueAnkiStyle(
                items: [10, 20],
                currentIndex: 0,
                itemToRequeue: 10,
                getDueTime: { $0 == 10 ? now + 60_000 : now + 120_000 },
                nowMillis: now
            )
            try mAssertEqual(reordered, [20, 10], "队列有其他卡片时刚评完卡不应排在首位")
        }

        await run("T06: 状态模型向后兼容与埋藏字段过滤") {
            let legacyJson = """
            {"wordId": 88, "repetitionCount": 2, "stability": 4.2, "difficulty": 5.1, "interval": 4, "nextReviewDate": 20005, "type": 2, "isFavorite": true, "isSkipped": false}
            """.data(using: .utf8)!
            let decoded = try JSONDecoder().decode(WordStudyState.self, from: legacyJson)
            try mAssertEqual(decoded.buriedUntilDay, 0, "旧 JSON 无 buriedUntilDay 时应默认 0")
            try mAssertEqual(decoded.lapseCount, 0, "旧 JSON 无 lapseCount 时应默认 0")

            let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("BurialTest_\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let storage = LearningLocalStorage(storageDirectory: tempDir)

            let today = 20010
            let buriedCard = WordStudyState(
                wordId: 1,
                repetitionCount: 1,
                stability: 2.0,
                difficulty: 5.0,
                interval: 1,
                nextReviewDate: today,
                type: 2,
                buriedUntilDay: today
            )
            let activeCard = WordStudyState(
                wordId: 2,
                repetitionCount: 1,
                stability: 2.0,
                difficulty: 5.0,
                interval: 1,
                nextReviewDate: today,
                type: 2,
                buriedUntilDay: 0
            )
            try await storage.saveStudyStates([buriedCard, activeCard])
            let dueToday = try await storage.getDueStudyStates(today: today)
            try mAssertEqual(dueToday.map(\.wordId), [2], "今日埋藏卡片不应出现在今日待复习列表中")

            let dueTomorrow = try await storage.getDueStudyStates(today: today + 1)
            try mAssertEqual(dueTomorrow.map(\.wordId).sorted(), [1, 2], "明日埋藏卡片应自动回归待复习列表")
        }

        await run("T07: 水蛭冻结卡片查询与恢复清单逻辑（单词与语法）") {
            let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("LeechRecoverTest_\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let storage = LearningLocalStorage(storageDirectory: tempDir)
            let today = 20020

            let frozenWord = WordStudyState(
                wordId: 11,
                repetitionCount: 2,
                stability: 3.5,
                difficulty: 7.2,
                interval: 2,
                nextReviewDate: today,
                type: 3,
                isSkipped: true,
                lapseCount: 5
            )
            let normalWord = WordStudyState(
                wordId: 12,
                repetitionCount: 1,
                stability: 2.0,
                difficulty: 5.0,
                interval: 1,
                nextReviewDate: today,
                type: 2,
                isSkipped: false,
                lapseCount: 1
            )
            try await storage.saveStudyStates([frozenWord, normalWord])

            let skippedWords = try await storage.getSkippedStudyStates()
            try mAssertEqual(skippedWords.map(\.wordId), [11], "应仅筛选出已冻结的单词")

            try await storage.recoverLeechWord(wordId: 11)
            let skippedWordsAfter = try await storage.getSkippedStudyStates()
            try mAssert(skippedWordsAfter.isEmpty, "恢复后复学清单应清空")

            let recoveredWord = try await storage.getStudyState(wordId: 11)
            try mAssertEqual(recoveredWord?.isSkipped, false, "恢复后 isSkipped 应重置为 false")
            try mAssertEqual(recoveredWord?.lapseCount, 0, "恢复后 lapseCount 应清零")

            let dueWordsAfter = try await storage.getDueStudyStates(today: today)
            try mAssertEqual(dueWordsAfter.map(\.wordId), [11, 12], "恢复后的单词应重新进入待复习队列")

            let frozenGrammar = GrammarStudyState(
                grammarId: 21,
                repetitionCount: 1,
                stability: 2.5,
                difficulty: 6.5,
                interval: 1,
                nextReviewDate: today,
                type: 3,
                isSkipped: true,
                lapseCount: 6
            )
            try await storage.saveGrammarStudyState(frozenGrammar)
            let skippedGrammars = try await storage.getSkippedGrammarStudyStates()
            try mAssertEqual(skippedGrammars.map(\.grammarId), [21], "应仅筛选出已冻结的语法")

            try await storage.recoverLeechGrammar(grammarId: 21)
            let recoveredGrammar = try await storage.getGrammarStudyState(grammarId: 21)
            try mAssertEqual(recoveredGrammar?.isSkipped, false, "恢复后语法 isSkipped 应为 false")
            try mAssertEqual(recoveredGrammar?.lapseCount, 0, "恢复后语法 lapseCount 应清零")
        }

        await run("T08: 跨天学习中项最优先排产对齐 Android SessionLoader") {
            let policy = LearningSessionPolicy()
            let today = 20050
            let learningCard = WordStudyState(
                wordId: 500,
                repetitionCount: 0,
                stability: 0.2,
                difficulty: 6.0,
                interval: 1,
                nextReviewDate: today + 2,
                type: 1
            )
            let dueCard = WordStudyState(
                wordId: 501,
                repetitionCount: 2,
                stability: 8.0,
                difficulty: 5.0,
                interval: 8,
                nextReviewDate: today - 1,
                lastReviewedDate: today - 9,
                firstLearnedDate: today - 20,
                type: 2
            )
            let plan = policy.planMicroSession(
                dueStates: [dueCard],
                availableNewItems: [901, 902],
                dailyGoal: 20,
                completedNewToday: 0,
                todayReviewedCount: 0,
                settings: MemoryAlgorithmSettings(sessionBatchSize: 20),
                today: today,
                learningItems: [learningCard]
            )
            try mAssertEqual(plan.dueItems.map(\.wordId), [500, 501], "跨天学习中项应排在常规待复习项之前")
        }

        print("==================================================")
        print("总计: \(passed + failed), 通过: \(passed), 失败: \(failed)")
        if failed > 0 {
            exit(1)
        }
    }
}
