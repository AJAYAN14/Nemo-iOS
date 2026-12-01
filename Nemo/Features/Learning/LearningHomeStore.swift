//
//  LearningHomeStore.swift
//  Nemo
//

import SwiftUI

/// 学习主页业务状态中枢（遵循现代 Swift @Observable 规范）
@MainActor
@Observable
public final class LearningHomeStore {
    /// 学习内容模式枚举
    public enum LearningMode: String, CaseIterable, Identifiable, Sendable {
        case word = "单词"
        case grammar = "语法"

        public var id: String { rawValue }

        public var storageKey: String {
            switch self {
            case .word: return "word"
            case .grammar: return "grammar"
            }
        }

        public init(storageKey: String) {
            switch storageKey {
            case "grammar": self = .grammar
            default: self = .word
            }
        }
    }

    // MARK: - 模式与设置
    public var learningMode: LearningMode {
        didSet {
            guard oldValue != learningMode else { return }
            LearningPreferencesConfig.setLastLearningModeRaw(learningMode.storageKey)
        }
    }
    public var dailyWordGoal: Int
    public var dailyGrammarGoal: Int
    public var resetHour: Int

    // MARK: - 核心学习与打卡指标
    public private(set) var dailyStreak: Int = 0
    public private(set) var todayLearnedWords: Int = 0
    public private(set) var todayReviewedWords: Int = 0
    public private(set) var dueWordsCount: Int = 0
    public private(set) var todayLearnedGrammars: Int = 0
    public private(set) var todayReviewedGrammars: Int = 0
    public private(set) var dueGrammarsCount: Int = 0
    public private(set) var hasActiveWordSession: Bool = false
    public private(set) var hasActiveGrammarSession: Bool = false
    public private(set) var activeNotification: AppNotification? = nil
    public private(set) var isLoading: Bool = false

    private let storage: LearningLocalStorage
    private let dictionaryStorage: DictionaryLocalStorage

    public init(
        storage: LearningLocalStorage = .shared,
        dictionaryStorage: DictionaryLocalStorage = .shared
    ) {
        self.storage = storage
        self.dictionaryStorage = dictionaryStorage
        self.learningMode = LearningMode(storageKey: LearningPreferencesConfig.lastLearningModeRaw())
        self.dailyWordGoal = LearningPreferencesConfig.dailyWordGoal()
        self.dailyGrammarGoal = LearningPreferencesConfig.dailyGrammarGoal()
        self.resetHour = LearningPreferencesConfig.learningDayResetHour()
    }

    // MARK: - 动态计算属性（随当前学习模式自适应）

    /// 当前模式下的今日新学完成数
    public var currentProgress: Int {
        learningMode == .word ? todayLearnedWords : todayLearnedGrammars
    }

    /// 当前模式下的每日新学目标
    public var currentGoal: Int {
        let goal = learningMode == .word ? dailyWordGoal : dailyGrammarGoal
        return max(goal, 1)
    }

    /// 当前模式下的今日已复习数
    public var reviewedToday: Int {
        learningMode == .word ? todayReviewedWords : todayReviewedGrammars
    }

    /// 当前模式下的待复习未完成数
    public var itemsDue: Int {
        learningMode == .word ? dueWordsCount : dueGrammarsCount
    }

    /// 当前模式下的复习总条目数（已复习 + 待复习）
    public var totalReviewItems: Int {
        reviewedToday + itemsDue
    }

    /// 当前模式下的今日新学进度比例 (0.0 ~ 1.0)
    public var progressFraction: Double {
        guard currentGoal > 0 else { return 0.0 }
        return min(max(Double(currentProgress) / Double(currentGoal), 0.0), 1.0)
    }

    /// 当前模式下的学习达成率百分比（允许超过 100%）
    public var dailyCompletionRate: Int {
        guard currentGoal > 0 else { return 0 }
        return max(Int((Double(currentProgress) / Double(currentGoal)) * 100.0), 0)
    }

    /// 当前模式是否存在未完成的断点会话
    public var hasCurrentModeSession: Bool {
        learningMode == .word ? hasActiveWordSession : hasActiveGrammarSession
    }

    /// 是否已开始今日学习或存在断点会话
    public var isLearned: Bool {
        currentProgress > 0 || reviewedToday > 0 || hasCurrentModeSession
    }

    /// 当前模式的主题色彩
    public var primaryModeColor: Color {
        learningMode == .word ? Color.orange : Color.green
    }

    // MARK: - 数据刷新与联动

    /// 全量异步刷新今日学习指标与 Streak
    public func refreshStats() async {
        isLoading = true
        let today = LearningLocalStorage.getLearningDay(resetHour: resetHour)

        do {
            let validWords = ((try? await dictionaryStorage.loadWords()) ?? []).filter { !$0.isDelisted }
            let validGrammars = ((try? await dictionaryStorage.loadGrammars()) ?? []).filter { !$0.isDelisted }
            let validWordIds = validWords.isEmpty ? nil : Set(validWords.map(\.id))
            let validGrammarIds = validGrammars.isEmpty ? nil : Set(validGrammars.map(\.id))

            // 1. 按状态表校准并读取今日打卡记录
            let record = try await storage.reconcileTodayStudyRecord(
                today: today,
                validWordIds: validWordIds,
                validGrammarIds: validGrammarIds
            )
            self.todayLearnedWords = record.learnedWords
            self.todayReviewedWords = record.reviewedWords
            self.todayLearnedGrammars = record.learnedGrammars
            self.todayReviewedGrammars = record.reviewedGrammars

            // 2. 读取待复习卡片数量（过滤下架词条）
            let dueWords = try await storage.getDueStudyStates(today: today, validWordIds: validWordIds)
            self.dueWordsCount = dueWords.count

            let dueGrammars = try await storage.getDueGrammarStudyStates(today: today, validGrammarIds: validGrammarIds)
            self.dueGrammarsCount = dueGrammars.count

            // 3. 计算连续打卡天数
            self.dailyStreak = try await storage.calculateCurrentStreak(today: today)

            // 4. 检测断点会话存在性
            let wordSnap = try? await storage.loadSessionSnapshot(modeKey: "word", expectedDay: today)
            self.hasActiveWordSession = wordSnap?.itemIds.isEmpty == false

            let grammarSnap = try? await storage.loadSessionSnapshot(modeKey: "grammar", expectedDay: today)
            self.hasActiveGrammarSession = grammarSnap?.itemIds.isEmpty == false

            // 5. 拉取未读远程公告
            if activeNotification == nil {
                self.activeNotification = await SupabaseNotificationService.shared.fetchActiveNotification()
            }
        } catch {
            // 优雅兜底，维持当前状态
        }

        self.isLoading = false
    }

    /// 关闭当前公告并本地记录已读
    public func dismissNotification(_ id: String) {
        activeNotification = nil
        Task {
            await SupabaseNotificationService.shared.dismiss(id: id)
        }
    }

    /// 同步外部传入的设置偏好项并重新计算
    public func syncSettings(wordGoal: Int, grammarGoal: Int, resetHour: Int) {
        if self.dailyWordGoal != wordGoal || self.dailyGrammarGoal != grammarGoal || self.resetHour != resetHour {
            self.dailyWordGoal = wordGoal
            self.dailyGrammarGoal = grammarGoal
            self.resetHour = resetHour
        }
    }
}
