import SwiftUI

/// 记忆算法调校设置视图
///
/// 涵盖目标保留率标尺、记忆动力沙盘、初学/重学短时阶梯、积压排产微会话、顽固卡片防爆策略与提前复习容差窗口。
public struct MemoryAlgorithmSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var savedSettings: MemoryAlgorithmSettings = MemoryAlgorithmConfig.load()
    @State private var draftSettings: MemoryAlgorithmSettings = MemoryAlgorithmConfig.load()

    @State private var showResetConfirmDialog: Bool = false
    @State private var showUnsavedChangesDialog: Bool = false

    public init() {}

    private var hasUnsavedChanges: Bool {
        draftSettings.hasChanges(comparedTo: savedSettings)
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            Color.nemoGroupedBackground
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    // 1. 记忆动力沙盘
                    MemorySimulationHudCard(
                        targetRetention: draftSettings.targetRetention,
                        accentColor: .purple
                    )

                    // 2. 目标保留率精密标尺
                    RetentionRulerCard(
                        targetRetention: $draftSettings.targetRetention,
                        accentColor: .purple
                    )

                    // 3. 新卡片初学阶梯
                    StepPipelineCard(
                        title: "新卡片初学阶梯",
                        subtitle: "新知识首次记忆时的短时巩固序列 (单位: 分钟)",
                        stepsString: $draftSettings.learningSteps,
                        accentColor: .blue
                    )

                    // 4. 遗忘重学阶梯
                    StepPipelineCard(
                        title: "遗忘重学阶梯",
                        subtitle: "遗忘卡片重新激活时的强化复习序列 (单位: 分钟)",
                        stepsString: $draftSettings.relearningSteps,
                        accentColor: .orange
                    )

                    // 5. 积压排产与微会话控制
                    BacklogControllerCard(
                        sessionBatchSize: $draftSettings.sessionBatchSize,
                        maxDailyReviews: $draftSettings.maxDailyReviews,
                        strategy: $draftSettings.backlogNewItemStrategy,
                        accentColor: .green
                    )

                    // 6. 顽固卡片防爆哨兵
                    LeechSentinelCard(
                        leechThreshold: $draftSettings.leechThreshold,
                        leechAction: $draftSettings.leechAction,
                        accentColor: .red
                    )

                    // 7. 提前复习容差窗口
                    EarlyReviewHorizonCard(
                        learnAheadMinutes: $draftSettings.learnAheadLimitMinutes,
                        accentColor: .cyan
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, hasUnsavedChanges ? 96 : 28)
            }
            .nemoTopAppBarEffect()

            if hasUnsavedChanges {
                FloatingAlgorithmApplyIsland(accentColor: .purple) {
                    applyAndExit()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: hasUnsavedChanges)
        .navigationTitle("记忆算法调校")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(hasUnsavedChanges)
        .background {
            NemoTabBarFollowsThePush()
        }
        .toolbar {
            if hasUnsavedChanges {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showUnsavedChangesDialog = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .fontWeight(.semibold)
                            Text("返回")
                        }
                    }
                }
            }

            if !draftSettings.isDefault {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showResetConfirmDialog = true
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("恢复默认设置")
                }
            }
        }
        .onAppear {
            let latest = MemoryAlgorithmConfig.load()
            savedSettings = latest
            draftSettings = latest
        }
        .alert("恢复默认算法配置", isPresented: $showResetConfirmDialog) {
            Button("取消", role: .cancel) {}
            Button("确认恢复", role: .destructive) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    draftSettings = .defaultSettings
                }
            }
        } message: {
            Text(
                """
                确定要将记忆算法配置恢复为系统黄金推荐值吗？

                • 新卡初学阶段: 1 10 分钟
                • 遗忘重学阶段: 1 10 分钟
                • 提前复习容差: 20 分钟
                • 顽固卡片判定阈值: 5 次
                • 顽固卡片处置行为: 冻结卡片
                • FSRS 目标保留率: 90%
                • 单组微会话容量: 20 词
                • 每日复习上限: 不设限制
                • 积压新词策略: 微量尝鲜
                """
            )
        }
        .confirmationDialog("未保存的更改", isPresented: $showUnsavedChangesDialog, titleVisibility: .visible) {
            Button("应用并离开") {
                applyAndExit()
            }
            Button("不保存离开", role: .destructive) {
                dismiss()
            }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("您对记忆算法参数进行了修改，是否在离开前应用这些配置？")
        }
    }

    private func applyAndExit() {
        MemoryAlgorithmConfig.save(draftSettings)
        savedSettings = draftSettings
        dismiss()
    }
}

#Preview {
    NavigationStack {
        MemoryAlgorithmSettingsView()
    }
}
