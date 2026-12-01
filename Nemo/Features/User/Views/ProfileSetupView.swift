import SwiftUI

/// 新用户首次登录/注册后的完善名片引导页面
public struct ProfileSetupView: View {
    private enum Field: Hashable {
        case nickname
        case password
        case confirmPassword
    }

    @Environment(AuthStore.self) private var authStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var nickname: String = ""
    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var isPasswordVisible: Bool = false
    @State private var isConfirmPasswordVisible: Bool = false
    @State private var isAvatarPickerPresented: Bool = false
    @State private var toastMessage: String?
    @State private var toastStyle: NemoToastStyle = .error

    @FocusState private var focusedField: Field?

    public init() {}

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var backgroundColor: Color {
        isDark ? .nemoProfileSetupBackgroundDark : .nemoGroupedBackground
    }

    private var isGoogleOnlyUser: Bool {
        authStore.currentUser?.isOnlyGoogleIdentity == true
    }

    private var trimmedNickname: String {
        nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isNicknameValid: Bool {
        !trimmedNickname.isEmpty && trimmedNickname.count <= 16
    }

    private var hasPassword: Bool {
        !password.isEmpty
    }

    private var passwordMismatch: Bool {
        isGoogleOnlyUser && hasPassword && !confirmPassword.isEmpty && password != confirmPassword
    }

    private var passwordTooShort: Bool {
        isGoogleOnlyUser && hasPassword && password.count < 6
    }

    private var isPasswordValid: Bool {
        !isGoogleOnlyUser || !hasPassword || (password.count >= 6 && password == confirmPassword)
    }

    private var canStart: Bool {
        !authStore.isLoading && isNicknameValid && isPasswordValid
    }

    public var body: some View {
        ZStack(alignment: .top) {
            backgroundColor
                .ignoresSafeArea()

            KanaWaveHeaderView(fadeColor: backgroundColor)
                .frame(height: 340)
                .ignoresSafeArea(edges: .top)

            ScrollView {
                VStack(spacing: 0) {
                    // 顶部标题与磨砂液态玻璃【跳过】胶囊按钮
                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("完善名片")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(.primary)
                                .tracking(-0.5)

                            Text("开启沉浸式日语假名习得之旅")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        NemoFrostedGlassButton(
                            shape: Capsule(),
                            isEnabled: !authStore.isLoading,
                            action: {
                                focusedField = nil
                                authStore.skipProfileSetup()
                            }
                        ) {
                            Text("跳过")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.primary.opacity(0.9))
                                .padding(.horizontal, 20)
                                .frame(height: 48)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                    Spacer().frame(height: 24)

                    // 头像区域（外层微光环 + 复用 NemoAvatarView + 右下角相机角标）
                    ZStack {
                        Circle()
                            .strokeBorder(
                                isDark ? Color.white.opacity(0.12) : Color.accentColor.opacity(0.18),
                                lineWidth: 1.5
                            )
                            .frame(width: 116, height: 116)

                        NemoAvatarView(
                            username: nickname.isEmpty ? "用户" : nickname,
                            avatarUrl: authStore.currentUser?.avatarUrl,
                            size: 104,
                            showEditBadge: true,
                            editBadgeSystemImage: "camera.fill",
                            onEditTap: {
                                isAvatarPickerPresented = true
                            }
                        )
                    }
                    .contentShape(Circle())
                    .onTapGesture {
                        isAvatarPickerPresented = true
                    }

                    Spacer().frame(height: 10)

                    Text("点击更换个性头像")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    Spacer().frame(height: 32)

                    // 表单输入区域
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("用户名称")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary.opacity(0.75))

                                Spacer()

                                Text("\(nickname.count)/16")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, 4)

                            AuthTextField(
                                text: Binding(
                                    get: { nickname },
                                    set: { newValue in
                                        nickname = String(newValue.prefix(16))
                                    }
                                ),
                                placeholder: "设置您的专属昵称（最多16字）",
                                systemImage: "person.fill",
                                isEnabled: !authStore.isLoading,
                                keyboardType: .default,
                                submitLabel: isGoogleOnlyUser ? .next : .done,
                                onSubmit: {
                                    if isGoogleOnlyUser {
                                        focusedField = .password
                                    } else if canStart {
                                        focusedField = nil
                                        submitSetup()
                                    }
                                }
                            )
                            .focused($focusedField, equals: .nickname)
                        }

                        if isGoogleOnlyUser {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("独立密码 (选填)")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary.opacity(0.75))
                                    .padding(.leading, 4)

                                AuthTextField(
                                    text: $password,
                                    placeholder: "设置登录密码（至少 6 位）",
                                    systemImage: "lock.fill",
                                    isSecure: true,
                                    isPasswordVisible: $isPasswordVisible,
                                    isError: passwordTooShort,
                                    isEnabled: !authStore.isLoading,
                                    textContentType: .newPassword,
                                    submitLabel: .next,
                                    onSubmit: { focusedField = .confirmPassword }
                                )
                                .focused($focusedField, equals: .password)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("确认密码")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary.opacity(0.75))
                                    .padding(.leading, 4)
                                    .padding(.bottom, 2)

                                AuthTextField(
                                    text: $confirmPassword,
                                    placeholder: "请再次输入密码以进行确认",
                                    systemImage: "lock.fill",
                                    isSecure: true,
                                    isPasswordVisible: $isConfirmPasswordVisible,
                                    isError: passwordMismatch,
                                    isEnabled: !authStore.isLoading && hasPassword,
                                    textContentType: .newPassword,
                                    submitLabel: .done,
                                    onSubmit: {
                                        if canStart {
                                            focusedField = nil
                                            submitSetup()
                                        }
                                    }
                                )
                                .focused($focusedField, equals: .confirmPassword)

                                if passwordMismatch {
                                    Text("两次输入的密码不一致")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.red)
                                        .padding(.leading, 6)
                                } else if passwordTooShort {
                                    Text("密码长度至少需要 6 位")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.red)
                                        .padding(.leading, 6)
                                } else {
                                    Text("设置独立密码后，未来亦可使用邮箱密码快捷登录")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 6)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 24)

                    Spacer().frame(height: 36)

                    NemoColoredGlassButton(
                        cornerRadius: 16,
                        height: 54,
                        isEnabled: canStart,
                        action: {
                            focusedField = nil
                            submitSetup()
                        }
                    ) {
                        if authStore.isLoading {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .frame(width: 22, height: 22)
                        } else {
                            HStack(spacing: 6) {
                                Text("保存并开启")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.white.opacity(canStart ? 1.0 : 0.45))

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white.opacity(canStart ? 1.0 : 0.45))
                            }
                        }
                    }
                    .padding(.horizontal, 24)

                    Spacer().frame(height: 36)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .nemoToast(message: toastMessage, style: toastStyle)
        .sheet(isPresented: $isAvatarPickerPresented) {
            AccountAvatarPickerSheet()
        }
        .onAppear {
            if nickname.isEmpty, let currentName = authStore.currentUser?.username {
                nickname = String(currentName.prefix(16))
            }
        }
        .onChange(of: authStore.errorMessage) { _, error in
            if let error {
                showToast(error, style: .error)
                authStore.clearMessages()
            }
        }
    }

    private func submitSetup() {
        Task {
            let trimmedPwd = password.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = await authStore.completeProfileSetup(
                nickname: nickname,
                password: trimmedPwd.isEmpty ? nil : trimmedPwd
            )
        }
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
