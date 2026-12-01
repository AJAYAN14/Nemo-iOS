import SwiftUI

/// 强制公告弹窗浮层
public struct ForcedNotificationOverlay: View {
    public let notification: AppNotification?
    public let onDismiss: (String) -> Void

    @State private var pulseScale: CGFloat = 1.0
    @State private var pulseOpacity: Double = 0.4

    public init(notification: AppNotification?, onDismiss: @escaping (String) -> Void) {
        self.notification = notification
        self.onDismiss = onDismiss
    }

    public var body: some View {
        if let notification {
            ZStack {
                Color.black.opacity(0.32)
                    .ignoresSafeArea()

                VStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill(Color.red.opacity(0.18))
                            .frame(width: 64, height: 64)
                            .scaleEffect(pulseScale)
                            .opacity(pulseOpacity)

                        Circle()
                            .fill(Color.red.opacity(0.12))
                            .frame(width: 64, height: 64)

                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.red)
                    }
                    .padding(.top, 12)

                    Text(notification.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)

                    ScrollView(.vertical, showsIndicators: true) {
                        Text(notification.body)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 80, maxHeight: 260)

                    Button {
                        onDismiss(notification.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.bold))
                            Text("我知道了")
                                .font(.headline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.blue)
                }
                .padding(24)
                .frame(maxWidth: 360)
                .background(Color.nemoSecondaryGroupedBackground)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: Color.black.opacity(0.22), radius: 24, y: 12)
                .padding(.horizontal, 24)
            }
            .transition(.opacity.combined(with: .scale(scale: 0.94)))
            .onAppear {
                pulseScale = 1.0
                pulseOpacity = 0.4
                withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false)) {
                    pulseScale = 1.45
                    pulseOpacity = 0.0
                }
            }
        }
    }
}
