import SwiftUI

/// 登录与注册主视图（贴底两段式容器，与 Android 端保持 100% 业务一致）
public struct LoginScreenView: View {
    private enum CaptchaPurpose: String, Identifiable {
        case register
        case login

        var id: String { rawValue }
    }

    @Environment(AuthStore.self) private var authStore
    @Environment(\.colorScheme) private var colorScheme

    // 表单输入绑定
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var registerUsername: String = ""
    @State private var registerConfirmPassword: String = ""

    @State private var isPasswordVisible: Bool = false
    @State private var isConfirmPasswordVisible: Bool = false

    // 校验、安全验证码与提示状态
    @State private var isFormAttempted: Bool = false
    @State private var loginFailedAttempts: Int = 0
    @State private var activeCaptchaPurpose: CaptchaPurpose?
    @State private var isResetPasswordPresented: Bool = false

    @State private var toastMessage: String?
    @State private var toastStyle: NemoToastStyle = .info

    public init() {}

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var pageBackgroundColor: Color {
        isDark ? .nemoAuthBackgroundDark : .nemoAuthBackgroundLight
    }

    private var emailError: Bool {
        isFormAttempted && (email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !email.contains("@"))
    }

    private var passwordError: Bool {
        isFormAttempted && (authStore.currentStage == .login ? password.isEmpty : password.count < 8)
    }

    private var confirmPasswordError: Bool {
        isFormAttempted && authStore.currentStage == .register && (registerConfirmPassword != password)
    }

    private func targetWaveHeight(for screenHeight: CGFloat) -> CGFloat {
        switch authStore.currentStage {
        case .welcome:
            return screenHeight * 0.70
        case .login:
            return max(360, screenHeight - 310)
        case .register:
            return max(300, screenHeight - 390)
        }
    }

    public var body: some View {
        GeometryReader { outerProxy in
            ZStack(alignment: .top) {
                // 1. 全局底色
                pageBackgroundColor
                    .ignoresSafeArea()

                // 2. 顶部原生 Metal 假名流光天幕（随阶段平滑自适应高度）
                KanaWaveHeaderView(fadeColor: pageBackgroundColor)
                    .frame(height: targetWaveHeight(for: outerProxy.size.height))
                    .frame(maxWidth: .infinity)
                    .animation(.easeInOut(duration: 0.4), value: authStore.currentStage)
                    .ignoresSafeArea(edges: .top)

                // 3. 核心主内容区：统一贴底对齐（Bottom-Pinned）
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: 140)

                        Group {
                            switch authStore.currentStage {
                            case .welcome:
                                AuthWelcomeView(
                                    onNavigateToLogin: {
                                        switchStage(to: .login)
                                    },
                                    onNavigateToRegister: {
                                        switchStage(to: .register)
                                    }
                                )
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .move(edge: .bottom)),
                                    removal: .opacity
                                ))

                            case .login:
                                LoginFormView(
                                    email: $email,
                                    password: $password,
                                    isPasswordVisible: $isPasswordVisible,
                                    isLoading: authStore.isLoading,
                                    emailError: emailError,
                                    passwordError: passwordError,
                                    onLogin: handleLoginTapped,
                                    onNavigateToRegister: {
                                        switchStage(to: .register)
                                    },
                                    onForgotPassword: handleForgotPasswordTapped,
                                    onGoogleLogin: handleGoogleAuth
                                )
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .move(edge: .bottom)),
                                    removal: .opacity
                                ))

                            case .register:
                                RegisterFormView(
                                    username: $registerUsername,
                                    email: $email,
                                    password: $password,
                                    confirmPassword: $registerConfirmPassword,
                                    isPasswordVisible: $isPasswordVisible,
                                    isConfirmPasswordVisible: $isConfirmPasswordVisible,
                                    isLoading: authStore.isLoading,
                                    emailError: emailError,
                                    passwordError: passwordError,
                                    confirmPasswordError: confirmPasswordError,
                                    onRegister: handleRegisterTapped,
                                    onNavigateToLogin: {
                                        switchStage(to: .login)
                                    },
                                    onGoogleRegister: handleGoogleAuth
                                )
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .move(edge: .bottom)),
                                    removal: .opacity
                                ))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: outerProxy.size.height, alignment: .bottom)
                }
                .scrollDismissesKeyboard(.interactively)

                // 4. 左上角返回按钮（非 welcome 阶段显示，48pt 磨砂液态玻璃圆形按钮）
                if authStore.currentStage != .welcome {
                    HStack {
                        NemoFrostedGlassButton(
                            shape: Circle(),
                            isEnabled: !authStore.isLoading,
                            action: {
                                switchStage(to: .welcome)
                            }
                        ) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.primary)
                                .frame(width: 48, height: 48)
                        }
                        .padding(.leading, 20)
                        .padding(.top, 10)

                        Spacer()
                    }
                    .transition(.opacity)
                }
            }
        }
        .nemoToast(message: toastMessage, style: toastStyle)
        .sheet(item: $activeCaptchaPurpose) { purpose in
            switch purpose {
            case .register:
                AuthCaptchaSheet(
                    title: "安全验证",
                    description: "请计算图中算术式的结果，输入答案完成注册：",
                    confirmText: "确认并注册",
                    onSuccess: {
                        performRegister()
                    }
                )
                .nemoModalPresentation(.fitted)
            case .login:
                AuthCaptchaSheet(
                    title: "安全验证",
                    description: "密码错误次数过多，请计算图中算术式的结果后继续登录：",
                    confirmText: "确认并登录",
                    onSuccess: {
                        performLogin()
                    }
                )
                .nemoModalPresentation(.fitted)
            }
        }
        .sheet(
            isPresented: $isResetPasswordPresented,
            onDismiss: {
                authStore.isPasswordResetInProgress = false
            }
        ) {
            AccountResetPasswordSheet(initialEmail: email)
        }
        .onChange(of: authStore.isLoggedIn) { _, isLoggedIn in
            if isLoggedIn {
                loginFailedAttempts = 0
            }
        }
        .onChange(of: authStore.errorMessage) { _, error in
            if let error {
                if authStore.currentStage == .login {
                    loginFailedAttempts += 1
                }
                showToast(error, style: .error)
                authStore.clearMessages()
            }
        }
        .onChange(of: authStore.successMessage) { _, message in
            if let message {
                showToast(message, style: .success)
                authStore.clearMessages()
            }
        }
    }

    // MARK: - 业务交互动作

    private func switchStage(to nextStage: AuthStage) {
        withAnimation(.easeInOut(duration: 0.28)) {
            authStore.currentStage = nextStage
            isFormAttempted = false
            authStore.clearMessages()
        }
    }

    private func handleLoginTapped() {
        isFormAttempted = true
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, trimmedEmail.contains("@") else {
            showToast("请输入有效的电子邮箱地址", style: .warning)
            return
        }
        guard !password.isEmpty else {
            showToast("请输入邮箱和密码", style: .warning)
            return
        }

        if loginFailedAttempts >= 3 {
            activeCaptchaPurpose = .login
        } else {
            performLogin()
        }
    }

    private func performLogin() {
        Task {
            _ = await authStore.login(email: email, password: password)
        }
    }

    private func handleRegisterTapped() {
        isFormAttempted = true
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, trimmedEmail.contains("@") else {
            showToast("请输入有效的电子邮箱地址", style: .warning)
            return
        }
        guard password.count >= 8 else {
            showToast("密码长度不能少于 8 位", style: .warning)
            return
        }
        guard registerConfirmPassword == password else {
            showToast("两次输入的密码不一致", style: .warning)
            return
        }

        activeCaptchaPurpose = .register
    }

    private func performRegister() {
        Task {
            _ = await authStore.register(username: registerUsername, email: email, password: password)
        }
    }

    private func handleGoogleAuth() {
        Task {
            _ = await authStore.signInWithGoogle()
        }
    }

    private func handleForgotPasswordTapped() {
        authStore.isPasswordResetInProgress = true
        isResetPasswordPresented = true
    }

    private func showToast(_ text: String, style: NemoToastStyle) {
        toastStyle = style
        toastMessage = text
        Task {
            try? await Task.sleep(for: .milliseconds(2500))
            if toastMessage == text {
                toastMessage = nil
            }
        }
    }
}
