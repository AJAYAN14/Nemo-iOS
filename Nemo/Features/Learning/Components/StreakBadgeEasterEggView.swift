import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 支持双击烟花与上升粒子彩蛋的连续打卡徽章
public struct StreakBadgeEasterEggView: View {
    public let streakDays: Int

    @State private var effectType: Int = 0
    @State private var animationProgress: CGFloat = 0
    @State private var badgeScale: CGFloat = 1.0
    @State private var badgeOffsetY: CGFloat = 0

    private struct ParticleItem: Identifiable {
        let id = UUID()
        let symbol: String
        let color: Color
        let angle: Double
        let distance: CGFloat
        let targetX: CGFloat
        let targetY: CGFloat
    }

    private let particles: [ParticleItem] = (0..<18).map { idx in
        let colors: [Color] = [.orange, .yellow, .red, .pink, .mint]
        let symbols = ["sparkle", "flame.fill", "star.fill", "circle.fill"]
        let seed = Double(idx) * 1.618
        return ParticleItem(
            symbol: symbols[idx % symbols.count],
            color: colors[idx % colors.count],
            angle: (Double(idx) / 18.0) * 2.0 * .pi + sin(seed) * 0.2,
            distance: 56 + CGFloat((idx % 4) * 14),
            targetX: CGFloat(sin(seed * 2.1) * 58),
            targetY: -CGFloat(56 + (idx % 5) * 16)
        )
    }

    public init(streakDays: Int) {
        self.streakDays = streakDays
    }

    public var body: some View {
        ZStack {
            if effectType != 0 {
                ForEach(particles) { item in
                    Image(systemName: item.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(item.color)
                        .offset(
                            x: effectType == 1
                                ? CGFloat(cos(item.angle)) * item.distance * animationProgress
                                : item.targetX * animationProgress,
                            y: effectType == 1
                                ? CGFloat(sin(item.angle)) * item.distance * animationProgress
                                : item.targetY * animationProgress
                        )
                        .scaleEffect(max(1.0 - animationProgress * 0.45, 0.2))
                        .opacity(Double(max(1.0 - animationProgress, 0)))
                }
                .allowsHitTesting(false)
            }

            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(.orange)
                    .font(.subheadline)
                Text("\(streakDays) 天")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.orange.opacity(0.12))
            .clipShape(Capsule())
            .scaleEffect(badgeScale)
            .offset(y: badgeOffsetY)
            .contentShape(Capsule())
            .onTapGesture(count: 2) {
                triggerEasterEgg()
            }
        }
    }

    private func triggerEasterEgg() {
        guard effectType == 0 else { return }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        #endif

        let chosen = Bool.random() ? 1 : 2
        effectType = chosen
        animationProgress = 0

        if chosen == 1 {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) {
                badgeScale = 1.15
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                    badgeScale = 1.0
                }
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                badgeOffsetY = -6
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                    badgeOffsetY = 0
                }
            }
        }

        withAnimation(.easeOut(duration: 0.95)) {
            animationProgress = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            effectType = 0
            animationProgress = 0
        }
    }
}
