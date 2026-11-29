import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// 用于将成就海报视图按需渲染为 PNG 数据的可分享对象
struct AchievementPosterTransferItem: Transferable {
    let totalCount: Int
    let maxCombo: Int
    let durationText: String
    let dailyStreak: Int
    let dateText: String
    let headlineTitle: String
    let displayScale: CGFloat

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            let pngData = await MainActor.run { () -> Data? in
                let poster = AchievementPosterCard(
                    totalCount: item.totalCount,
                    maxCombo: item.maxCombo,
                    durationText: item.durationText,
                    dailyStreak: item.dailyStreak,
                    dateText: item.dateText,
                    headlineTitle: item.headlineTitle
                )
                .frame(width: 340)

                let renderer = ImageRenderer(content: poster)
                renderer.scale = item.displayScale
                #if canImport(UIKit)
                return renderer.uiImage?.pngData()
                #else
                return nil
                #endif
            }

            guard let data = pngData else {
                throw PosterExportError.renderFailed
            }
            return data
        }
    }

    enum PosterExportError: Error {
        case renderFailed
    }
}

/// 今日学习成就打卡海报卡片
struct AchievementPosterCard: View {
    let totalCount: Int
    let maxCombo: Int
    let durationText: String
    let dailyStreak: Int
    let dateText: String
    let headlineTitle: String

    var body: some View {
        VStack(spacing: 0) {
            // 上半部分：渐变英雄成就区
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    HStack(spacing: 4) {
                        Text("🔥")
                            .font(.caption)
                        Text("已连续打卡 \(dailyStreak) 天")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.22))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                    )

                    Spacer()

                    Text(dateText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                }

                Spacer().frame(height: 20)

                Text(headlineTitle)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.88))

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(totalCount)")
                        .font(.system(size: 48, weight: .black, design: .rounded))
                        .foregroundStyle(.white)

                    Text("語")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.white.opacity(0.92))
                }
                .padding(.top, 2)

                Spacer().frame(height: 18)

                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: 1)

                Spacer().frame(height: 14)

                HStack {
                    Text("最高连击 \(maxCombo) 次")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.95))

                    Spacer()

                    Text("专注用时 \(durationText)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.95))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 22)
            .background(
                LinearGradient(
                    colors: [Color.blue, Color.indigo],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // 下半部分：固定纯白底名言与品牌标识
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("不积跬步，无以至千里")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.black.opacity(0.85))

                    Text("「継続は力なり」")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.black.opacity(0.55))
                }

                Spacer()

                VStack(spacing: 3) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.blue.opacity(0.12))
                            .frame(width: 26, height: 26)
                        Image(systemName: "book.closed.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.blue)
                    }

                    Text("Nemo")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(Color.black.opacity(0.85))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 16, y: 8)
    }
}

/// 今日打卡成就海报预览与分享弹窗
public struct DailyAchievementShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    public let totalCount: Int
    public let maxCombo: Int
    public let durationSeconds: TimeInterval
    public let dailyStreak: Int
    public let isWordMode: Bool

    public init(
        totalCount: Int,
        maxCombo: Int,
        durationSeconds: TimeInterval,
        dailyStreak: Int,
        isWordMode: Bool = true
    ) {
        self.totalCount = totalCount
        self.maxCombo = maxCombo
        self.durationSeconds = durationSeconds
        self.dailyStreak = dailyStreak
        self.isWordMode = isWordMode
    }

    private var formattedDuration: String {
        let total = Int(durationSeconds)
        let minutes = total / 60
        let seconds = total % 60
        if minutes > 0 {
            return "\(minutes)分\(seconds)秒"
        }
        return "\(seconds)秒"
    }

    private var currentDateText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter.string(from: Date())
    }

    private var headlineTitle: String {
        isWordMode ? "今日掌握词汇" : "今日掌握语法"
    }

    private var posterTransferItem: AchievementPosterTransferItem {
        AchievementPosterTransferItem(
            totalCount: totalCount,
            maxCombo: maxCombo,
            durationText: formattedDuration,
            dailyStreak: max(dailyStreak, 1),
            dateText: currentDateText,
            headlineTitle: headlineTitle,
            displayScale: max(displayScale, 2.0)
        )
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                AchievementPosterCard(
                    totalCount: totalCount,
                    maxCombo: maxCombo,
                    durationText: formattedDuration,
                    dailyStreak: max(dailyStreak, 1),
                    dateText: currentDateText,
                    headlineTitle: headlineTitle
                )
                .padding(.horizontal, 24)

                ShareLink(
                    item: posterTransferItem,
                    preview: SharePreview(
                        "Nemo 今日学习成就（\(totalCount) 語）",
                        image: Image(systemName: "sparkles")
                    )
                ) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.headline.weight(.bold))
                        Text("保存或分享成就海报")
                            .font(.headline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                }
                .nemoPrimaryActionButtonStyle()
                .nemoCapsuleButtonBorderShape()
                .tint(.blue)
                .padding(.horizontal, 24)

                Spacer()
            }
            .background(Color.nemoGroupedBackground.ignoresSafeArea())
            .navigationTitle("分享学习成就")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

#Preview("Daily Achievement Share Sheet") {
    DailyAchievementShareSheet(
        totalCount: 24,
        maxCombo: 12,
        durationSeconds: 325,
        dailyStreak: 7
    )
}
