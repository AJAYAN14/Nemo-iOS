import SwiftUI

/// 认证两段式流程的欢迎封面视图
public struct AuthWelcomeView: View {
    public var onNavigateToLogin: () -> Void
    public var onNavigateToRegister: () -> Void

    public init(
        onNavigateToLogin: @escaping () -> Void,
        onNavigateToRegister: @escaping () -> Void
    ) {
        self.onNavigateToLogin = onNavigateToLogin
        self.onNavigateToRegister = onNavigateToRegister
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("在流动之间，\n精准掌握日语。")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.primary)
                .lineSpacing(6)
                .tracking(-0.5)

            Spacer().frame(height: 14)

            Text("Nemo 将沉浸式语言美学与 FSRS 科学记忆算法融合，助您轻松攻克假名、词汇、语法与动词变形。")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .lineSpacing(4)

            Spacer().frame(height: 28)

            VStack(spacing: 12) {
                NemoColoredGlassButton(
                    cornerRadius: 16,
                    height: 54,
                    action: onNavigateToLogin
                ) {
                    HStack(spacing: 4) {
                        Text("登录账号")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }

                NemoFrostedGlassButton(
                    shape: RoundedRectangle(cornerRadius: 16, style: .continuous),
                    action: onNavigateToRegister
                ) {
                    Text("注册新账号")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                }
            }
            .nemoGlassContainer(spacing: 12)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }
}
