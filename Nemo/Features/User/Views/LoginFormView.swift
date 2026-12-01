import SwiftUI

/// 登录表单视图
public struct LoginFormView: View {
    private enum Field: Hashable {
        case email
        case password
    }

    @Binding public var email: String
    @Binding public var password: String
    @Binding public var isPasswordVisible: Bool
    public var isLoading: Bool
    public var emailError: Bool
    public var passwordError: Bool
    public var onLogin: () -> Void
    public var onNavigateToRegister: () -> Void
    public var onForgotPassword: () -> Void
    public var onGoogleLogin: () -> Void

    @FocusState private var focusedField: Field?

    public init(
        email: Binding<String>,
        password: Binding<String>,
        isPasswordVisible: Binding<Bool>,
        isLoading: Bool,
        emailError: Bool = false,
        passwordError: Bool = false,
        onLogin: @escaping () -> Void,
        onNavigateToRegister: @escaping () -> Void,
        onForgotPassword: @escaping () -> Void,
        onGoogleLogin: @escaping () -> Void
    ) {
        self._email = email
        self._password = password
        self._isPasswordVisible = isPasswordVisible
        self.isLoading = isLoading
        self.emailError = emailError
        self.passwordError = passwordError
        self.onLogin = onLogin
        self.onNavigateToRegister = onNavigateToRegister
        self.onForgotPassword = onForgotPassword
        self.onGoogleLogin = onGoogleLogin
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 标题行：左侧标题与副标题，右侧【去注册】磨砂液态玻璃胶囊
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("欢迎回来")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.primary)
                        .tracking(-0.5)

                    Text("使用邮箱密码或 Google 账号继续")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                NemoFrostedGlassButton(
                    shape: Capsule(),
                    isEnabled: !isLoading,
                    action: onNavigateToRegister
                ) {
                    Text("去注册")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                }
            }

            Spacer().frame(height: 24)

            // 输入框区域
            VStack(spacing: 14) {
                AuthTextField(
                    text: $email,
                    placeholder: "电子邮箱地址",
                    systemImage: "envelope.fill",
                    isError: emailError,
                    isEnabled: !isLoading,
                    keyboardType: .emailAddress,
                    textContentType: .emailAddress,
                    submitLabel: .next,
                    onSubmit: { focusedField = .password }
                )
                .focused($focusedField, equals: .email)

                AuthTextField(
                    text: $password,
                    placeholder: "输入登录密码",
                    systemImage: "lock.fill",
                    isSecure: true,
                    isPasswordVisible: $isPasswordVisible,
                    isError: passwordError,
                    isEnabled: !isLoading,
                    textContentType: .password,
                    submitLabel: .done,
                    onSubmit: {
                        focusedField = nil
                        onLogin()
                    }
                )
                .focused($focusedField, equals: .password)
            }

            Spacer().frame(height: 16)

            // 核心横向双按钮行：【忘记密码】(权重 1.0) 与【立即登录 >】(权重 1.35)
            GeometryReader { geometry in
                let spacing: CGFloat = 12
                let totalAvailableWidth = max(0, geometry.size.width - spacing)
                let leftWidth = totalAvailableWidth * (1.0 / 2.35)
                let rightWidth = totalAvailableWidth * (1.35 / 2.35)

                HStack(spacing: spacing) {
                    NemoFrostedGlassButton(
                        shape: RoundedRectangle(cornerRadius: 15, style: .continuous),
                        isEnabled: !isLoading,
                        action: {
                            focusedField = nil
                            onForgotPassword()
                        }
                    ) {
                        Text("忘记密码")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.9))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                    }
                    .frame(width: leftWidth)

                    NemoColoredGlassButton(
                        cornerRadius: 15,
                        height: 52,
                        isEnabled: !isLoading,
                        action: {
                            focusedField = nil
                            onLogin()
                        }
                    ) {
                        HStack(spacing: 4) {
                            if isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .frame(width: 20, height: 20)
                            } else {
                                Text("立即登录")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .frame(width: rightWidth)
                }
                .nemoGlassContainer(spacing: spacing)
            }
            .frame(height: 52)

            Spacer().frame(height: 14)

            // 分割线「或」
            HStack(spacing: 14) {
                Rectangle()
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: 1)

                Text("或")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                Rectangle()
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: 1)
            }
            .padding(.vertical, 4)

            Spacer().frame(height: 14)

            // Google 快捷登录按钮
            GoogleLoginButton(
                title: "使用 Google 账号登录",
                isLoading: isLoading,
                action: {
                    focusedField = nil
                    onGoogleLogin()
                }
            )
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }
}
