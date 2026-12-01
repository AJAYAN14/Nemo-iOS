import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 学习会话业务中枢（支持单词与语法双模式、微会话调度、学习阶梯、水蛭防爆与提前复习窗口）
@MainActor
@Observable
public final class LearningSessionStore {
    /// 学习会话模式
    public enum SessionMode: Sendable {
        case word
        case grammar

        public var storageKey: String {
            switch self {
            case .word: return "word"
            case .grammar: return "grammar"
            }
        }
    }

    // MARK: - 核心可观察状态
    public private(set) var mode: SessionMode = .word
    public private(set) var status: LearningSessionStatus = .loading
    public private(set) var wordsQueue: [Word] = []
    public private(set) var grammarsQueue: [Grammar] = []
    public private(set) var currentIndex: Int = 0
    public private(set) var isFlipped: Bool = false
    public private(set) var isSessionFinished: Bool = false
    public private(set) var queueCounts: QueueCountState = QueueCountState()
    public private(set) var ratingIntervals: [SRSRatingQuality: String] = [:]
    public private(set) var currentCombo: Int = 0
    public private(set) var maxCombo: Int = 0
    public private(set) var stats: LearningSessionStats? = nil

    public private(set) var totalSessionCount: Int = 0
    public private(set) var completedCount: Int = 0
    public private(set) var todayCompletedNewCount: Int = 0
    public private(set) var isPlayingAudio: Bool = false
    public private(set) var playingText: String? = nil
    public private(set) var playingAudioId: String? = nil
    public private(set) var autoRevealProgress: Double? = nil

    /// 冷却等待状态下的剩余秒数与当前生效的算法配置
    public private(set) var waitingRemainingSeconds: Int = 0
    public private(set) var algorithmSettings: MemoryAlgorithmSettings = MemoryAlgorithmConfig.load()

    // MARK: - 撤销快照模型与状态
    public struct LearningUndoSnapshot: Sendable {
        public let mode: SessionMode
        public let itemId: Int
        public let wordsQueue: [Word]
        public let grammarsQueue: [Grammar]
        public let itemQueueTypes: [LearningQueueType]
        public let currentIndex: Int
        public let completedCount: Int
        public let todayCompletedNewCount: Int
        public let totalSessionCount: Int
        public let queueCounts: QueueCountState
        public let currentCombo: Int
        public let maxCombo: Int
        public let sessionNewCount: Int
        public let sessionReviewCount: Int
        public let sessionRelearnCount: Int
        public let relearnItemIds: Set<Int>
        public let learningSteps: [Int: Int]
        public let learningDueTimes: [Int: Int64]
        public let previousWordState: WordStudyState?
        public let previousGrammarState: GrammarStudyState?
        public let dailyLearnedIncrement: Int
        public let dailyReviewedIncrement: Int
        public let dailyRecordDay: Int
    }

    public private(set) var undoSnapshot: LearningUndoSnapshot? = nil
    public var canUndo: Bool { undoSnapshot != nil }

    // MARK: - 更多操作菜单与偏好配置状态
    public var isAutoAudioEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isAutoAudioEnabled, forKey: "settings_auto_audio_enabled")
        }
    }
    public var showRatingGuide: Bool = false

    public var isShowAnswerDelayEnabled: Bool {
        get {
            let key = mode == .word ? "settings_show_answer_delay_enabled" : "settings_grammar_show_answer_delay_enabled"
            return UserDefaults.standard.bool(forKey: key)
        }
        set {
            let key = mode == .word ? "settings_show_answer_delay_enabled" : "settings_grammar_show_answer_delay_enabled"
            UserDefaults.standard.set(newValue, forKey: key)
            resetDelayCountdown()
        }
    }

    public var showAnswerDelaySeconds: Int {
        get {
            let key = mode == .word ? "settings_show_answer_delay_seconds" : "settings_grammar_show_answer_delay_seconds"
            let val = UserDefaults.standard.integer(forKey: key)
            return val > 0 ? val : 5
        }
        set {
            let key = mode == .word ? "settings_show_answer_delay_seconds" : "settings_grammar_show_answer_delay_seconds"
            UserDefaults.standard.set(newValue, forKey: key)
            resetDelayCountdown()
        }
    }

    public func setShowAnswerDelay(seconds: Int) {
        self.showAnswerDelaySeconds = seconds
        self.isShowAnswerDelayEnabled = true
        resetDelayCountdown()
    }

    public private(set) var delayRemainingSeconds: Int = 0
    private var delayTargetMillis: Int64 = 0
    private var delayTimerTask: Task<Void, Never>? = nil

    public var isAutoRevealAnswerEnabled: Bool {
        get {
            let key = mode == .word ? "settings_auto_reveal_enabled" : "settings_grammar_auto_reveal_enabled"
            return UserDefaults.standard.bool(forKey: key)
        }
        set {
            let key = mode == .word ? "settings_auto_reveal_enabled" : "settings_grammar_auto_reveal_enabled"
            UserDefaults.standard.set(newValue, forKey: key)
            scheduleAutoRevealIfNeeded()
        }
    }

    public var autoRevealSeconds: Int {
        get {
            let key = mode == .word ? "settings_auto_reveal_seconds" : "settings_grammar_auto_reveal_seconds"
            let val = UserDefaults.standard.integer(forKey: key)
            if val > 0 { return val }
            return mode == .word ? 5 : 10
        }
        set {
            let key = mode == .word ? "settings_auto_reveal_seconds" : "settings_grammar_auto_reveal_seconds"
            UserDefaults.standard.set(newValue, forKey: key)
            scheduleAutoRevealIfNeeded()
        }
    }

    public func setAutoRevealDuration(seconds: Int) {
        self.autoRevealSeconds = seconds
        self.isAutoRevealAnswerEnabled = true
        scheduleAutoRevealIfNeeded()
    }

    private var autoRevealTask: Task<Void, Never>? = nil
    private var waitingTimerTask: Task<Void, Never>? = nil
    private var activeWaitingUntilMillis: Int64 = 0

    public var isWhiteboardEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "settings_whiteboard_enabled") }
        set { UserDefaults.standard.set(newValue, forKey: "settings_whiteboard_enabled") }
    }

    public private(set) var toastBanner: LearningToastBanner? = nil
    public var toastMessage: String? { toastBanner?.message }
    private var toastTask: Task<Void, Never>? = nil

    public func showToast(_ message: String, style: LearningToastStyle = .success) {
        toastTask?.cancel()
        self.toastBanner = LearningToastBanner(message: message, style: style)
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            self?.toastBanner = nil
        }
    }

    public func resetDelayCountdown() {
        delayTimerTask?.cancel()
        delayTimerTask = nil
        guard !isFlipped, case .learning = status else {
            delayTargetMillis = 0
            delayRemainingSeconds = 0
            return
        }

        let nowMillis = LearningScheduler.currentEpochMillis()
        let currentItemId: Int? = mode == .word ? currentWord?.id : currentGrammar?.id
        let dueMillis = currentItemId.flatMap { learningDueTimes[$0] } ?? 0
        let waitMillis = dueMillis - nowMillis
        let learnAheadMs = Int64(algorithmSettings.learnAheadLimitMinutes) * 60_000
        let isCooling = waitMillis > 0 && (learnAheadMs <= 0 || waitMillis > learnAheadMs)

        let explicitTarget = isShowAnswerDelayEnabled ? nowMillis + Int64(showAnswerDelaySeconds) * 1000 : 0
        let coolingTarget = isCooling ? dueMillis : 0
        let availableAt = max(explicitTarget, coolingTarget)

        guard availableAt > nowMillis else {
            delayTargetMillis = 0
            delayRemainingSeconds = 0
            return
        }

        delayTargetMillis = availableAt
        delayRemainingSeconds = max(Int((availableAt - nowMillis + 999) / 1000), 1)
        delayTimerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled, let self = self else { return }
                let now = LearningScheduler.currentEpochMillis()
                let remain = self.delayTargetMillis - now
                if remain <= 0 {
                    self.delayRemainingSeconds = 0
                    self.delayTargetMillis = 0
                    return
                }
                self.delayRemainingSeconds = max(Int((remain + 999) / 1000), 1)
            }
        }
    }

    public func scheduleAutoRevealIfNeeded() {
        autoRevealTask?.cancel()
        autoRevealTask = nil
        guard isAutoRevealAnswerEnabled && !isFlipped && !isSessionFinished, case .learning = status else {
            autoRevealProgress = nil
            return
        }
        let totalSeconds = max(Double(autoRevealSeconds), 1.0)
        let startDate = Date()
        autoRevealProgress = 1.0

        autoRevealTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                guard !self.isFlipped && !self.isSessionFinished, case .learning = self.status else {
                    self.autoRevealProgress = nil
                    return
                }
                let elapsed = Date().timeIntervalSince(startDate)
                let remainingFraction = max(1.0 - elapsed / totalSeconds, 0.0)
                self.autoRevealProgress = remainingFraction
                if elapsed >= totalSeconds {
                    if self.delayRemainingSeconds == 0 {
                        self.autoRevealProgress = nil
                        self.revealAnswer()
                        return
                    }
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }

    // MARK: - 依赖注入与存储层
    private let dictionaryStorage: DictionaryLocalStorage
    private let learningStorage: LearningLocalStorage
    private let srsCalculator: SrsCalculatorProtocol
    private let scheduler = LearningScheduler()

    // 内部统计与阶段追踪
    private var sessionStartTime: Date = Date()
    private var accumulatedElapsedSeconds: TimeInterval = 0
    private var isTimerPaused: Bool = false
    private var sessionNewCount: Int = 0
    private var sessionReviewCount: Int = 0
    private var sessionRelearnCount: Int = 0
    private var relearnItemIds: Set<Int> = []
    private var currentDailyGoal: Int = LearningPreferencesConfig.Defaults.dailyWordGoal
    private var isBonusSession: Bool = false
    private var shouldPersistSession: Bool = false
    private var advanceTask: Task<Void, Never>?
    private var itemQueueTypes: [LearningQueueType] = []
    private var learningSteps: [Int: Int] = [:]
    private var learningDueTimes: [Int: Int64] = [:]
    private var lockedLearningDay: Int? = nil

    /// 等待状态界面展示的待巩固队列卡片数
    public var waitingPendingQueueCount: Int {
        let activeCount = queueCounts.learningCount + queueCounts.relearnCount + queueCounts.reviewCount
        return activeCount > 0 ? activeCount : remainingCount
    }

    /// 显示答案等待倒计时未结束时点击拦截反馈
    public func handleShowAnswerBlocked() {
        guard delayRemainingSeconds > 0 else { return }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        showToast("请先思考片刻（还剩 \(delayRemainingSeconds) 秒）", style: .warning)
    }

    /// 宿主页退至后台或锁屏时暂停专注计时并落盘
    public func pauseActiveTimer() {
        guard !isTimerPaused, !isSessionFinished else { return }
        if case .learning = status {
            let liveElapsed = max(Date().timeIntervalSince(sessionStartTime), 0)
            accumulatedElapsedSeconds += liveElapsed
            sessionStartTime = Date()
            isTimerPaused = true
            let day = activeLearningDay()
            Task { @MainActor [weak self] in
                await self?.persistCurrentDailyModeStats(day: day)
                await self?.persistActiveSessionSnapshot()
            }
        }
    }

    /// 宿主页返回前台时恢复专注计时并同步时间戳倒计时
    public func resumeActiveTimer() {
        guard !isSessionFinished else { return }
        if isTimerPaused {
            sessionStartTime = Date()
            isTimerPaused = false
        }
        let nowMillis = LearningScheduler.currentEpochMillis()
        if case .waiting(let untilMillis) = status {
            let remain = untilMillis - nowMillis
            if remain <= 0 {
                waitingRemainingSeconds = 0
                Task { @MainActor [weak self] in
                    await self?.resumeFromWaiting()
                }
            } else {
                waitingRemainingSeconds = max(Int((remain + 999) / 1000), 1)
            }
        } else if delayTargetMillis > 0 {
            let remain = delayTargetMillis - nowMillis
            if remain <= 0 {
                delayRemainingSeconds = 0
                delayTargetMillis = 0
            } else {
                delayRemainingSeconds = max(Int((remain + 999) / 1000), 1)
            }
        }
    }

    /// 视图销毁离开页面时清理定时器并持久化学习耗时与会话快照
    public func handleViewDisappear() {
        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        TtsSpeechService.shared.stop()

        guard shouldPersistSession, !isSessionFinished else { return }
        if !isTimerPaused {
            if case .learning = status {
                let liveElapsed = max(Date().timeIntervalSince(sessionStartTime), 0)
                accumulatedElapsedSeconds += liveElapsed
            }
            sessionStartTime = Date()
            isTimerPaused = true
        }
        let day = activeLearningDay()
        let waitingUntil = activeWaitingUntilMillis
        Task { @MainActor [weak self] in
            await self?.persistCurrentDailyModeStats(day: day)
            await self?.persistActiveSessionSnapshot(waitingUntilMillis: waitingUntil)
        }
    }

    /// 冷却期间点击去休息，累加已学耗时并保留当前断点等待状态
    public func pauseForRest() async {
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil

        if shouldPersistSession {
            if !isTimerPaused {
                let sessionElapsed = max(Date().timeIntervalSince(sessionStartTime), 0)
                accumulatedElapsedSeconds += sessionElapsed
            }
            sessionStartTime = Date()
            isTimerPaused = true
            let waitingUntil: Int64
            if case .waiting(let untilMillis) = status {
                waitingUntil = untilMillis
            } else {
                waitingUntil = 0
            }
            await persistCurrentDailyModeStats(day: activeLearningDay())
            await persistActiveSessionSnapshot(waitingUntilMillis: waitingUntil)
        }
    }

    private var learningStepsConfig: [Int] {
        MemoryAlgorithmConfig.parseSteps(algorithmSettings.learningSteps)
    }

    private var relearningStepsConfig: [Int] {
        MemoryAlgorithmConfig.parseSteps(algorithmSettings.relearningSteps)
    }

    private var currentResetHour: Int {
        LearningPreferencesConfig.learningDayResetHour()
    }

    private func activeLearningDay() -> Int {
        if let locked = lockedLearningDay {
            return locked
        }
        return LearningLocalStorage.getLearningDay(resetHour: currentResetHour)
    }

    // MARK: - 计算属性
    public var currentWord: Word? {
        guard mode == .word, currentIndex >= 0 && currentIndex < wordsQueue.count else { return nil }
        return wordsQueue[currentIndex]
    }

    public var currentGrammar: Grammar? {
        guard mode == .grammar, currentIndex >= 0 && currentIndex < grammarsQueue.count else { return nil }
        return grammarsQueue[currentIndex]
    }

    /// 当前会话中剩余待处理卡片数
    public var remainingCount: Int {
        guard !isSessionFinished else { return 0 }
        let total = mode == .word ? wordsQueue.count : grammarsQueue.count
        return max(0, total - currentIndex)
    }

    /// 进度百分比 (0.0 ~ 1.0)，常规模式与今日目标联动，加餐模式按本组队列推进
    public var progress: Double {
        if isBonusSession || !shouldPersistSession {
            guard totalSessionCount > 0 else { return 0.0 }
            if isSessionFinished || completedCount >= totalSessionCount {
                return 1.0
            }
            return min(max(Double(completedCount) / Double(totalSessionCount), 0.0), 1.0)
        }
        guard currentDailyGoal > 0 else { return 1.0 }
        return min(max(Double(todayCompletedNewCount) / Double(currentDailyGoal), 0.0), 1.0)
    }

    /// 是否已展示答案
    public var isAnswerShown: Bool { isFlipped }

    /// 当前卡片对应的徽章类型
    public var currentBadgeType: CardBadgeType {
        let currentType: LearningQueueType = currentIndex < itemQueueTypes.count ? itemQueueTypes[currentIndex] : .new
        switch currentType {
        case .new: return .new
        case .learning: return .learning
        case .review: return .review
        case .relearn: return .relearn
        }
    }

    // MARK: - 初始化
    public init(
        mode: SessionMode = .word,
        words: [Word] = [],
        grammars: [Grammar] = [],
        dictionaryStorage: DictionaryLocalStorage = .shared,
        learningStorage: LearningLocalStorage = .shared,
        srsCalculator: SrsCalculatorProtocol? = nil,
        algorithmSettings: MemoryAlgorithmSettings? = nil
    ) {
        self.mode = mode
        self.dictionaryStorage = dictionaryStorage
        self.learningStorage = learningStorage
        if let srsCalculator {
            self.srsCalculator = srsCalculator
        } else {
            let storage = learningStorage
            self.srsCalculator = SrsCalculatorImpl(
                readRetentionFromDefaults: true,
                reviewLogProvider: { limit in
                    let logs = try await storage.getRecentReviewLogs(limit: limit)
                    return logs.map { FsrsReviewLogSample(rating: $0.rating) }
                }
            )
        }
        self.algorithmSettings = algorithmSettings ?? MemoryAlgorithmConfig.load()
        self.isAutoAudioEnabled = UserDefaults.standard.object(forKey: "settings_auto_audio_enabled") as? Bool ?? true

        if mode == .word && !words.isEmpty {
            loadWords(words)
        } else if mode == .grammar && !grammars.isEmpty {
            loadGrammars(grammars)
        }
    }

    /// 便捷静态构造：供预览快速走查
    public static var mock: LearningSessionStore {
        LearningSessionStore(mode: .word, words: LearningMockData.mockWords)
    }

    public static var mockGrammar: LearningSessionStore {
        LearningSessionStore(mode: .grammar, grammars: LearningMockData.mockGrammars)
    }

    public static var mockCompleted: LearningSessionStore {
        let store = LearningSessionStore(mode: .word, words: LearningMockData.mockWords)
        store.status = .completed(stats: LearningMockData.mockStats)
        store.isSessionFinished = true
        store.stats = LearningMockData.mockStats
        store.completedCount = store.totalSessionCount
        store.queueCounts = QueueCountState(newCount: 0, learningCount: 0, reviewCount: 0, relearnCount: 0)
        return store
    }

    // MARK: - 真实数据动态抽取与流转闭环

    /// 从本地离线库与持久化存储动态抽取今日微会话队列（支持断点恢复）
    public func loadRealSessionData(
        dailyGoal: Int = LearningPreferencesConfig.Defaults.dailyWordGoal,
        mode: SessionMode = .word,
        forceNewSession: Bool = false
    ) async {
        advanceTask?.cancel()
        advanceTask = nil
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        activeWaitingUntilMillis = 0
        autoRevealTask?.cancel()
        autoRevealTask = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        delayTargetMillis = 0
        delayRemainingSeconds = 0
        undoSnapshot = nil

        self.mode = mode
        self.currentDailyGoal = dailyGoal
        self.shouldPersistSession = true
        self.isBonusSession = false
        self.status = .loading
        self.algorithmSettings = MemoryAlgorithmConfig.load()

        let today = LearningLocalStorage.getLearningDay(resetHour: currentResetHour)
        self.lockedLearningDay = today

        await restoreDailyModeStats(day: today, mode: mode)

        if !forceNewSession {
            let restored = await restoreSessionSnapshotIfAvailable(mode: mode, dailyGoal: dailyGoal, today: today)
            if restored {
                return
            }
        } else {
            try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
        }

        if mode == .word {
            await loadRealWordData(dailyGoal: dailyGoal, today: today)
        } else {
            await loadRealGrammarData(dailyGoal: dailyGoal, today: today)
        }
    }

    /// 启动今日加餐学习会话（消化积压复习或追加新内容）
    public func startBonusSession(
        count: Int,
        bonusMode: BonusStudyMode,
        mode: SessionMode
    ) async {
        advanceTask?.cancel()
        advanceTask = nil
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        undoSnapshot = nil

        self.mode = mode
        self.shouldPersistSession = true
        self.algorithmSettings = MemoryAlgorithmConfig.load()
        let today = LearningLocalStorage.getLearningDay(resetHour: currentResetHour)
        self.lockedLearningDay = today
        let unit = mode == .word ? "词" : "项"

        await restoreDailyModeStats(day: today, mode: mode)

        do {
            let policy = LearningSessionPolicy(
                fsrsAlgorithm: FsrsAlgorithm(desiredRetention: algorithmSettings.targetRetention)
            )
            let isRandom = LearningPreferencesConfig.isRandomNewContentEnabled()

            if mode == .word {
                let allWords = try await dictionaryStorage.loadWords().filter { !$0.isDelisted }
                let wordMap = Dictionary(allWords.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
                let validWordIds = Set(wordMap.keys)
                let selectedEntries: [(Word, LearningQueueType)]

                switch bonusMode {
                case .reviewBacklog:
                    let dueStates = try await learningStorage.getDueStudyStates(today: today, validWordIds: validWordIds)
                    let partition = policy.partitionOverdueItems(dueStates, today: today)
                    selectedEntries = partition.activeItems.prefix(count).compactMap { state in
                        guard let word = wordMap[state.wordId] else { return nil }
                        let queueType: LearningQueueType = state.type == SrsItemType.relearning.rawValue
                            ? .relearn
                            : (state.type == SrsItemType.learning.rawValue ? .learning : .review)
                        return (word, queueType)
                    }
                case .newItems:
                    let allStates = try await learningStorage.getAllStudyStates()
                    let unlearned = allWords.filter { word in
                        guard let state = allStates[word.id] else { return true }
                        return state.type == 0 && state.repetitionCount == 0 && !state.isSkipped && state.buriedUntilDay != today
                    }
                    let ordered = orderedUnlearnedWords(unlearned, isRandom: isRandom)
                    selectedEntries = ordered.prefix(count).map { ($0, .new) }
                }

                if selectedEntries.isEmpty {
                    let msg = bonusMode == .reviewBacklog
                        ? "当前没有积压的待复习卡片"
                        : "当前没有更多可学习的新\(unit)"
                    showToast(msg, style: .warning)
                    return
                }
                if selectedEntries.count < count {
                    let modeLabel = bonusMode == .reviewBacklog ? "复习" : "新"
                    showToast("已加载剩余可用的 \(selectedEntries.count) \(unit)\(modeLabel)内容", style: .success)
                }

                self.isBonusSession = true
                setupWordSession(
                    words: selectedEntries.map(\.0),
                    types: selectedEntries.map(\.1),
                    today: today
                )
            } else {
                let allGrammars = try await dictionaryStorage.loadGrammars().filter { !$0.isDelisted }
                let grammarMap = Dictionary(allGrammars.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
                let validGrammarIds = Set(grammarMap.keys)
                let selectedEntries: [(Grammar, LearningQueueType)]

                switch bonusMode {
                case .reviewBacklog:
                    let dueStates = try await learningStorage.getDueGrammarStudyStates(today: today, validGrammarIds: validGrammarIds)
                    let partition = policy.partitionOverdueItems(dueStates, today: today)
                    selectedEntries = partition.activeItems.prefix(count).compactMap { state in
                        guard let grammar = grammarMap[state.grammarId] else { return nil }
                        let queueType: LearningQueueType = state.type == SrsItemType.relearning.rawValue
                            ? .relearn
                            : (state.type == SrsItemType.learning.rawValue ? .learning : .review)
                        return (grammar, queueType)
                    }
                case .newItems:
                    let allStates = try await learningStorage.getAllGrammarStudyStates()
                    let unlearned = allGrammars.filter { grammar in
                        guard let state = allStates[grammar.id] else { return true }
                        return state.type == 0 && state.repetitionCount == 0 && !state.isSkipped && state.buriedUntilDay != today
                    }
                    let ordered = orderedUnlearnedGrammars(unlearned, isRandom: isRandom)
                    selectedEntries = ordered.prefix(count).map { ($0, .new) }
                }

                if selectedEntries.isEmpty {
                    let msg = bonusMode == .reviewBacklog
                        ? "当前没有积压的待复习语法"
                        : "当前没有更多可学习的新语法"
                    showToast(msg, style: .warning)
                    return
                }
                if selectedEntries.count < count {
                    let modeLabel = bonusMode == .reviewBacklog ? "复习" : "新"
                    showToast("已加载剩余可用的 \(selectedEntries.count) 项\(modeLabel)内容", style: .success)
                }

                self.isBonusSession = true
                setupGrammarSession(
                    grammars: selectedEntries.map(\.0),
                    types: selectedEntries.map(\.1),
                    today: today
                )
            }
        } catch {
            showToast("启动加餐学习失败", style: .error)
        }
    }

    private func restoreSessionSnapshotIfAvailable(
        mode: SessionMode,
        dailyGoal: Int,
        today: Int
    ) async -> Bool {
        guard let snapshot = try? await learningStorage.loadSessionSnapshot(
            modeKey: mode.storageKey,
            expectedDay: today
        ), !snapshot.itemIds.isEmpty else {
            return false
        }

        let types = snapshot.queueTypesRaw.compactMap { LearningQueueType(rawValue: $0) }
        guard types.count == snapshot.itemIds.count else {
            try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
            return false
        }

        let rawIndex = snapshot.currentIndex
        if rawIndex < 0 {
            try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
            return false
        }

        self.learningSteps = snapshot.learningSteps
        self.learningDueTimes = snapshot.learningDueTimes
        self.totalSessionCount = max(snapshot.totalSessionCount, snapshot.itemIds.count)
        self.completedCount = max(snapshot.completedCount, 0)
        self.isBonusSession = snapshot.isBonusSession
        self.currentCombo = max(self.currentCombo, 0)
        self.sessionStartTime = Date()
        self.isSessionFinished = false
        self.stats = nil
        self.isFlipped = snapshot.isAnswerShown

        let restoredCount: Int
        if mode == .word {
            guard let allWords = try? await dictionaryStorage.loadWords() else { return false }
            let wordMap = Dictionary(allWords.filter { !$0.isDelisted }.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            var restoredWords: [Word] = []
            var restoredTypes: [LearningQueueType] = []
            for (id, qType) in zip(snapshot.itemIds, types) {
                if let word = wordMap[id] {
                    restoredWords.append(word)
                    restoredTypes.append(qType)
                }
            }
            guard !restoredWords.isEmpty else {
                try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
                return false
            }
            if rawIndex >= restoredWords.count {
                try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
                finishEmptySession()
                return true
            }
            self.wordsQueue = restoredWords
            self.grammarsQueue = []
            self.itemQueueTypes = restoredTypes
            self.currentIndex = rawIndex
            restoredCount = restoredWords.count
        } else {
            guard let allGrammars = try? await dictionaryStorage.loadGrammars() else { return false }
            let grammarMap = Dictionary(allGrammars.filter { !$0.isDelisted }.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            var restoredGrammars: [Grammar] = []
            var restoredTypes: [LearningQueueType] = []
            for (id, qType) in zip(snapshot.itemIds, types) {
                if let grammar = grammarMap[id] {
                    restoredGrammars.append(grammar)
                    restoredTypes.append(qType)
                }
            }
            guard !restoredGrammars.isEmpty else {
                try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
                return false
            }
            if rawIndex >= restoredGrammars.count {
                try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
                finishEmptySession()
                return true
            }
            self.wordsQueue = []
            self.grammarsQueue = restoredGrammars
            self.itemQueueTypes = restoredTypes
            self.currentIndex = rawIndex
            restoredCount = restoredGrammars.count
        }

        let nowMillis = LearningScheduler.currentEpochMillis()
        if snapshot.waitingUntilMillis > nowMillis {
            enterWaitingState(untilMillis: snapshot.waitingUntilMillis, nowMillis: nowMillis)
        } else if snapshot.waitingUntilMillis > 0 {
            await resumeFromWaiting()
        } else if restoredCount > 0 {
            let currentId = mode == .word ? wordsQueue[currentIndex].id : grammarsQueue[currentIndex].id
            let currentDue = learningDueTimes[currentId] ?? 0
            if currentDue > nowMillis {
                if mode == .word {
                    await selectWordEntry(nowMillis: nowMillis)
                } else {
                    await selectGrammarEntry(nowMillis: nowMillis)
                }
            } else {
                recalculateQueueCounts()
                await prepareIntervalsForCurrentItem()
                self.status = .learning(isFlipped: self.isFlipped)
                if !self.isFlipped {
                    resetDelayCountdown()
                    scheduleAutoRevealIfNeeded()
                }
            }
        }
        return true
    }

    /// 对未学条目按 JLPT 进阶顺序（N5 -> N1 -> 未分级）排布；开启乱序时仅在同等级内随机打乱
    private func orderedUnlearnedItems<T>(
        _ items: [T],
        isRandom: Bool,
        levelOf: (T) -> JLPTLevel,
        idOf: (T) -> Int
    ) -> [T] {
        let grouped = Dictionary(grouping: items, by: levelOf)
        let sortedLevels = grouped.keys.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.rawValue < rhs.rawValue
        }

        var result: [T] = []
        result.reserveCapacity(items.count)
        for level in sortedLevels {
            let group = grouped[level] ?? []
            if isRandom {
                result.append(contentsOf: group.shuffled())
            } else {
                result.append(contentsOf: group.sorted { idOf($0) < idOf($1) })
            }
        }
        return result
    }

    private func orderedUnlearnedWords(_ words: [Word], isRandom: Bool) -> [Word] {
        orderedUnlearnedItems(words, isRandom: isRandom, levelOf: \.jlptLevel, idOf: \.id)
    }

    private func orderedUnlearnedGrammars(_ grammars: [Grammar], isRandom: Bool) -> [Grammar] {
        orderedUnlearnedItems(grammars, isRandom: isRandom, levelOf: \.jlptLevel, idOf: \.id)
    }

    private func restoreDailyModeStats(day: Int, mode: SessionMode) async {
        self.isTimerPaused = false
        let todayRecord = try? await learningStorage.getTodayRecord(today: day)
        self.todayCompletedNewCount = mode == .word
            ? (todayRecord?.learnedWords ?? 0)
            : (todayRecord?.learnedGrammars ?? 0)

        if let saved = try? await learningStorage.loadDailyModeStats(day: day, modeKey: mode.storageKey) {
            self.accumulatedElapsedSeconds = saved.elapsedSeconds
            self.currentCombo = saved.currentCombo
            self.maxCombo = saved.maxCombo
            self.sessionNewCount = saved.newCount
            self.sessionReviewCount = saved.reviewCount
            self.relearnItemIds = Set(saved.relearnIds)
            self.sessionRelearnCount = self.relearnItemIds.count
        } else {
            self.accumulatedElapsedSeconds = 0
            self.currentCombo = 0
            self.maxCombo = 0
            self.sessionNewCount = 0
            self.sessionReviewCount = 0
            self.relearnItemIds = []
            self.sessionRelearnCount = 0
        }
    }

    private func persistCurrentDailyModeStats(day: Int, includeLiveSessionElapsed: Bool = false) async {
        guard shouldPersistSession else { return }
        var totalElapsed = accumulatedElapsedSeconds
        if includeLiveSessionElapsed {
            let liveElapsed = max(Date().timeIntervalSince(sessionStartTime), 0)
            totalElapsed += liveElapsed
            accumulatedElapsedSeconds = totalElapsed
            sessionStartTime = Date()
        }
        let snapshot = LearningDailyModeStatsSnapshot(
            learningDay: day,
            modeKey: mode.storageKey,
            elapsedSeconds: totalElapsed,
            currentCombo: currentCombo,
            maxCombo: maxCombo,
            newCount: sessionNewCount,
            reviewCount: sessionReviewCount,
            relearnIds: Array(relearnItemIds)
        )
        try? await learningStorage.saveDailyModeStats(snapshot)
    }

    private func persistActiveSessionSnapshot(waitingUntilMillis: Int64? = nil) async {
        guard shouldPersistSession, !isSessionFinished else { return }
        let ids: [Int] = mode == .word ? wordsQueue.map(\.id) : grammarsQueue.map(\.id)
        guard !ids.isEmpty else { return }
        let snapshot = LearningSessionSnapshot(
            modeKey: mode.storageKey,
            learningDay: activeLearningDay(),
            itemIds: ids,
            queueTypesRaw: itemQueueTypes.map(\.rawValue),
            currentIndex: currentIndex,
            learningSteps: learningSteps,
            learningDueTimes: learningDueTimes,
            waitingUntilMillis: waitingUntilMillis ?? activeWaitingUntilMillis,
            isAnswerShown: isFlipped,
            totalSessionCount: totalSessionCount,
            completedCount: completedCount,
            isBonusSession: isBonusSession,
            updatedAtMillis: LearningScheduler.currentEpochMillis()
        )
        try? await learningStorage.saveSessionSnapshot(snapshot)
    }

    private func loadRealWordData(dailyGoal: Int, today: Int) async {
        do {
            let allWords = try await dictionaryStorage.loadWords().filter { !$0.isDelisted }
            if allWords.isEmpty {
                finishEmptySession()
                return
            }
            let wordMap = Dictionary(allWords.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            let validWordIds = Set(wordMap.keys)

            let allStates = try await learningStorage.getAllStudyStates()
            let learningStates = allStates.values
                .filter { state in
                    validWordIds.contains(state.wordId) &&
                    (state.type == SrsItemType.learning.rawValue || state.type == SrsItemType.relearning.rawValue) &&
                    !state.isSkipped &&
                    state.buriedUntilDay != today
                }
                .sorted {
                    if $0.lastModifiedTime != $1.lastModifiedTime {
                        return $0.lastModifiedTime < $1.lastModifiedTime
                    }
                    return $0.wordId < $1.wordId
                }
            let learningIdSet = Set(learningStates.map(\.wordId))

            let dueStates = try await learningStorage.getDueStudyStates(today: today, validWordIds: validWordIds)
                .filter { !learningIdSet.contains($0.wordId) }
            let todayRecord = try? await learningStorage.reconcileTodayStudyRecord(today: today, validWordIds: validWordIds)
            let completedNewToday = todayRecord?.learnedWords ?? 0
            let todayReviewedCount = todayRecord?.reviewedWords ?? 0
            self.todayCompletedNewCount = completedNewToday

            let isRandom = LearningPreferencesConfig.isRandomNewContentEnabled()
            let unlearnedWords = allWords.filter { word in
                guard let state = allStates[word.id] else { return true }
                return state.type == 0 && state.repetitionCount == 0 && !state.isSkipped && state.buriedUntilDay != today
            }

            let orderedNewWords = orderedUnlearnedWords(unlearnedWords, isRandom: isRandom)

            let policy = LearningSessionPolicy(
                fsrsAlgorithm: FsrsAlgorithm(desiredRetention: algorithmSettings.targetRetention)
            )
            let plan = policy.planMicroSession(
                dueStates: dueStates,
                availableNewItems: orderedNewWords,
                dailyGoal: dailyGoal,
                completedNewToday: completedNewToday,
                todayReviewedCount: todayReviewedCount,
                settings: algorithmSettings,
                today: today,
                learningItems: learningStates
            )

            let dueEntries: [(Word, LearningQueueType)] = plan.dueItems.compactMap { state in
                guard let word = wordMap[state.wordId] else { return nil }
                let queueType: LearningQueueType
                if state.type == SrsItemType.relearning.rawValue {
                    queueType = .relearn
                } else if state.type == SrsItemType.learning.rawValue {
                    queueType = .learning
                } else {
                    queueType = .review
                }
                return (word, queueType)
            }

            let newEntries: [(Word, LearningQueueType)] = plan.newItems.map { ($0, .new) }
            let mixedEntries = policy.mixSessionItems(dueItems: dueEntries, newItems: newEntries)

            if mixedEntries.isEmpty {
                finishEmptySession()
                return
            }

            setupWordSession(
                words: mixedEntries.map(\.0),
                types: mixedEntries.map(\.1),
                today: today
            )
        } catch {
            finishEmptySession()
        }
    }

    private func loadRealGrammarData(dailyGoal: Int, today: Int) async {
        do {
            let allGrammars = try await dictionaryStorage.loadGrammars().filter { !$0.isDelisted }
            if allGrammars.isEmpty {
                finishEmptySession()
                return
            }
            let grammarMap = Dictionary(allGrammars.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            let validGrammarIds = Set(grammarMap.keys)

            let allStates = try await learningStorage.getAllGrammarStudyStates()
            let learningStates = allStates.values
                .filter { state in
                    validGrammarIds.contains(state.grammarId) &&
                    (state.type == SrsItemType.learning.rawValue || state.type == SrsItemType.relearning.rawValue) &&
                    !state.isSkipped &&
                    state.buriedUntilDay != today
                }
                .sorted {
                    if $0.lastModifiedTime != $1.lastModifiedTime {
                        return $0.lastModifiedTime < $1.lastModifiedTime
                    }
                    return $0.grammarId < $1.grammarId
                }
            let learningIdSet = Set(learningStates.map(\.grammarId))

            let dueStates = try await learningStorage.getDueGrammarStudyStates(today: today, validGrammarIds: validGrammarIds)
                .filter { !learningIdSet.contains($0.grammarId) }
            let todayRecord = try? await learningStorage.reconcileTodayStudyRecord(today: today, validGrammarIds: validGrammarIds)
            let completedNewToday = todayRecord?.learnedGrammars ?? 0
            let todayReviewedCount = todayRecord?.reviewedGrammars ?? 0
            self.todayCompletedNewCount = completedNewToday

            let isRandom = LearningPreferencesConfig.isRandomNewContentEnabled()
            let unlearnedGrammars = allGrammars.filter { grammar in
                guard let state = allStates[grammar.id] else { return true }
                return state.type == 0 && state.repetitionCount == 0 && !state.isSkipped && state.buriedUntilDay != today
            }

            let orderedNewGrammars = orderedUnlearnedGrammars(unlearnedGrammars, isRandom: isRandom)

            let policy = LearningSessionPolicy(
                fsrsAlgorithm: FsrsAlgorithm(desiredRetention: algorithmSettings.targetRetention)
            )
            let plan = policy.planMicroSession(
                dueStates: dueStates,
                availableNewItems: orderedNewGrammars,
                dailyGoal: dailyGoal,
                completedNewToday: completedNewToday,
                todayReviewedCount: todayReviewedCount,
                settings: algorithmSettings,
                today: today,
                learningItems: learningStates
            )

            let dueEntries: [(Grammar, LearningQueueType)] = plan.dueItems.compactMap { state in
                guard let grammar = grammarMap[state.grammarId] else { return nil }
                let queueType: LearningQueueType
                if state.type == SrsItemType.relearning.rawValue {
                    queueType = .relearn
                } else if state.type == SrsItemType.learning.rawValue {
                    queueType = .learning
                } else {
                    queueType = .review
                }
                return (grammar, queueType)
            }

            let newEntries: [(Grammar, LearningQueueType)] = plan.newItems.map { ($0, .new) }
            let mixedEntries = policy.mixSessionItems(dueItems: dueEntries, newItems: newEntries)

            if mixedEntries.isEmpty {
                finishEmptySession()
                return
            }

            setupGrammarSession(
                grammars: mixedEntries.map(\.0),
                types: mixedEntries.map(\.1),
                today: today
            )
        } catch {
            finishEmptySession()
        }
    }

    /// 会话无可用数据时优雅进入完成结算看板
    private func finishEmptySession() {
        self.wordsQueue = []
        self.grammarsQueue = []
        self.itemQueueTypes = []
        self.learningSteps = [:]
        self.learningDueTimes = [:]
        self.totalSessionCount = 0
        self.completedCount = 0
        self.currentIndex = 0
        self.isFlipped = false
        self.isSessionFinished = true
        self.queueCounts = QueueCountState()

        if shouldPersistSession {
            Task { @MainActor [weak self] in
                guard let self else { return }
                try? await self.learningStorage.clearSessionSnapshot(modeKey: self.mode.storageKey)
                await self.buildAndApplyFinalStats(totalCountOverride: nil)
            }
        } else {
            let emptyStats = LearningSessionStats(
                totalLearnedCount: 0,
                newCount: 0,
                reviewCount: 0,
                relearnCount: 0,
                maxCombo: 0,
                durationSeconds: 0,
                dailyStreak: 0,
                finishScenario: .empty
            )
            self.stats = emptyStats
            self.status = .completed(stats: emptyStats)
        }
    }

    private func setupWordSession(words: [Word], types: [LearningQueueType], today: Int) {
        self.lockedLearningDay = today
        self.wordsQueue = words
        self.grammarsQueue = []
        self.itemQueueTypes = types
        self.learningSteps = [:]
        self.learningDueTimes = [:]
        self.totalSessionCount = words.count
        self.completedCount = 0
        self.currentIndex = 0
        self.isFlipped = false
        self.isSessionFinished = false
        self.sessionStartTime = Date()
        if !shouldPersistSession {
            self.accumulatedElapsedSeconds = 0
            self.currentCombo = 0
            self.maxCombo = 0
            self.sessionNewCount = 0
            self.sessionReviewCount = 0
            self.sessionRelearnCount = 0
            self.relearnItemIds = []
        }
        self.stats = nil
        self.waitingRemainingSeconds = 0

        recalculateQueueCounts()

        Task { @MainActor in
            await prepareIntervalsForCurrentItem()
            self.status = .learning(isFlipped: false)
            self.resetDelayCountdown()
            self.scheduleAutoRevealIfNeeded()
            await self.persistActiveSessionSnapshot()
        }
    }

    private func setupGrammarSession(grammars: [Grammar], types: [LearningQueueType], today: Int) {
        self.lockedLearningDay = today
        self.wordsQueue = []
        self.grammarsQueue = grammars
        self.itemQueueTypes = types
        self.learningSteps = [:]
        self.learningDueTimes = [:]
        self.totalSessionCount = grammars.count
        self.completedCount = 0
        self.currentIndex = 0
        self.isFlipped = false
        self.isSessionFinished = false
        self.sessionStartTime = Date()
        if !shouldPersistSession {
            self.accumulatedElapsedSeconds = 0
            self.currentCombo = 0
            self.maxCombo = 0
            self.sessionNewCount = 0
            self.sessionReviewCount = 0
            self.sessionRelearnCount = 0
            self.relearnItemIds = []
        }
        self.stats = nil
        self.waitingRemainingSeconds = 0

        recalculateQueueCounts()

        Task { @MainActor in
            await prepareIntervalsForCurrentItem()
            self.status = .learning(isFlipped: false)
            self.resetDelayCountdown()
            self.scheduleAutoRevealIfNeeded()
            await self.persistActiveSessionSnapshot()
        }
    }

    private func recalculateQueueCounts() {
        var newCount = 0
        var learningCount = 0
        var reviewCount = 0
        var relearnCount = 0
        let start = max(0, currentIndex)
        if start < itemQueueTypes.count {
            for idx in start..<itemQueueTypes.count {
                switch itemQueueTypes[idx] {
                case .new: newCount += 1
                case .learning: learningCount += 1
                case .review: reviewCount += 1
                case .relearn: relearnCount += 1
                }
            }
        }
        self.queueCounts = QueueCountState(
            newCount: newCount,
            learningCount: learningCount,
            reviewCount: reviewCount,
            relearnCount: relearnCount
        )
    }

    // MARK: - 意图方法

    public func loadWords(_ words: [Word]) {
        advanceTask?.cancel()
        advanceTask = nil
        self.shouldPersistSession = false
        self.isBonusSession = false
        self.mode = .word
        setupWordSession(
            words: words,
            types: Array(repeating: .new, count: words.count),
            today: activeLearningDay()
        )
    }

    public func loadGrammars(_ grammars: [Grammar]) {
        advanceTask?.cancel()
        advanceTask = nil
        self.shouldPersistSession = false
        self.isBonusSession = false
        self.mode = .grammar
        setupGrammarSession(
            grammars: grammars,
            types: Array(repeating: .new, count: grammars.count),
            today: activeLearningDay()
        )
    }

    public func restartSession() {
        advanceTask?.cancel()
        advanceTask = nil
        let fallbackGoal = mode == .word
            ? LearningPreferencesConfig.dailyWordGoal()
            : LearningPreferencesConfig.dailyGrammarGoal()
        Task { @MainActor in
            await loadRealSessionData(
                dailyGoal: currentDailyGoal > 0 ? currentDailyGoal : fallbackGoal,
                mode: mode,
                forceNewSession: true
            )
        }
    }

    public func flipCard() {
        guard case .learning = status else { return }
        if !isFlipped && delayRemainingSeconds > 0 {
            handleShowAnswerBlocked()
            return
        }
        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        delayTargetMillis = 0
        delayRemainingSeconds = 0

        withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
            self.isFlipped.toggle()
            self.status = .learning(isFlipped: self.isFlipped)
        }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif

        if isFlipped && isAutoAudioEnabled && mode == .word, let word = currentWord {
            speakWord(word)
        }

        if shouldPersistSession {
            Task { @MainActor [weak self] in
                await self?.persistActiveSessionSnapshot()
            }
        }
    }

    public func revealAnswer() {
        guard !isFlipped else { return }
        if delayRemainingSeconds > 0 {
            handleShowAnswerBlocked()
            return
        }
        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        flipCard()
    }

    public func submitRating(_ quality: SRSRatingQuality) {
        guard case .learning = status else { return }

        TtsSpeechService.shared.stop()
        isPlayingAudio = false
        playingText = nil
        playingAudioId = nil

        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        delayTargetMillis = 0
        delayRemainingSeconds = 0
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        activeWaitingUntilMillis = 0

        advanceTask?.cancel()
        advanceTask = nil

        triggerHaptic(for: quality)
        playRatingSound(for: quality)
        status = .processing

        advanceTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.processRating(quality)
        }
    }

    private func playRatingSound(for quality: SRSRatingQuality) {
        switch quality {
        case .again:
            SoundEffectService.shared.play(.other)
        case .hard:
            SoundEffectService.shared.play(.hard)
        case .good:
            SoundEffectService.shared.play(.good)
        case .easy:
            SoundEffectService.shared.play(.easy)
        }
    }

    private func processRating(_ quality: SRSRatingQuality) async {
        let today = activeLearningDay()
        let currentType: LearningQueueType = currentIndex < itemQueueTypes.count ? itemQueueTypes[currentIndex] : .new

        if mode == .word, let word = currentWord {
            let previousState = try? await learningStorage.getStudyState(wordId: word.id)
            let preRatingSnapshot = makeUndoSnapshot(
                itemId: word.id,
                previousWordState: previousState,
                previousGrammarState: nil,
                day: today
            )
            var state = previousState ?? WordStudyState.newCard(wordId: word.id)
            let isNewCard = state.repetitionCount == 0
            let currentStep = learningSteps[word.id]
            let isLearningMode = isNewCard || currentStep != nil

            var learnedDelta = 0
            var reviewedDelta = 0

            switch quality {
            case .again:
                currentCombo = 0
                if !isNewCard {
                    relearnItemIds.insert(word.id)
                    sessionRelearnCount = relearnItemIds.count
                }
                let srsResult = srsCalculator.calculate(item: state, ratingQuality: .again, today: today, itemId: word.id)
                state.update(with: srsResult)
                state.type = isNewCard ? SrsItemType.learning.rawValue : SrsItemType.relearning.rawValue
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()

                let stepConfig = isNewCard ? learningStepsConfig : relearningStepsConfig
                let schedule = scheduler.scheduleFailure(
                    currentLapseCount: state.lapseCount,
                    stepConfig: stepConfig,
                    leechThreshold: algorithmSettings.leechThreshold
                )

                switch schedule {
                case .leech(let totalLapses):
                    learningSteps.removeValue(forKey: word.id)
                    learningDueTimes.removeValue(forKey: word.id)
                    if algorithmSettings.leechAction == .buryToday {
                        state.buriedUntilDay = today
                        showToast("已埋藏顽固卡片: \(word.japanese) (今日不再出现)", style: .warning)
                    } else {
                        state.isSkipped = true
                        showToast("已冻结顽固卡片: \(word.japanese) (累计遗忘 \(totalLapses) 次)", style: .error)
                    }
                    try? await learningStorage.saveStudyState(state)
                    commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 0)
                    await persistCurrentDailyModeStats(day: today)
                    await removeCurrentWordAndSelectNext()

                case .requeue(let nextStep, let dueMillis, _):
                    state.lapseCount += 1
                    try? await learningStorage.saveStudyState(state)
                    if !isNewCard {
                        try? await learningStorage.recordTodayActivity(itemId: word.id, isWord: true, isWrong: true, day: today)
                    }

                    learningSteps[word.id] = nextStep
                    learningDueTimes[word.id] = dueMillis
                    commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 0)
                    await persistCurrentDailyModeStats(day: today)
                    await requeueCurrentWordAndSelectNext(
                        updatedType: isNewCard ? .learning : .relearn
                    )

                case .graduate:
                    break
                }

            case .hard, .good:
                currentCombo += 1
                maxCombo = max(maxCombo, currentCombo)

                if isLearningMode {
                    let stepConfig = isNewCard ? learningStepsConfig : relearningStepsConfig
                    let schedule = scheduler.schedulePass(
                        rating: quality,
                        currentStep: currentStep ?? 0,
                        stepConfig: stepConfig
                    )
                    switch schedule {
                    case .requeue(let nextStep, let dueMillis, _):
                        if isNewCard || state.type == 0 {
                            state.type = SrsItemType.learning.rawValue
                        }
                        state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                        try? await learningStorage.saveStudyState(state)
                        learningSteps[word.id] = nextStep
                        learningDueTimes[word.id] = dueMillis
                        commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 0)
                        await persistCurrentDailyModeStats(day: today)
                        await requeueCurrentWordAndSelectNext(
                            updatedType: isNewCard ? .learning : currentType
                        )

                    case .graduate:
                        learningSteps.removeValue(forKey: word.id)
                        learningDueTimes.removeValue(forKey: word.id)
                        if !isNewCard {
                            let safeInterval = max(state.interval, 1)
                            state.type = SrsItemType.review.rawValue
                            state.interval = safeInterval
                            state.repetitionCount += 1
                            state.lastReviewedDate = today
                            state.nextReviewDate = today + safeInterval
                            reviewedDelta = 1
                            sessionReviewCount += 1
                        } else {
                            let srsResult = srsCalculator.calculate(item: state, ratingQuality: quality, today: today, itemId: word.id)
                            state.update(with: srsResult)
                            state.type = SrsItemType.review.rawValue
                            learnedDelta = 1
                            sessionNewCount += 1
                            todayCompletedNewCount += 1
                        }
                        state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                        completedCount += 1
                        try? await learningStorage.saveStudyState(state)
                        try? await learningStorage.recordDailyStudy(
                            learnedWordsIncrement: learnedDelta,
                            reviewedWordsIncrement: reviewedDelta,
                            learnedGrammarsIncrement: 0,
                            reviewedGrammarsIncrement: 0,
                            date: today
                        )
                        if !isNewCard {
                            await recordReviewGraduationLogs(
                                itemId: word.id,
                                isWord: true,
                                previousLastReviewedDate: previousState?.lastReviewedDate,
                                quality: quality,
                                today: today
                            )
                        }
                        commitUndoSnapshot(preRatingSnapshot, learnedDelta: learnedDelta, reviewedDelta: reviewedDelta)
                        await persistCurrentDailyModeStats(day: today)
                        await removeCurrentWordAndSelectNext()

                    case .leech:
                        break
                    }
                } else {
                    sessionReviewCount += 1
                    reviewedDelta = 1
                    completedCount += 1
                    let srsResult = srsCalculator.calculate(item: state, ratingQuality: quality, today: today, itemId: word.id)
                    state.update(with: srsResult)
                    state.type = SrsItemType.review.rawValue
                    state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                    try? await learningStorage.saveStudyState(state)
                    try? await learningStorage.recordDailyStudy(
                        learnedWordsIncrement: 0,
                        reviewedWordsIncrement: 1,
                        learnedGrammarsIncrement: 0,
                        reviewedGrammarsIncrement: 0,
                        date: today
                    )
                    await recordReviewGraduationLogs(
                        itemId: word.id,
                        isWord: true,
                        previousLastReviewedDate: previousState?.lastReviewedDate,
                        quality: quality,
                        today: today
                    )
                    commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 1)
                    await persistCurrentDailyModeStats(day: today)
                    await removeCurrentWordAndSelectNext()
                }

            case .easy:
                currentCombo += 1
                maxCombo = max(maxCombo, currentCombo)
                learningSteps.removeValue(forKey: word.id)
                learningDueTimes.removeValue(forKey: word.id)

                if isNewCard {
                    learnedDelta = 1
                    sessionNewCount += 1
                    todayCompletedNewCount += 1
                } else {
                    reviewedDelta = 1
                    sessionReviewCount += 1
                }
                completedCount += 1

                let srsResult = srsCalculator.calculate(item: state, ratingQuality: .easy, today: today, itemId: word.id)
                state.update(with: srsResult)
                state.type = SrsItemType.review.rawValue
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                try? await learningStorage.saveStudyState(state)
                try? await learningStorage.recordDailyStudy(
                    learnedWordsIncrement: learnedDelta,
                    reviewedWordsIncrement: reviewedDelta,
                    learnedGrammarsIncrement: 0,
                    reviewedGrammarsIncrement: 0,
                    date: today
                )
                if !isNewCard {
                    await recordReviewGraduationLogs(
                        itemId: word.id,
                        isWord: true,
                        previousLastReviewedDate: previousState?.lastReviewedDate,
                        quality: quality,
                        today: today
                    )
                }
                commitUndoSnapshot(preRatingSnapshot, learnedDelta: learnedDelta, reviewedDelta: reviewedDelta)
                await persistCurrentDailyModeStats(day: today)
                await removeCurrentWordAndSelectNext()
            }
        } else if mode == .grammar, let grammar = currentGrammar {
            let previousState = try? await learningStorage.getGrammarStudyState(grammarId: grammar.id)
            let preRatingSnapshot = makeUndoSnapshot(
                itemId: grammar.id,
                previousWordState: nil,
                previousGrammarState: previousState,
                day: today
            )
            var state = previousState ?? GrammarStudyState.newCard(grammarId: grammar.id)
            let isNewCard = state.repetitionCount == 0
            let currentStep = learningSteps[grammar.id]
            let isLearningMode = isNewCard || currentStep != nil

            var learnedDelta = 0
            var reviewedDelta = 0

            switch quality {
            case .again:
                currentCombo = 0
                if !isNewCard {
                    relearnItemIds.insert(grammar.id)
                    sessionRelearnCount = relearnItemIds.count
                }
                let srsResult = srsCalculator.calculate(item: state, ratingQuality: .again, today: today, itemId: grammar.id)
                state.update(with: srsResult)
                state.type = isNewCard ? SrsItemType.learning.rawValue : SrsItemType.relearning.rawValue
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()

                let stepConfig = isNewCard ? learningStepsConfig : relearningStepsConfig
                let schedule = scheduler.scheduleFailure(
                    currentLapseCount: state.lapseCount,
                    stepConfig: stepConfig,
                    leechThreshold: algorithmSettings.leechThreshold
                )

                switch schedule {
                case .leech(let totalLapses):
                    learningSteps.removeValue(forKey: grammar.id)
                    learningDueTimes.removeValue(forKey: grammar.id)
                    if algorithmSettings.leechAction == .buryToday {
                        state.buriedUntilDay = today
                        showToast("已埋藏顽固卡片: \(grammar.title) (今日不再出现)", style: .warning)
                    } else {
                        state.isSkipped = true
                        showToast("已冻结顽固卡片: \(grammar.title) (累计遗忘 \(totalLapses) 次)", style: .error)
                    }
                    try? await learningStorage.saveGrammarStudyState(state)
                    commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 0)
                    await persistCurrentDailyModeStats(day: today)
                    await removeCurrentGrammarAndSelectNext()

                case .requeue(let nextStep, let dueMillis, _):
                    state.lapseCount += 1
                    try? await learningStorage.saveGrammarStudyState(state)
                    if !isNewCard {
                        try? await learningStorage.recordTodayActivity(itemId: grammar.id, isWord: false, isWrong: true, day: today)
                    }

                    learningSteps[grammar.id] = nextStep
                    learningDueTimes[grammar.id] = dueMillis
                    commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 0)
                    await persistCurrentDailyModeStats(day: today)
                    await requeueCurrentGrammarAndSelectNext(
                        updatedType: isNewCard ? .learning : .relearn
                    )

                case .graduate:
                    break
                }

            case .hard, .good:
                currentCombo += 1
                maxCombo = max(maxCombo, currentCombo)

                if isLearningMode {
                    let stepConfig = isNewCard ? learningStepsConfig : relearningStepsConfig
                    let schedule = scheduler.schedulePass(
                        rating: quality,
                        currentStep: currentStep ?? 0,
                        stepConfig: stepConfig
                    )
                    switch schedule {
                    case .requeue(let nextStep, let dueMillis, _):
                        if isNewCard || state.type == 0 {
                            state.type = SrsItemType.learning.rawValue
                        }
                        state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                        try? await learningStorage.saveGrammarStudyState(state)
                        learningSteps[grammar.id] = nextStep
                        learningDueTimes[grammar.id] = dueMillis
                        commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 0)
                        await persistCurrentDailyModeStats(day: today)
                        await requeueCurrentGrammarAndSelectNext(
                            updatedType: isNewCard ? .learning : currentType
                        )

                    case .graduate:
                        learningSteps.removeValue(forKey: grammar.id)
                        learningDueTimes.removeValue(forKey: grammar.id)
                        if !isNewCard {
                            let safeInterval = max(state.interval, 1)
                            state.type = SrsItemType.review.rawValue
                            state.interval = safeInterval
                            state.repetitionCount += 1
                            state.lastReviewedDate = today
                            state.nextReviewDate = today + safeInterval
                            reviewedDelta = 1
                            sessionReviewCount += 1
                        } else {
                            let srsResult = srsCalculator.calculate(item: state, ratingQuality: quality, today: today, itemId: grammar.id)
                            state.update(with: srsResult)
                            state.type = SrsItemType.review.rawValue
                            learnedDelta = 1
                            sessionNewCount += 1
                            todayCompletedNewCount += 1
                        }
                        state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                        completedCount += 1
                        try? await learningStorage.saveGrammarStudyState(state)
                        try? await learningStorage.recordDailyStudy(
                            learnedWordsIncrement: 0,
                            reviewedWordsIncrement: 0,
                            learnedGrammarsIncrement: learnedDelta,
                            reviewedGrammarsIncrement: reviewedDelta,
                            date: today
                        )
                        if !isNewCard {
                            await recordReviewGraduationLogs(
                                itemId: grammar.id,
                                isWord: false,
                                previousLastReviewedDate: previousState?.lastReviewedDate,
                                quality: quality,
                                today: today
                            )
                        }
                        commitUndoSnapshot(preRatingSnapshot, learnedDelta: learnedDelta, reviewedDelta: reviewedDelta)
                        await persistCurrentDailyModeStats(day: today)
                        await removeCurrentGrammarAndSelectNext()

                    case .leech:
                        break
                    }
                } else {
                    sessionReviewCount += 1
                    reviewedDelta = 1
                    completedCount += 1
                    let srsResult = srsCalculator.calculate(item: state, ratingQuality: quality, today: today, itemId: grammar.id)
                    state.update(with: srsResult)
                    state.type = SrsItemType.review.rawValue
                    state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                    try? await learningStorage.saveGrammarStudyState(state)
                    try? await learningStorage.recordDailyStudy(
                        learnedWordsIncrement: 0,
                        reviewedWordsIncrement: 0,
                        learnedGrammarsIncrement: 0,
                        reviewedGrammarsIncrement: 1,
                        date: today
                    )
                    await recordReviewGraduationLogs(
                        itemId: grammar.id,
                        isWord: false,
                        previousLastReviewedDate: previousState?.lastReviewedDate,
                        quality: quality,
                        today: today
                    )
                    commitUndoSnapshot(preRatingSnapshot, learnedDelta: 0, reviewedDelta: 1)
                    await persistCurrentDailyModeStats(day: today)
                    await removeCurrentGrammarAndSelectNext()
                }

            case .easy:
                currentCombo += 1
                maxCombo = max(maxCombo, currentCombo)
                learningSteps.removeValue(forKey: grammar.id)
                learningDueTimes.removeValue(forKey: grammar.id)

                if isNewCard {
                    learnedDelta = 1
                    sessionNewCount += 1
                    todayCompletedNewCount += 1
                } else {
                    reviewedDelta = 1
                    sessionReviewCount += 1
                }
                completedCount += 1

                let srsResult = srsCalculator.calculate(item: state, ratingQuality: .easy, today: today, itemId: grammar.id)
                state.update(with: srsResult)
                state.type = SrsItemType.review.rawValue
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                try? await learningStorage.saveGrammarStudyState(state)
                try? await learningStorage.recordDailyStudy(
                    learnedWordsIncrement: 0,
                    reviewedWordsIncrement: 0,
                    learnedGrammarsIncrement: learnedDelta,
                    reviewedGrammarsIncrement: reviewedDelta,
                    date: today
                )
                if !isNewCard {
                    await recordReviewGraduationLogs(
                        itemId: grammar.id,
                        isWord: false,
                        previousLastReviewedDate: previousState?.lastReviewedDate,
                        quality: quality,
                        today: today
                    )
                }
                commitUndoSnapshot(preRatingSnapshot, learnedDelta: learnedDelta, reviewedDelta: reviewedDelta)
                await persistCurrentDailyModeStats(day: today)
                await removeCurrentGrammarAndSelectNext()
            }
        }
    }

    private func recordReviewGraduationLogs(
        itemId: Int,
        isWord: Bool,
        previousLastReviewedDate: Int?,
        quality: SRSRatingQuality,
        today: Int
    ) async {
        guard shouldPersistSession else { return }
        let actualInterval: Int
        if let lastDate = previousLastReviewedDate, lastDate > 0 {
            actualInterval = max(today - lastDate, 0)
        } else {
            actualInterval = 0
        }
        let log = ReviewLogRecord(
            itemId: itemId,
            itemType: isWord ? "word" : "grammar",
            reviewTimestampMillis: LearningScheduler.currentEpochMillis(),
            intervalDays: actualInterval,
            rating: quality.rawValue
        )
        try? await learningStorage.appendReviewLog(log)
        try? await learningStorage.recordTodayActivity(
            itemId: itemId,
            isWord: isWord,
            isWrong: quality.rawValue <= 2,
            day: today
        )
        srsCalculator.notifyReviewCompleted()
    }

    // MARK: - 队列重排与时间感知选择

    private struct QueuedWordEntry: Equatable, Sendable {
        let word: Word
        let queueType: LearningQueueType
    }

    private struct QueuedGrammarEntry: Equatable, Sendable {
        let grammar: Grammar
        let queueType: LearningQueueType
    }

    private func requeueCurrentWordAndSelectNext(updatedType: LearningQueueType) async {
        guard currentIndex >= 0 && currentIndex < wordsQueue.count else {
            await finishSession()
            return
        }
        let entries = zip(wordsQueue, itemQueueTypes).map { QueuedWordEntry(word: $0.0, queueType: $0.1) }
        let targetEntry = QueuedWordEntry(word: wordsQueue[currentIndex], queueType: updatedType)
        let nowMillis = LearningScheduler.currentEpochMillis()

        let reordered = scheduler.reorderQueueAnkiStyle(
            items: entries,
            currentIndex: currentIndex,
            itemToRequeue: targetEntry,
            getDueTime: { self.learningDueTimes[$0.word.id] ?? 0 },
            nowMillis: nowMillis
        )
        wordsQueue = reordered.map(\.word)
        itemQueueTypes = reordered.map(\.queueType)
        await selectWordEntry(nowMillis: nowMillis)
    }

    private func removeCurrentWordAndSelectNext() async {
        if currentIndex >= 0 && currentIndex < wordsQueue.count {
            wordsQueue.remove(at: currentIndex)
        }
        if currentIndex >= 0 && currentIndex < itemQueueTypes.count {
            itemQueueTypes.remove(at: currentIndex)
        }

        let nowMillis = LearningScheduler.currentEpochMillis()
        let entries = zip(wordsQueue, itemQueueTypes).map { QueuedWordEntry(word: $0.0, queueType: $0.1) }
        let sorted = scheduler.sortAnkiStyle(
            items: entries,
            getDueTime: { self.learningDueTimes[$0.word.id] ?? 0 },
            nowMillis: nowMillis
        )
        wordsQueue = sorted.map(\.word)
        itemQueueTypes = sorted.map(\.queueType)
        await selectWordEntry(nowMillis: nowMillis)
    }

    private func selectWordEntry(nowMillis: Int64) async {
        let entries = zip(wordsQueue, itemQueueTypes).map { QueuedWordEntry(word: $0.0, queueType: $0.1) }
        let learnAheadMs = Int64(algorithmSettings.learnAheadLimitMinutes) * 60_000
        let selection = scheduler.selectNextItem(
            items: entries,
            getDueTime: { self.learningDueTimes[$0.word.id] ?? 0 },
            nowMillis: nowMillis,
            learnAheadLimitMillis: learnAheadMs,
            preferredIndex: 0
        )

        switch selection {
        case .empty:
            await finishSession()
        case .wait(let untilMillis):
            enterWaitingState(untilMillis: untilMillis, nowMillis: nowMillis)
        case .next(let idx, let entry):
            if (learningDueTimes[entry.word.id] ?? 0) > nowMillis {
                learningDueTimes.removeValue(forKey: entry.word.id)
            }
            activeWaitingUntilMillis = 0
            currentIndex = idx
            isFlipped = false
            waitingRemainingSeconds = 0
            recalculateQueueCounts()
            await prepareIntervalsForCurrentItem()
            status = .learning(isFlipped: false)
            resetDelayCountdown()
            scheduleAutoRevealIfNeeded()
            await persistActiveSessionSnapshot()
        }
    }

    private func requeueCurrentGrammarAndSelectNext(updatedType: LearningQueueType) async {
        guard currentIndex >= 0 && currentIndex < grammarsQueue.count else {
            await finishSession()
            return
        }
        let entries = zip(grammarsQueue, itemQueueTypes).map { QueuedGrammarEntry(grammar: $0.0, queueType: $0.1) }
        let targetEntry = QueuedGrammarEntry(grammar: grammarsQueue[currentIndex], queueType: updatedType)
        let nowMillis = LearningScheduler.currentEpochMillis()

        let reordered = scheduler.reorderQueueAnkiStyle(
            items: entries,
            currentIndex: currentIndex,
            itemToRequeue: targetEntry,
            getDueTime: { self.learningDueTimes[$0.grammar.id] ?? 0 },
            nowMillis: nowMillis
        )
        grammarsQueue = reordered.map(\.grammar)
        itemQueueTypes = reordered.map(\.queueType)
        await selectGrammarEntry(nowMillis: nowMillis)
    }

    private func removeCurrentGrammarAndSelectNext() async {
        if currentIndex >= 0 && currentIndex < grammarsQueue.count {
            grammarsQueue.remove(at: currentIndex)
        }
        if currentIndex >= 0 && currentIndex < itemQueueTypes.count {
            itemQueueTypes.remove(at: currentIndex)
        }

        let nowMillis = LearningScheduler.currentEpochMillis()
        let entries = zip(grammarsQueue, itemQueueTypes).map { QueuedGrammarEntry(grammar: $0.0, queueType: $0.1) }
        let sorted = scheduler.sortAnkiStyle(
            items: entries,
            getDueTime: { self.learningDueTimes[$0.grammar.id] ?? 0 },
            nowMillis: nowMillis
        )
        grammarsQueue = sorted.map(\.grammar)
        itemQueueTypes = sorted.map(\.queueType)
        await selectGrammarEntry(nowMillis: nowMillis)
    }

    private func selectGrammarEntry(nowMillis: Int64) async {
        let entries = zip(grammarsQueue, itemQueueTypes).map { QueuedGrammarEntry(grammar: $0.0, queueType: $0.1) }
        let learnAheadMs = Int64(algorithmSettings.learnAheadLimitMinutes) * 60_000
        let selection = scheduler.selectNextItem(
            items: entries,
            getDueTime: { self.learningDueTimes[$0.grammar.id] ?? 0 },
            nowMillis: nowMillis,
            learnAheadLimitMillis: learnAheadMs,
            preferredIndex: 0
        )

        switch selection {
        case .empty:
            await finishSession()
        case .wait(let untilMillis):
            enterWaitingState(untilMillis: untilMillis, nowMillis: nowMillis)
        case .next(let idx, let entry):
            if (learningDueTimes[entry.grammar.id] ?? 0) > nowMillis {
                learningDueTimes.removeValue(forKey: entry.grammar.id)
            }
            activeWaitingUntilMillis = 0
            currentIndex = idx
            isFlipped = false
            waitingRemainingSeconds = 0
            recalculateQueueCounts()
            await prepareIntervalsForCurrentItem()
            status = .learning(isFlipped: false)
            resetDelayCountdown()
            scheduleAutoRevealIfNeeded()
            await persistActiveSessionSnapshot()
        }
    }

    private func enterWaitingState(untilMillis: Int64, nowMillis: Int64) {
        waitingTimerTask?.cancel()
        waitingTimerTask = nil

        activeWaitingUntilMillis = untilMillis
        let remainSec = max(Int((untilMillis - nowMillis + 999) / 1000), 1)
        waitingRemainingSeconds = remainSec
        status = .waiting(untilMillis: untilMillis)
        recalculateQueueCounts()

        if shouldPersistSession {
            Task { @MainActor [weak self] in
                await self?.persistActiveSessionSnapshot(waitingUntilMillis: untilMillis)
            }
        }

        waitingTimerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled, let self else { return }
                let now = LearningScheduler.currentEpochMillis()
                let remainMillis = untilMillis - now
                if remainMillis <= 0 {
                    self.waitingRemainingSeconds = 0
                    self.activeWaitingUntilMillis = 0
                    await self.resumeFromWaiting()
                    return
                }
                self.waitingRemainingSeconds = max(Int((remainMillis + 999) / 1000), 1)
            }
        }
    }

    /// 解除冷却等待并立即提前学习当前队列卡片
    public func resumeFromWaiting() async {
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        activeWaitingUntilMillis = 0
        waitingRemainingSeconds = 0

        if mode == .word {
            let entries = zip(wordsQueue, itemQueueTypes).map { QueuedWordEntry(word: $0.0, queueType: $0.1) }
            let sorted = scheduler.sortAnkiStyle(
                items: entries,
                getDueTime: { self.learningDueTimes[$0.word.id] ?? 0 },
                nowMillis: Int64.max
            )
            for item in sorted {
                learningDueTimes.removeValue(forKey: item.word.id)
            }
            wordsQueue = sorted.map(\.word)
            itemQueueTypes = sorted.map(\.queueType)
        } else {
            let entries = zip(grammarsQueue, itemQueueTypes).map { QueuedGrammarEntry(grammar: $0.0, queueType: $0.1) }
            let sorted = scheduler.sortAnkiStyle(
                items: entries,
                getDueTime: { self.learningDueTimes[$0.grammar.id] ?? 0 },
                nowMillis: Int64.max
            )
            for item in sorted {
                learningDueTimes.removeValue(forKey: item.grammar.id)
            }
            grammarsQueue = sorted.map(\.grammar)
            itemQueueTypes = sorted.map(\.queueType)
        }

        let remaining = mode == .word ? wordsQueue.count : grammarsQueue.count
        if remaining == 0 {
            await finishSession()
            return
        }

        currentIndex = 0
        isFlipped = false
        recalculateQueueCounts()
        await prepareIntervalsForCurrentItem()
        status = .learning(isFlipped: false)
        resetDelayCountdown()
        scheduleAutoRevealIfNeeded()
        await persistActiveSessionSnapshot()
    }

    private func finishSession() async {
        advanceTask?.cancel()
        advanceTask = nil
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        delayTargetMillis = 0
        delayRemainingSeconds = 0
        activeWaitingUntilMillis = 0
        waitingRemainingSeconds = 0

        self.queueCounts = QueueCountState(newCount: 0, learningCount: 0, reviewCount: 0, relearnCount: 0)
        self.completedCount = self.totalSessionCount

        if shouldPersistSession {
            let today = activeLearningDay()
            await persistCurrentDailyModeStats(day: today, includeLiveSessionElapsed: !isTimerPaused)
            try? await learningStorage.clearSessionSnapshot(modeKey: mode.storageKey)
            await buildAndApplyFinalStats(totalCountOverride: nil)
            NotificationCenter.default.post(name: Notification.Name("NemoLearningSessionDidFinish"), object: nil)
        } else {
            let duration = max(Date().timeIntervalSince(sessionStartTime), 1.0)
            let today = activeLearningDay()
            let realStreak = (try? await learningStorage.calculateCurrentStreak(today: today)) ?? 1
            let relearnCount = relearnItemIds.count
            let smoothReview = max(sessionReviewCount - relearnCount, 0)
            let finalStats = LearningSessionStats(
                totalLearnedCount: completedCount,
                newCount: sessionNewCount,
                reviewCount: sessionReviewCount,
                relearnCount: relearnCount,
                maxCombo: maxCombo,
                durationSeconds: duration,
                dailyStreak: realStreak,
                smoothReviewCount: smoothReview
            )
            self.stats = finalStats
            self.isSessionFinished = true
            self.status = .completed(stats: finalStats)
        }

        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    private func buildAndApplyFinalStats(totalCountOverride: Int?) async {
        let today = activeLearningDay()
        let validWords = ((try? await dictionaryStorage.loadWords()) ?? []).filter { !$0.isDelisted }
        let validGrammars = ((try? await dictionaryStorage.loadGrammars()) ?? []).filter { !$0.isDelisted }
        let validWordIds = validWords.isEmpty ? nil : Set(validWords.map(\.id))
        let validGrammarIds = validGrammars.isEmpty ? nil : Set(validGrammars.map(\.id))

        let todayRecord = try? await learningStorage.reconcileTodayStudyRecord(
            today: today,
            validWordIds: validWordIds,
            validGrammarIds: validGrammarIds
        )
        let realStreak = (try? await learningStorage.calculateCurrentStreak(today: today)) ?? 1
        let completedToday = mode == .word ? (todayRecord?.learnedWords ?? 0) : (todayRecord?.learnedGrammars ?? 0)
        let todayReviewed = mode == .word ? (todayRecord?.reviewedWords ?? 0) : (todayRecord?.reviewedGrammars ?? 0)
        self.todayCompletedNewCount = completedToday

        let todayDueCount: Int
        let tomorrowDueCount: Int
        if mode == .word {
            todayDueCount = (try? await learningStorage.getDueWordCount(today: today, validWordIds: validWordIds)) ?? 0
            tomorrowDueCount = (try? await learningStorage.getDueWordCount(today: today + 1, validWordIds: validWordIds)) ?? 0
        } else {
            todayDueCount = (try? await learningStorage.getDueGrammarCount(today: today, validGrammarIds: validGrammarIds)) ?? 0
            tomorrowDueCount = (try? await learningStorage.getDueGrammarCount(today: today + 1, validGrammarIds: validGrammarIds)) ?? 0
        }

        let remainingDailyReview: Int
        if todayDueCount <= 0 {
            remainingDailyReview = 0
        } else if algorithmSettings.maxDailyReviews <= 0 {
            remainingDailyReview = todayDueCount
        } else {
            let quota = max(algorithmSettings.maxDailyReviews - todayReviewed, 0)
            remainingDailyReview = min(todayDueCount, quota)
        }

        let isNewGoalMet = currentDailyGoal > 0 ? completedToday >= currentDailyGoal : true
        let hasRemainingReviews = remainingDailyReview > 0

        let relearnCount = relearnItemIds.count
        let smoothReview = max(sessionReviewCount - relearnCount, 0)
        let totalLearned = totalCountOverride ?? (sessionNewCount + max(sessionReviewCount, relearnCount))

        let scenario: LearningFinishScenario
        if isNewGoalMet && !hasRemainingReviews {
            scenario = .allCompleted
        } else if isNewGoalMet && hasRemainingReviews {
            scenario = .newGoalMetReviewPending(remainingReviewCount: remainingDailyReview)
        } else if totalLearned > 0 {
            scenario = .microSessionCompleted(remainingGoalCount: max(currentDailyGoal - completedToday, 0))
        } else {
            scenario = .empty
        }

        let finalDuration = max(accumulatedElapsedSeconds, totalLearned > 0 ? 1.0 : 0.0)
        let finalStats = LearningSessionStats(
            totalLearnedCount: totalLearned,
            newCount: sessionNewCount,
            reviewCount: sessionReviewCount,
            relearnCount: relearnCount,
            maxCombo: maxCombo,
            durationSeconds: finalDuration,
            dailyStreak: realStreak,
            smoothReviewCount: smoothReview,
            todayDueReviewCount: todayDueCount,
            tomorrowReviewForecastCount: tomorrowDueCount,
            dailyGoal: currentDailyGoal,
            completedToday: completedToday,
            finishScenario: scenario,
            isBonusSession: isBonusSession
        )
        self.stats = finalStats
        self.isSessionFinished = true
        self.status = .completed(stats: finalStats)
    }

    public func speak(text: String) {
        let id = text
        if isPlayingAudio && playingAudioId == id {
            TtsSpeechService.shared.stop()
            isPlayingAudio = false
            playingText = nil
            playingAudioId = nil
            return
        }

        self.isPlayingAudio = true
        self.playingText = text
        self.playingAudioId = id

        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif

        TtsSpeechService.shared.speak(text: text, id: id) { [weak self] in
            Task { @MainActor in
                if self?.playingAudioId == id {
                    self?.isPlayingAudio = false
                    self?.playingText = nil
                    self?.playingAudioId = nil
                }
            }
        }
    }

    public func speakWord(_ word: Word) {
        let audioId = "word_\(word.id)"
        if isPlayingAudio && playingAudioId == audioId {
            TtsSpeechService.shared.stop()
            isPlayingAudio = false
            playingText = nil
            playingAudioId = nil
            return
        }

        self.isPlayingAudio = true
        self.playingText = word.hiragana
        self.playingAudioId = audioId

        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif

        TtsSpeechService.shared.speakBilingual(
            japanese: word.hiragana,
            chinese: word.chinese,
            id: audioId
        ) { [weak self] in
            Task { @MainActor in
                if self?.playingAudioId == audioId {
                    self?.isPlayingAudio = false
                    self?.playingText = nil
                    self?.playingAudioId = nil
                }
            }
        }
    }

    public func speakExample(japanese: String, chinese: String?, id: String) {
        if isPlayingAudio && playingAudioId == id {
            TtsSpeechService.shared.stop()
            isPlayingAudio = false
            playingText = nil
            playingAudioId = nil
            return
        }

        self.isPlayingAudio = true
        self.playingText = japanese
        self.playingAudioId = id

        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif

        TtsSpeechService.shared.speakBilingual(
            japanese: japanese,
            chinese: chinese,
            id: id
        ) { [weak self] in
            Task { @MainActor in
                if self?.playingAudioId == id {
                    self?.isPlayingAudio = false
                    self?.playingText = nil
                    self?.playingAudioId = nil
                }
            }
        }
    }

    private func prepareIntervalsForCurrentItem() async {
        let today = activeLearningDay()
        let preview = SrsIntervalPreview(srsCalculator: srsCalculator)

        if mode == .word, let word = currentWord {
            let state = (try? await learningStorage.getStudyState(wordId: word.id)) ?? WordStudyState.newCard(wordId: word.id)
            let predicted = preview.calculate(
                item: state,
                itemId: word.id,
                currentStep: learningSteps[word.id],
                learningSteps: learningStepsConfig,
                relearningSteps: relearningStepsConfig,
                today: today
            )
            self.ratingIntervals = predicted.isEmpty ? defaultIntervals : predicted
        } else if mode == .grammar, let grammar = currentGrammar {
            let state = (try? await learningStorage.getGrammarStudyState(grammarId: grammar.id)) ?? GrammarStudyState.newCard(grammarId: grammar.id)
            let predicted = preview.calculate(
                item: state,
                itemId: grammar.id,
                currentStep: learningSteps[grammar.id],
                learningSteps: learningStepsConfig,
                relearningSteps: relearningStepsConfig,
                today: today
            )
            self.ratingIntervals = predicted.isEmpty ? defaultIntervals : predicted
        }
    }

    private var defaultIntervals: [SRSRatingQuality: String] {
        [
            .again: "< 1m",
            .hard: "10m",
            .good: "1d",
            .easy: "4d"
        ]
    }

    private func triggerHaptic(for quality: SRSRatingQuality) {
        #if canImport(UIKit)
        switch quality {
        case .again:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .hard:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .good:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .easy:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        #endif
    }

    // MARK: - 卡片操作与撤销控制

    /// 撤销上一次评分
    public func undo() {
        guard let snapshot = undoSnapshot else { return }
        advanceTask?.cancel()
        advanceTask = nil
        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        delayTargetMillis = 0
        delayRemainingSeconds = 0
        waitingTimerTask?.cancel()
        waitingTimerTask = nil
        activeWaitingUntilMillis = 0
        waitingRemainingSeconds = 0

        self.mode = snapshot.mode
        self.wordsQueue = snapshot.wordsQueue
        self.grammarsQueue = snapshot.grammarsQueue
        self.itemQueueTypes = snapshot.itemQueueTypes
        self.currentIndex = snapshot.currentIndex
        self.completedCount = snapshot.completedCount
        self.todayCompletedNewCount = snapshot.todayCompletedNewCount
        self.totalSessionCount = snapshot.totalSessionCount
        self.queueCounts = snapshot.queueCounts
        self.currentCombo = snapshot.currentCombo
        self.maxCombo = snapshot.maxCombo
        self.sessionNewCount = snapshot.sessionNewCount
        self.sessionReviewCount = snapshot.sessionReviewCount
        self.sessionRelearnCount = snapshot.sessionRelearnCount
        self.relearnItemIds = snapshot.relearnItemIds
        self.learningSteps = snapshot.learningSteps
        self.learningDueTimes = snapshot.learningDueTimes
        self.isFlipped = true
        self.isSessionFinished = false
        self.stats = nil
        self.undoSnapshot = nil

        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif

        Task { @MainActor in
            if snapshot.mode == .word {
                if let wordState = snapshot.previousWordState {
                    try? await learningStorage.saveStudyState(wordState)
                } else {
                    try? await learningStorage.removeStudyState(wordId: snapshot.itemId)
                }
            } else {
                if let grammarState = snapshot.previousGrammarState {
                    try? await learningStorage.saveGrammarStudyState(grammarState)
                } else {
                    try? await learningStorage.removeGrammarStudyState(grammarId: snapshot.itemId)
                }
            }

            if snapshot.dailyLearnedIncrement > 0 || snapshot.dailyReviewedIncrement > 0 {
                if snapshot.mode == .word {
                    try? await learningStorage.recordDailyStudy(
                        learnedWordsIncrement: -snapshot.dailyLearnedIncrement,
                        reviewedWordsIncrement: -snapshot.dailyReviewedIncrement,
                        learnedGrammarsIncrement: 0,
                        reviewedGrammarsIncrement: 0,
                        date: snapshot.dailyRecordDay
                    )
                } else {
                    try? await learningStorage.recordDailyStudy(
                        learnedWordsIncrement: 0,
                        reviewedWordsIncrement: 0,
                        learnedGrammarsIncrement: -snapshot.dailyLearnedIncrement,
                        reviewedGrammarsIncrement: -snapshot.dailyReviewedIncrement,
                        date: snapshot.dailyRecordDay
                    )
                }
            }

            await persistCurrentDailyModeStats(day: snapshot.dailyRecordDay)
            await persistActiveSessionSnapshot()
            await prepareIntervalsForCurrentItem()
            self.status = .learning(isFlipped: true)
        }

        showToast("已撤销上一次评分", style: .success)
    }

    private func makeUndoSnapshot(
        itemId: Int,
        previousWordState: WordStudyState?,
        previousGrammarState: GrammarStudyState?,
        day: Int
    ) -> LearningUndoSnapshot {
        LearningUndoSnapshot(
            mode: mode,
            itemId: itemId,
            wordsQueue: wordsQueue,
            grammarsQueue: grammarsQueue,
            itemQueueTypes: itemQueueTypes,
            currentIndex: currentIndex,
            completedCount: completedCount,
            todayCompletedNewCount: todayCompletedNewCount,
            totalSessionCount: totalSessionCount,
            queueCounts: queueCounts,
            currentCombo: currentCombo,
            maxCombo: maxCombo,
            sessionNewCount: sessionNewCount,
            sessionReviewCount: sessionReviewCount,
            sessionRelearnCount: sessionRelearnCount,
            relearnItemIds: relearnItemIds,
            learningSteps: learningSteps,
            learningDueTimes: learningDueTimes,
            previousWordState: previousWordState,
            previousGrammarState: previousGrammarState,
            dailyLearnedIncrement: 0,
            dailyReviewedIncrement: 0,
            dailyRecordDay: day
        )
    }

    private func commitUndoSnapshot(
        _ base: LearningUndoSnapshot,
        learnedDelta: Int,
        reviewedDelta: Int
    ) {
        self.undoSnapshot = LearningUndoSnapshot(
            mode: base.mode,
            itemId: base.itemId,
            wordsQueue: base.wordsQueue,
            grammarsQueue: base.grammarsQueue,
            itemQueueTypes: base.itemQueueTypes,
            currentIndex: base.currentIndex,
            completedCount: base.completedCount,
            todayCompletedNewCount: base.todayCompletedNewCount,
            totalSessionCount: base.totalSessionCount,
            queueCounts: base.queueCounts,
            currentCombo: base.currentCombo,
            maxCombo: base.maxCombo,
            sessionNewCount: base.sessionNewCount,
            sessionReviewCount: base.sessionReviewCount,
            sessionRelearnCount: base.sessionRelearnCount,
            relearnItemIds: base.relearnItemIds,
            learningSteps: base.learningSteps,
            learningDueTimes: base.learningDueTimes,
            previousWordState: base.previousWordState,
            previousGrammarState: base.previousGrammarState,
            dailyLearnedIncrement: learnedDelta,
            dailyReviewedIncrement: reviewedDelta,
            dailyRecordDay: base.dailyRecordDay
        )
    }

    /// 搁置当前卡片（持久化今日埋藏状态，今日不再出现，明日自动回归）
    public func buryCurrent() {
        guard case .learning = status else { return }
        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        delayTargetMillis = 0
        delayRemainingSeconds = 0
        undoSnapshot = nil

        let today = activeLearningDay()
        let title = mode == .word ? (currentWord?.japanese ?? "") : (currentGrammar?.title ?? "")

        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        showToast("已暂缓: \(title) (今日不再出现)", style: .warning)

        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.mode == .word, let word = self.currentWord {
                let previous = try? await self.learningStorage.getStudyState(wordId: word.id)
                var state = previous ?? WordStudyState.newCard(wordId: word.id)
                state.buriedUntilDay = today
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                try? await self.learningStorage.saveStudyState(state)
                self.learningSteps.removeValue(forKey: word.id)
                self.learningDueTimes.removeValue(forKey: word.id)
                self.totalSessionCount = max(self.completedCount, self.totalSessionCount - 1)
                await self.removeCurrentWordAndSelectNext()
            } else if self.mode == .grammar, let grammar = self.currentGrammar {
                let previous = try? await self.learningStorage.getGrammarStudyState(grammarId: grammar.id)
                var state = previous ?? GrammarStudyState.newCard(grammarId: grammar.id)
                state.buriedUntilDay = today
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                try? await self.learningStorage.saveGrammarStudyState(state)
                self.learningSteps.removeValue(forKey: grammar.id)
                self.learningDueTimes.removeValue(forKey: grammar.id)
                self.totalSessionCount = max(self.completedCount, self.totalSessionCount - 1)
                await self.removeCurrentGrammarAndSelectNext()
            }
        }
    }

    /// 暂停当前卡片（标记跳过 isSkipped = true 并原子持久化，从当前会话推进至下一项）
    public func suspendCurrent() {
        guard case .learning = status else { return }
        autoRevealTask?.cancel()
        autoRevealTask = nil
        autoRevealProgress = nil
        delayTimerTask?.cancel()
        delayTimerTask = nil
        delayTargetMillis = 0
        delayRemainingSeconds = 0
        undoSnapshot = nil

        let title = mode == .word ? (currentWord?.japanese ?? "") : (currentGrammar?.title ?? "")

        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
        showToast("已暂停: \(title)", style: .warning)

        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.mode == .word, let word = self.currentWord {
                let previous = try? await self.learningStorage.getStudyState(wordId: word.id)
                var state = previous ?? WordStudyState.newCard(wordId: word.id)
                state.isSkipped = true
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                try? await self.learningStorage.saveStudyState(state)
                self.learningSteps.removeValue(forKey: word.id)
                self.learningDueTimes.removeValue(forKey: word.id)
                self.totalSessionCount = max(self.completedCount, self.totalSessionCount - 1)
                await self.removeCurrentWordAndSelectNext()
            } else if self.mode == .grammar, let grammar = self.currentGrammar {
                let previous = try? await self.learningStorage.getGrammarStudyState(grammarId: grammar.id)
                var state = previous ?? GrammarStudyState.newCard(grammarId: grammar.id)
                state.isSkipped = true
                state.lastModifiedTime = LearningScheduler.currentEpochMillis()
                try? await self.learningStorage.saveGrammarStudyState(state)
                self.learningSteps.removeValue(forKey: grammar.id)
                self.learningDueTimes.removeValue(forKey: grammar.id)
                self.totalSessionCount = max(self.completedCount, self.totalSessionCount - 1)
                await self.removeCurrentGrammarAndSelectNext()
            }
        }
    }

    /// 提交条目内容报错反馈至 Supabase
    public func reportContentError(errorType: String, description: String?) {
        let itemId: Int? = mode == .word ? currentWord?.id : currentGrammar?.id
        guard let targetId = itemId else { return }
        let itemType = mode == .word ? "word" : "grammar"

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await SupabaseContentReportService.shared.submitReport(
                    itemId: targetId,
                    itemType: itemType,
                    errorType: errorType,
                    description: description
                )
                #if canImport(UIKit)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif
                self.showToast("反馈成功，感谢您的反馈！", style: .success)
            } catch let error as ContentReportError {
                #if canImport(UIKit)
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                #endif
                switch error {
                case .duplicateReport:
                    self.showToast(error.localizedDescription, style: .warning)
                case .networkError, .serverError:
                    self.showToast(error.localizedDescription, style: .error)
                }
            } catch {
                self.showToast("提交反馈失败: \(error.localizedDescription)", style: .error)
            }
        }
    }

    /// 切换深浅色显示模式并持久化
    public func setDarkMode(_ option: String) {
        UserDefaults.standard.set(option, forKey: "settings_dark_mode_option")
    }

    /// 当前持久化的深浅色选项
    public var currentDarkModeOption: String {
        UserDefaults.standard.string(forKey: "settings_dark_mode_option") ?? "auto"
    }
}
