import SwiftUI

/// 注册表单视图
public struct RegisterFormView: View {
    private enum Field: Hashable {
        case username
        case email
        case password
        case confirmPassword
    }

    @Binding public var username: String
    @Binding public var email: String
    @Binding public var password: String
    @Binding public var confirmPassword: String
    @Binding public var isPasswordVisible: Bool
    @Binding public var isConfirmPasswordVisible: Bool
    public var isLoading: Bool
    public var emailError: Bool
    public var passwordError: Bool
    public var confirmPasswordError: Bool
    public var onRegister: () -> Void
    public var onNavigateToLogin: () -> Void
    public var onGoogleRegister: () -> Void

    @FocusState private var focusedField: Field?

    public init(
        username: Binding<String>,
        email: Binding<String>,
        password: Binding<String>,
        confirmPassword: Binding<String>,
        isPasswordVisible: Binding<Bool>,
        isConfirmPasswordVisible: Binding<Bool>,
        isLoading: Bool,
        emailError: Bool = false,
        passwordError: Bool = false,
        confirmPasswordError: Bool = false,
        onRegister: @escaping () -> Void,
        onNavigateToLogin: @escaping () -> Void,
        onGoogleRegister: @escaping () -> Void
    ) {
        self._username = username
        self._email = email
        self._password = password
        self._confirmPassword = confirmPassword
        self._isPasswordVisible = isPasswordVisible
        self._isConfirmPasswordVisible = isConfirmPasswordVisible
        self.isLoading = isLoading
        self.emailError = emailError
        self.passwordError = passwordError
        self.confirmPasswordError = confirmPasswordError
        self.onRegister = onRegister
        self.onNavigateToLogin = onNavigateToLogin
        self.onGoogleRegister = onGoogleRegister
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 标题行：左侧标题与副标题，右侧【去登录】磨砂液态玻璃胶囊
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("开启旅程")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.primary)
                        .tracking(-0.5)

                    Text("开启您的沉浸式日语假名习得之旅")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                NemoFrostedGlassButton(
                    shape: Capsule(),
                    isEnabled: !isLoading,
                    action: onNavigateToLogin
                ) {
                    Text("去登录")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                }
            }

            Spacer().frame(height: 24)

            // 输入框列表
            VStack(spacing: 14) {
                AuthTextField(
                    text: Binding(
                        get: { username },
                        set: { newValue in
                            username = String(newValue.prefix(16))
                        }
                    ),
                    placeholder: "您的称呼（选填，最多16字）",
                    systemImage: "person.fill",
                    isEnabled: !isLoading,
                    keyboardType: .default,
                    submitLabel: .next,
                    onSubmit: { focusedField = .email }
                )
                .focused($focusedField, equals: .username)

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
                    placeholder: "设置密码（至少 8 位）",
                    systemImage: "lock.fill",
                    isSecure: true,
                    isPasswordVisible: $isPasswordVisible,
                    isError: passwordError,
                    isEnabled: !isLoading,
                    textContentType: .newPassword,
                    submitLabel: .next,
                    onSubmit: { focusedField = .confirmPassword }
                )
                .focused($focusedField, equals: .password)

                AuthTextField(
                    text: $confirmPassword,
                    placeholder: "确认密码",
                    systemImage: "lock.fill",
                    isSecure: true,
                    isPasswordVisible: $isConfirmPasswordVisible,
                    isError: confirmPasswordError,
                    isEnabled: !isLoading,
                    textContentType: .newPassword,
                    submitLabel: .done,
                    onSubmit: {
                        focusedField = nil
                        onRegister()
                    }
                )
                .focused($focusedField, equals: .confirmPassword)
            }

            Spacer().frame(height: 16)

            // 全宽立即注册按钮
            NemoColoredGlassButton(
                cornerRadius: 15,
                height: 52,
                isEnabled: !isLoading,
                action: {
                    focusedField = nil
                    onRegister()
                }
            ) {
                HStack(spacing: 4) {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .frame(width: 20, height: 20)
                    } else {
                        Text("立即注册")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
            }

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

            // Google 快捷注册按钮
            GoogleLoginButton(
                title: "使用 Google 账号快捷注册",
                isLoading: isLoading,
                action: {
                    focusedField = nil
                    onGoogleRegister()
                }
            )
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }
}
