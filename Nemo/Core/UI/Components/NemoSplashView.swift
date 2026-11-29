//
//  NemoSplashView.swift
//  Nemo
//
//  Created on 2026/11/22.
//

import SwiftUI

/// Nemo 品牌启动屏视图
public struct NemoSplashView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 动效完成回调闭包
    public var onFinished: () -> Void

    // MARK: - 动效阶段状态

    @State private var logoEntered: Bool = false
    @State private var lockupPushTrigger: Int = 0
    @State private var lockupExpanded: Bool = false
    @State private var dividerShown: Bool = false
    @State private var stageEntered: Bool = false
    @State private var ambientLoopActive: Bool = false
    @State private var hapticTrigger: Bool = false

    public init(onFinished: @escaping () -> Void = {}) {
        self.onFinished = onFinished
    }

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var backgroundColor: Color {
        isDark ? Color.black : Color.white
    }

    private var foregroundColor: Color {
        isDark
            ? Color(red: 0xF5 / 255.0, green: 0xF5 / 255.0, blue: 0xF7 / 255.0)
            : Color(red: 0x0A / 255.0, green: 0x0A / 255.0, blue: 0x0A / 255.0)
    }

    public var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            // 1. 中央舞台（光晕 + 漂浮图形 + Welcome! 标题）
            ZStack {
                AmbientAuroraGlowView(
                    isDark: isDark,
                    isBreathing: ambientLoopActive
                )

                FloatingDecoShapesLayer(
                    stageEntered: stageEntered,
                    isFloating: ambientLoopActive
                )

                CenterWelcomeBannerView(
                    foregroundColor: foregroundColor,
                    stageEntered: stageEntered
                )
            }
            .opacity(stageEntered ? 1.0 : 0.0)
            .animation(.easeOut(duration: 0.60), value: stageEntered)

            // 2. 底部品牌锁（Logo + 分割线 + Nemo 展开）
            VStack {
                Spacer()
                BottomBrandLockupView(
                    foregroundColor: foregroundColor,
                    logoEntered: logoEntered,
                    pushTrigger: lockupPushTrigger,
                    expanded: lockupExpanded,
                    dividerShown: dividerShown
                )
                .padding(.bottom, 85)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTrigger)
        .task {
            await startSplashAnimationTimeline()
        }
    }

    // MARK: - 动效编排主时间线

    @MainActor
    private func startSplashAnimationTimeline() async {
        if reduceMotion {
            withAnimation(.easeIn(duration: 0.3)) {
                logoEntered = true
                lockupExpanded = true
                dividerShown = true
                stageEntered = true
            }
            try? await Task.sleep(for: .seconds(1.2))
            onFinished()
            return
        }

        // 1. 品牌 Logo 弹性弹出
        try? await Task.sleep(for: .milliseconds(80))
        withAnimation(.spring(response: 0.52, dampingFraction: 0.65)) {
            logoEntered = true
        }

        // 2. 品牌 Logo Push 微抖反馈 + 平移展开呈现 Nemo 英文
        try? await Task.sleep(for: .milliseconds(420))
        hapticTrigger.toggle()
        lockupPushTrigger += 1
        lockupExpanded = true

        // 3. 分割线生长显现
        try? await Task.sleep(for: .milliseconds(360))
        dividerShown = true

        // 4. 一次性提交中央舞台、8 个字母弹跳、微笑弧线与 6 组几何图形交错入场动画
        try? await Task.sleep(for: .milliseconds(100))
        stageEntered = true

        // 5. 入场接近就位后开启光晕呼吸与图形微悬浮循环
        try? await Task.sleep(for: .milliseconds(650))
        ambientLoopActive = true

        // 6. 待完整呈现并落定后触发完成回调，平滑交叉淡出
        try? await Task.sleep(for: .milliseconds(900))
        onFinished()
    }
}

// MARK: - 1.1 深海呼吸环境光晕子视图

private struct AmbientAuroraGlowView: View {
    let isDark: Bool
    let isBreathing: Bool

    private let size: CGFloat = 460

    var body: some View {
        let baseAlpha = isDark ? 0.22 : 0.16

        ZStack {
            if isDark {
                glowCircle(
                    color: .nemoSplashGlowSky,
                    baseAlpha: baseAlpha * 0.95,
                    center: UnitPoint(x: 0.42, y: 0.42)
                )
                glowCircle(
                    color: .nemoSplashGlowTeal,
                    baseAlpha: baseAlpha * 0.75,
                    center: UnitPoint(x: 0.58, y: 0.58)
                )
            } else {
                glowCircle(
                    color: .nemoSplashGlowLightBlue,
                    baseAlpha: baseAlpha * 0.90,
                    center: UnitPoint(x: 0.40, y: 0.42)
                )
                glowCircle(
                    color: .nemoSplashGlowOrange,
                    baseAlpha: baseAlpha * 0.78,
                    center: UnitPoint(x: 0.60, y: 0.58)
                )
            }
        }
        .frame(width: size, height: size)
        // 通过足够柔和的多阶径向渐隐配合 drawingGroup 纹理缓存，避免每帧实时大半径高斯模糊开销
        .drawingGroup()
        .scaleEffect(isBreathing ? 1.14 : 0.88)
        .rotationEffect(.degrees(isBreathing ? 6 : -4))
        .animation(
            .easeInOut(duration: 4.2).repeatForever(autoreverses: true),
            value: isBreathing
        )
    }

    private func glowCircle(color: Color, baseAlpha: Double, center: UnitPoint) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: color.opacity(baseAlpha), location: 0.00),
                        .init(color: color.opacity(baseAlpha * 0.68), location: 0.18),
                        .init(color: color.opacity(baseAlpha * 0.36), location: 0.38),
                        .init(color: color.opacity(baseAlpha * 0.15), location: 0.58),
                        .init(color: color.opacity(baseAlpha * 0.045), location: 0.76),
                        .init(color: color.opacity(baseAlpha * 0.01), location: 0.90),
                        .init(color: color.opacity(0.0), location: 1.00)
                    ],
                    center: center,
                    startRadius: 0,
                    endRadius: size * 0.46
                )
            )
    }
}

// MARK: - 1.2 四周 6 组漂浮小几何图形层

private struct FloatingDecoShapesLayer: View {
    let stageEntered: Bool
    let isFloating: Bool

    var body: some View {
        ZStack {
            FloatingDecoShapeItem(
                offset: CGSize(width: -102, height: -60),
                targetOpacity: 0.85,
                baseRotation: -16,
                entryDelay: 0.10,
                floatPeriod: 3.2,
                stageEntered: stageEntered,
                isFloating: isFloating
            ) {
                HeartShape()
                    .fill(Color.nemoSplashShapeRose)
                    .frame(width: 20, height: 20)
            }

            FloatingDecoShapeItem(
                offset: CGSize(width: 104, height: -54),
                targetOpacity: 0.85,
                baseRotation: 18,
                entryDelay: 0.18,
                floatPeriod: 3.8,
                stageEntered: stageEntered,
                isFloating: isFloating
            ) {
                TriangleShape(isRounded: false)
                    .stroke(Color.nemoSplashGlowLightBlue, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 21, height: 21)
            }

            FloatingDecoShapeItem(
                offset: CGSize(width: -96, height: 54),
                targetOpacity: 0.82,
                baseRotation: 22,
                entryDelay: 0.26,
                floatPeriod: 3.5,
                stageEntered: stageEntered,
                isFloating: isFloating
            ) {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .stroke(Color.nemoSplashGlowOrange, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 18, height: 18)
            }

            FloatingDecoShapeItem(
                offset: CGSize(width: 98, height: 52),
                targetOpacity: 0.85,
                baseRotation: -20,
                entryDelay: 0.32,
                floatPeriod: 4.0,
                stageEntered: stageEntered,
                isFloating: isFloating
            ) {
                TriangleShape(isRounded: true)
                    .fill(Color.nemoSplashGlowTeal)
                    .frame(width: 17, height: 17)
            }

            FloatingDecoShapeItem(
                offset: CGSize(width: 48, height: -78),
                targetOpacity: 0.78,
                baseRotation: 12,
                entryDelay: 0.38,
                floatPeriod: 3.4,
                stageEntered: stageEntered,
                isFloating: isFloating
            ) {
                HeartShape()
                    .stroke(Color.nemoSplashShapeViolet, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 15, height: 15)
            }

            FloatingDecoShapeItem(
                offset: CGSize(width: -38, height: 74),
                targetOpacity: 0.72,
                baseRotation: -28,
                entryDelay: 0.44,
                floatPeriod: 3.7,
                stageEntered: stageEntered,
                isFloating: isFloating
            ) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.nemoSplashShapeBlue)
                    .frame(width: 12, height: 12)
            }
        }
        .frame(width: 300, height: 240)
    }
}

private struct FloatingDecoShapeItem<Content: View>: View {
    let offset: CGSize
    let targetOpacity: Double
    let baseRotation: Double
    let entryDelay: Double
    let floatPeriod: Double
    let stageEntered: Bool
    let isFloating: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .scaleEffect(stageEntered ? 1.0 : 0.001)
            .opacity(stageEntered ? targetOpacity : 0.0)
            .rotationEffect(.degrees(stageEntered ? baseRotation : -35))
            .animation(
                .spring(response: 0.58, dampingFraction: 0.65).delay(entryDelay),
                value: stageEntered
            )
            .scaleEffect(isFloating ? 1.08 : 1.0)
            .rotationEffect(.degrees(isFloating ? 14 : 0))
            .offset(y: isFloating ? -8 : 0)
            .animation(
                .easeInOut(duration: floatPeriod).repeatForever(autoreverses: true).delay(entryDelay),
                value: isFloating
            )
            .offset(offset)
    }
}

// MARK: - 1.3 中央 "Welcome!" 英文与微笑弧线子视图

private struct CenterWelcomeBannerView: View {
    let foregroundColor: Color
    let stageEntered: Bool

    private let characters = ["W", "e", "l", "c", "o", "m", "e", "!"]

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(0..<characters.count, id: \.self) { index in
                    WelcomeCharItem(
                        character: characters[index],
                        index: index,
                        foregroundColor: foregroundColor,
                        stageEntered: stageEntered
                    )
                }
            }

            SmileArcShape()
                .trim(from: 0, to: stageEntered ? 1.0 : 0.0)
                .stroke(
                    foregroundColor.opacity(0.22),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 116, height: 14)
                .animation(.easeInOut(duration: 0.68).delay(0.48), value: stageEntered)
        }
    }
}

private struct WelcomeCharItem: View {
    let character: String
    let index: Int
    let foregroundColor: Color
    let stageEntered: Bool

    var body: some View {
        Text(character)
            .font(.system(size: 44, weight: .heavy, design: .rounded))
            .foregroundStyle(foregroundColor)
            .tracking(-0.88)
            .offset(y: stageEntered ? 0 : 18)
            .scaleEffect(stageEntered ? 1.0 : 0.82)
            .rotationEffect(.degrees(stageEntered ? 0 : 4))
            .opacity(stageEntered ? 1.0 : 0.0)
            .animation(
                .spring(response: 0.50, dampingFraction: 0.62).delay(Double(index) * 0.052 + 0.06),
                value: stageEntered
            )
    }
}

// MARK: - 2. 底部品牌锁（恒定布局尺寸，纯 Transform 与 Mask 展开）

private struct BottomBrandLockupView: View {
    let foregroundColor: Color
    let logoEntered: Bool
    let pushTrigger: Int
    let expanded: Bool
    let dividerShown: Bool

    private let logoSize: CGFloat = 60
    private let gap: CGFloat = 14
    private let dividerWidth: CGFloat = 2
    private let nemoTargetWidth: CGFloat = 96

    /// 收起时总宽度为 60+14+2+14+96 = 186pt，Logo 中心位于 x=30，右移 63pt 恰好处于屏幕正中
    private var collapsedLogoOffsetX: CGFloat {
        let totalWidth = logoSize + gap + dividerWidth + gap + nemoTargetWidth
        return (totalWidth - logoSize) * 0.5
    }

    var body: some View {
        HStack(spacing: gap) {
            Image("NemoSplashLogo")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: logoSize, height: logoSize)
                .scaleEffect(logoEntered ? 1.0 : 0.001)
                .opacity(logoEntered ? 1.0 : 0.0)
                .keyframeAnimator(initialValue: 1.0, trigger: pushTrigger) { view, scale in
                    view.scaleEffect(scale)
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(0.90, duration: 0.15)
                        CubicKeyframe(1.05, duration: 0.15)
                        SpringKeyframe(1.0, duration: 0.25, spring: .snappy)
                    }
                }
                .offset(x: expanded ? 0 : collapsedLogoOffsetX)
                .animation(.spring(response: 0.78, dampingFraction: 0.78), value: expanded)

            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(foregroundColor)
                .frame(width: dividerWidth, height: 34)
                .scaleEffect(y: dividerShown ? 1.0 : 0.001, anchor: .center)
                .opacity(dividerShown ? 0.35 : 0.0)
                .animation(.spring(response: 0.36, dampingFraction: 0.8), value: dividerShown)

            Text("Nemo")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(foregroundColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: nemoTargetWidth, alignment: .leading)
                .offset(x: expanded ? 0 : -nemoTargetWidth)
                .mask(alignment: .leading) {
                    Rectangle()
                        .frame(width: nemoTargetWidth)
                        .scaleEffect(x: expanded ? 1.0 : 0.0001, anchor: .leading)
                }
                .animation(.spring(response: 0.78, dampingFraction: 0.78), value: expanded)
        }
    }
}

// MARK: - 矢量图形辅助几何定义

/// 心形矢量路径（基于 24x24 viewBox 等比适配）
struct HeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let scaleX = rect.width / 24.0
        let scaleY = rect.height / 24.0

        path.move(to: CGPoint(x: 12.0 * scaleX, y: 21.35 * scaleY))
        path.addLine(to: CGPoint(x: (12.0 - 1.45) * scaleX, y: (21.35 - 1.32) * scaleY))
        path.addCurve(
            to: CGPoint(x: 2.0 * scaleX, y: 8.5 * scaleY),
            control1: CGPoint(x: 5.4 * scaleX, y: 15.36 * scaleY),
            control2: CGPoint(x: 2.0 * scaleX, y: 12.28 * scaleY)
        )
        path.addCurve(
            to: CGPoint(x: 7.5 * scaleX, y: 3.0 * scaleY),
            control1: CGPoint(x: 2.0 * scaleX, y: 5.42 * scaleY),
            control2: CGPoint(x: 4.42 * scaleX, y: 3.0 * scaleY)
        )
        path.addCurve(
            to: CGPoint(x: 12.0 * scaleX, y: 5.09 * scaleY),
            control1: CGPoint(x: 9.24 * scaleX, y: 3.0 * scaleY),
            control2: CGPoint(x: 10.91 * scaleX, y: 3.81 * scaleY)
        )
        path.addCurve(
            to: CGPoint(x: 16.5 * scaleX, y: 3.0 * scaleY),
            control1: CGPoint(x: 13.09 * scaleX, y: 3.81 * scaleY),
            control2: CGPoint(x: 14.76 * scaleX, y: 3.0 * scaleY)
        )
        path.addCurve(
            to: CGPoint(x: 22.0 * scaleX, y: 8.5 * scaleY),
            control1: CGPoint(x: 19.58 * scaleX, y: 3.0 * scaleY),
            control2: CGPoint(x: 22.0 * scaleX, y: 5.42 * scaleY)
        )
        path.addCurve(
            to: CGPoint(x: 13.45 * scaleX, y: 19.89 * scaleY),
            control1: CGPoint(x: 22.0 * scaleX, y: 12.28 * scaleY),
            control2: CGPoint(x: 18.6 * scaleX, y: 15.36 * scaleY)
        )
        path.closeSubpath()
        return path
    }
}

/// 三角形矢量路径（基于 24x24 viewBox 等比适配，支持圆角与尖角）
struct TriangleShape: Shape {
    var isRounded: Bool = false

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let scaleX = rect.width / 24.0
        let scaleY = rect.height / 24.0

        if isRounded {
            path.move(to: CGPoint(x: 10.3 * scaleX, y: 3.9 * scaleY))
            path.addCurve(
                to: CGPoint(x: 13.7 * scaleX, y: 3.9 * scaleY),
                control1: CGPoint(x: 11.05 * scaleX, y: 2.6 * scaleY),
                control2: CGPoint(x: 12.95 * scaleX, y: 2.6 * scaleY)
            )
            path.addLine(to: CGPoint(x: 21.2 * scaleX, y: 16.9 * scaleY))
            path.addCurve(
                to: CGPoint(x: 19.5 * scaleX, y: 19.8 * scaleY),
                control1: CGPoint(x: 21.95 * scaleX, y: 18.2 * scaleY),
                control2: CGPoint(x: 21.0 * scaleX, y: 19.8 * scaleY)
            )
            path.addLine(to: CGPoint(x: 4.5 * scaleX, y: 19.8 * scaleY))
            path.addCurve(
                to: CGPoint(x: 2.8 * scaleX, y: 16.9 * scaleY),
                control1: CGPoint(x: 3.0 * scaleX, y: 19.8 * scaleY),
                control2: CGPoint(x: 2.05 * scaleX, y: 18.2 * scaleY)
            )
            path.closeSubpath()
        } else {
            path.move(to: CGPoint(x: 12.0 * scaleX, y: 3.0 * scaleY))
            path.addLine(to: CGPoint(x: 22.0 * scaleX, y: 20.0 * scaleY))
            path.addLine(to: CGPoint(x: 2.0 * scaleX, y: 20.0 * scaleY))
            path.closeSubpath()
        }
        return path
    }
}

/// 微笑弧线矢量路径（二次贝塞尔曲线 M6 10 Q 60 2 114 9）
struct SmileArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let scaleX = rect.width / 120.0
        let scaleY = rect.height / 14.0

        path.move(to: CGPoint(x: 6.0 * scaleX, y: 10.0 * scaleY))
        path.addQuadCurve(
            to: CGPoint(x: 114.0 * scaleX, y: 9.0 * scaleY),
            control: CGPoint(x: 60.0 * scaleX, y: 2.0 * scaleY)
        )
        return path
    }
}

#Preview {
    NemoSplashView()
}
