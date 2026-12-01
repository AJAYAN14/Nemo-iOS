import SwiftUI

/// 原生液态玻璃表面样式变体
public enum NemoGlassVariant {
    case frosted
    case colored(Color)
}

/// 为任意视图注入系统级液态玻璃材质（iOS 26+ 原生 .glassEffect，低版本优雅降级）
private struct NemoLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let variant: NemoGlassVariant
    let shape: S
    let isInteractive: Bool

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            switch variant {
            case .frosted:
                content
                    .background(fallbackFrostedFill.opacity(0.45), in: shape)
                    .glassEffect(
                        isInteractive ? .regular.interactive() : .regular,
                        in: shape
                    )
            case .colored(let tint):
                content
                    .background(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.86)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: shape
                    )
                    .glassEffect(
                        (isInteractive ? .regular.tint(tint).interactive() : .regular.tint(tint)),
                        in: shape
                    )
            }
        } else {
            switch variant {
            case .frosted:
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background(fallbackFrostedFill, in: shape)
                    .overlay {
                        shape
                            .strokeBorder(
                                colorScheme == .dark ? Color.white.opacity(0.14) : Color.primary.opacity(0.08),
                                lineWidth: 1
                            )
                    }
                    .shadow(
                        color: colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.05),
                        radius: 8,
                        x: 0,
                        y: 3
                    )
            case .colored(let tint):
                content
                    .background(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: shape
                    )
                    .overlay {
                        shape
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                    }
                    .shadow(
                        color: tint.opacity(0.32),
                        radius: 10,
                        x: 0,
                        y: 4
                    )
            }
        }
    }

    private var fallbackFrostedFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.75)
    }
}

public extension View {
    /// 施加自适应系统级液态玻璃材质表面
    /// - Parameters:
    ///   - variant: 玻璃样式（磨砂或彩色）
    ///   - shape: 连续平滑轮廓形状
    ///   - isInteractive: 是否响应触控流体反馈
    func nemoLiquidGlass<S: InsettableShape>(
        _ variant: NemoGlassVariant = .frosted,
        in shape: S,
        isInteractive: Bool = true
    ) -> some View {
        modifier(NemoLiquidGlassModifier(variant: variant, shape: shape, isInteractive: isInteractive))
    }

    /// 包裹相邻液态玻璃控件，在 iOS 26+ 启用原生融合渲染容器
    @ViewBuilder
    func nemoGlassContainer(spacing: CGFloat = 12) -> some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                self
            }
        } else {
            self
        }
    }
}

/// 通用彩色液态玻璃主行动按钮
public struct NemoColoredGlassButton<Label: View>: View {
    private let tint: Color
    private let cornerRadius: CGFloat
    private let height: CGFloat
    private let isEnabled: Bool
    private let action: () -> Void
    private let label: Label

    @Environment(\.colorScheme) private var colorScheme

    public init(
        tint: Color? = nil,
        cornerRadius: CGFloat = 16,
        height: CGFloat = 54,
        isEnabled: Bool = true,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.tint = tint ?? .blue
        self.cornerRadius = cornerRadius
        self.height = height
        self.isEnabled = isEnabled
        self.action = action
        self.label = label()
    }

    private var resolvedTint: Color {
        if tint == .blue {
            return colorScheme == .dark ? .nemoAuthGlassTintDark : .nemoAuthGlassTintLight
        }
        return tint
    }

    public var body: some View {
        Button(action: action) {
            label
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .nemoLiquidGlass(
            .colored(isEnabled ? resolvedTint : resolvedTint.opacity(0.45)),
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
            isInteractive: isEnabled
        )
        .buttonStyle(.nemoPrimaryInteractive)
        .disabled(!isEnabled)
    }
}

/// 通用磨砂液态玻璃次操作按钮
public struct NemoFrostedGlassButton<S: InsettableShape, Label: View>: View {
    private let shape: S
    private let isEnabled: Bool
    private let action: () -> Void
    private let label: Label

    public init(
        shape: S = RoundedRectangle(cornerRadius: 16, style: .continuous),
        isEnabled: Bool = true,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.shape = shape
        self.isEnabled = isEnabled
        self.action = action
        self.label = label()
    }

    public var body: some View {
        Button(action: action) {
            label
                .contentShape(shape)
        }
        .nemoLiquidGlass(.frosted, in: shape, isInteractive: isEnabled)
        .buttonStyle(.nemoPressable)
        .disabled(!isEnabled)
    }
}
