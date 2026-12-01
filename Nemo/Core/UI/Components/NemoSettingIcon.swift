import SwiftUI

/// 设置与账户管理列表项统一 Squircle 图标视图
///
/// 自动响应「主题与外观」中的图标视觉风格配置（柔和半透与鲜活纯色）。
public struct NemoSettingIcon: View {
    @AppStorage("settings_icon_style") private var storedIconStyle: String = "柔和半透"

    private let systemName: String
    private let tint: Color
    private let size: CGFloat
    private let cornerRadius: CGFloat

    /// 初始化设置列表项图标
    /// - Parameters:
    ///   - systemName: SF Symbols 图标名称
    ///   - tint: 图标主题语义色
    ///   - size: 图标容器边长，默认值为 30 pt
    ///   - cornerRadius: G2 连续圆角半径，默认值为 8 pt
    public init(
        systemName: String,
        tint: Color,
        size: CGFloat = 30,
        cornerRadius: CGFloat = 8
    ) {
        self.systemName = systemName
        self.tint = tint
        self.size = size
        self.cornerRadius = cornerRadius
    }

    private var isSoftTranslucent: Bool {
        storedIconStyle != "鲜活纯色"
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(isSoftTranslucent ? tint.opacity(0.15) : tint)
                .frame(width: size, height: size)

            Image(systemName: systemName)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(isSoftTranslucent ? tint : .white)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack(spacing: 16) {
        NemoSettingIcon(systemName: "person.text.rectangle.fill", tint: .blue)
        NemoSettingIcon(systemName: "envelope.fill", tint: .green)
        NemoSettingIcon(systemName: "lock.rotation", tint: .orange)
        NemoSettingIcon(systemName: "trash.fill", tint: .red)
    }
    .padding()
}
