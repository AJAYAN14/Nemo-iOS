import SwiftUI

/// 学习队列四态说明弹窗
public struct QueueExplanationSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let queueCounts: QueueCountState

    public init(queueCounts: QueueCountState) {
        self.queueCounts = queueCounts
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("跑道内的数字实时表示当前学习队列中各阶段剩余待处理的卡片数量，点击不同评分会推动卡片在各队列间流转。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 2)

                    stageRow(
                        title: "新学队列",
                        count: queueCounts.newCount,
                        color: .blue,
                        description: "今日尚未学习的新词或新语法，首次完成短时记忆阶梯后将进入长期记忆复习。"
                    )

                    stageRow(
                        title: "在学队列",
                        count: queueCounts.learningCount,
                        color: .cyan,
                        description: "处于短时初学阶梯中的卡片，需在预设分钟步进内连续巩固直至毕业。"
                    )

                    stageRow(
                        title: "复习队列",
                        count: queueCounts.reviewCount,
                        color: .green,
                        description: "已毕业并由 FSRS 算法按天排期到期的复习卡片，答对后间隔将按记忆稳定度递增。"
                    )

                    stageRow(
                        title: "重学队列",
                        count: queueCounts.relearnCount,
                        color: .orange,
                        description: "复习阶段遗忘的卡片，需重新完成短时重学阶梯以重建记忆痕迹。"
                    )

                    Button {
                        dismiss()
                    } label: {
                        Text("我知道了")
                            .font(.headline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.blue)
                    .padding(.top, 8)
                }
                .padding(20)
            }
            .background(Color.nemoGroupedBackground.ignoresSafeArea())
            .navigationTitle("队列状态说明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func stageRow(
        title: String,
        count: Int,
        color: Color,
        description: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Text("\(count)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(color)
                }

                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
            }
        }
        .padding(14)
        .background(Color.nemoSecondaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
