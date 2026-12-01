import SwiftUI

/// 全局轻量顶部提示样式类型
public enum NemoToastStyle: Equatable, Sendable {
    case success
    case warning
    case error
    case info

    var systemImage: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "exclamationmark.circle.fill"
        case .info: return "info.circle.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        case .info: return .blue
        }
    }
}

private struct NemoToastModifier: ViewModifier {
    let message: String?
    let style: NemoToastStyle

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let message, !message.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: style.systemImage)
                            .foregroundStyle(style.tintColor)
                        Text(message)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThickMaterial)
                    .clipShape(Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                    }
                    .shadow(color: Color.black.opacity(0.12), radius: 8, y: 4)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: message)
    }
}

public extension View {
    /// 在视图顶部展示轻量胶囊提示浮层
    /// - Parameters:
    ///   - message: 提示文本，为 nil 时自动收起
    ///   - style: 提示语义样式，默认值为 `.success`
    func nemoToast(message: String?, style: NemoToastStyle = .success) -> some View {
        modifier(NemoToastModifier(message: message, style: style))
    }
}
