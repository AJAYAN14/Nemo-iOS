import SwiftUI

/// 账户管理与安全设置主视图
///
/// 提供个人资料展示、头像更换、用户名与邮箱修改、密码重置、注销账户及安全退出登录能力。
public struct AccountManagementView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    private let isModalMode: Bool

    @State private var isAvatarPickerSheetPresented: Bool = false
    @State private var isUpdateUsernameSheetPresented: Bool = false
    @State private var isUpdateEmailSheetPresented: Bool = false
    @State private var isResetPasswordSheetPresented: Bool = false
    @State private var isDeleteAccountSheetPresented: Bool = false
    @State private var isLogoutAlertPresented: Bool = false

    @State private var toastMessage: String? = nil
    @State private var toastStyle: NemoToastStyle = .success
    @State private var toastTask: Task<Void, Never>? = nil

    /// 初始化账户管理主视图
    /// - Parameter isModalMode: 是否以居中模态弹窗形式展示（适用于平板端快捷入口），默认值为 `false`
    public init(isModalMode: Bool = false) {
        self.isModalMode = isModalMode
    }

    private var currentUser: User? {
        authStore.currentUser
    }

    private var hasAnySheetPresented: Bool {
        isAvatarPickerSheetPresented
            || isUpdateUsernameSheetPresented
            || isUpdateEmailSheetPresented
            || isResetPasswordSheetPresented
            || isDeleteAccountSheetPresented
    }

    public var body: some View {
        Group {
            if isModalMode {
                NavigationStack {
                    mainListContent
                        .navigationTitle(currentUser?.email ?? "未登录")
                        .nemoInlinePageTitle()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                NemoSheetCloseButton {
                                    dismiss()
                                }
                            }
                        }
                }
                .nemoModalPresentation(.form)
                .nemoSheetSurface()
            } else {
                mainListContent
                    .navigationTitle("账户管理")
                    .nemoInlinePageTitle()
                    .background {
                        NemoTabBarFollowsThePush()
                    }
            }
        }
        .nemoToast(message: toastMessage, style: toastStyle)
        .sheet(isPresented: $isAvatarPickerSheetPresented) {
            AccountAvatarPickerSheet()
        }
        .sheet(isPresented: $isUpdateUsernameSheetPresented) {
            AccountUpdateUsernameSheet()
        }
        .sheet(isPresented: $isUpdateEmailSheetPresented) {
            AccountUpdateEmailSheet()
        }
        .sheet(isPresented: $isResetPasswordSheetPresented) {
            AccountResetPasswordSheet()
        }
        .sheet(isPresented: $isDeleteAccountSheetPresented) {
            AccountDeleteConfirmationSheet()
        }
        .alert("即将清除数据", isPresented: $isLogoutAlertPresented) {
            Button("取消", role: .cancel) {}
            Button("直接退出", role: .destructive) {
                Task {
                    let success = await authStore.logoutWithNuclearClear()
                    if success {
                        dismiss()
                    }
                }
            }
        } message: {
            Text("退出登录将永久删除本机的学习进度和统计数据。此操作不可恢复。")
        }
        .onChange(of: authStore.operationSuccess) { _, newValue in
            guard let message = newValue, !message.isEmpty else { return }
            showToast(message, style: .success)
            authStore.clearOperationMessages()
        }
        .onChange(of: authStore.operationError) { _, newValue in
            guard !hasAnySheetPresented, let message = newValue, !message.isEmpty else { return }
            showToast(message, style: .error)
            authStore.clearOperationMessages()
        }
        .onChange(of: authStore.isLoggedIn) { _, isLoggedIn in
            if !isLoggedIn {
                dismiss()
            }
        }
        .onDisappear {
            toastTask?.cancel()
        }
    }

    private var mainListContent: some View {
        List {
            // MARK: - 头部个人资料区
            Section {
                if isModalMode {
                    modalProfileHeader
                } else {
                    standardProfileHeader
                }
            }

            // MARK: - 个人信息
            Section {
                Button {
                    isUpdateUsernameSheetPresented = true
                } label: {
                    accountRow(
                        icon: "person.text.rectangle.fill",
                        tint: .blue,
                        title: "修改用户名",
                        value: currentUser?.username
                    )
                }
                .buttonStyle(.plain)

                if currentUser?.isOnlyGoogleIdentity != true {
                    Button {
                        isUpdateEmailSheetPresented = true
                    } label: {
                        accountRow(
                            icon: "envelope.fill",
                            tint: .green,
                            title: "修改邮箱",
                            value: currentUser?.email
                        )
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                NemoSectionHeader("个人信息")
            } footer: {
                if currentUser?.isOnlyGoogleIdentity == true {
                    Text("当前账户由 Google 账号快捷登录托管，暂不支持修改绑定邮箱。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            // MARK: - 安全
            Section {
                Button {
                    isResetPasswordSheetPresented = true
                } label: {
                    accountRow(
                        icon: "lock.rotation",
                        tint: .orange,
                        title: "重置密码"
                    )
                }
                .buttonStyle(.plain)
            } header: {
                NemoSectionHeader("安全")
            }

            // MARK: - 危险区域
            Section {
                Button(role: .destructive) {
                    isDeleteAccountSheetPresented = true
                } label: {
                    accountRow(
                        icon: "trash.fill",
                        tint: .red,
                        title: "注销账户",
                        titleColor: .red
                    )
                }
                .buttonStyle(.plain)
            } header: {
                NemoSectionHeader("危险区域")
            } footer: {
                Text("注销账户将永久清除云端学习进度、测试记录与个人资料，无法撤销。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            // MARK: - 退出登录
            Section {
                Button(role: .destructive) {
                    isLogoutAlertPresented = true
                } label: {
                    HStack(spacing: 8) {
                        if authStore.isActionProcessing {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Text("退出登录")
                                .font(.headline)
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                }
                .nemoPrimaryActionButtonStyle()
                .nemoCapsuleButtonBorderShape()
                .tint(.red)
                .disabled(authStore.isActionProcessing)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .nemoConfigurationFormSpacing()
        .nemoTopAppBarEffect()
    }

    // MARK: - 头部视图排版

    private var standardProfileHeader: some View {
        HStack(spacing: 18) {
            NemoAvatarView(
                username: currentUser?.username ?? "用户",
                avatarUrl: currentUser?.avatarUrl,
                size: 80,
                showEditBadge: true,
                editBadgeSystemImage: "pencil"
            ) {
                isAvatarPickerSheetPresented = true
            }
            .accessibilityLabel("编辑头像")

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(currentUser?.username ?? "未登录")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if currentUser?.isOnlyGoogleIdentity == true {
                        GoogleIconView()
                            .frame(width: 18, height: 18)
                            .accessibilityLabel("Google 快捷登录账号")
                    }
                }

                Text((currentUser?.email?.isEmpty == false ? currentUser?.email : nil) ?? "未登录")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
    }

    private var modalProfileHeader: some View {
        VStack(spacing: 12) {
            NemoAvatarView(
                username: currentUser?.username ?? "用户",
                avatarUrl: currentUser?.avatarUrl,
                size: 84,
                showEditBadge: true,
                editBadgeSystemImage: "camera.fill"
            ) {
                isAvatarPickerSheetPresented = true
            }
            .accessibilityLabel("编辑头像")

            HStack(spacing: 6) {
                Text(currentUser?.username ?? "用户")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if currentUser?.isOnlyGoogleIdentity == true {
                    GoogleIconView()
                        .frame(width: 18, height: 18)
                        .accessibilityLabel("Google 快捷登录账号")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    private func accountRow(
        icon: String,
        tint: Color,
        title: String,
        titleColor: Color = .primary,
        value: String? = nil
    ) -> some View {
        HStack(spacing: 12) {
            NemoSettingIcon(systemName: icon, tint: tint)

            Text(title)
                .font(.body)
                .foregroundStyle(titleColor)

            Spacer(minLength: 8)

            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private func showToast(_ message: String, style: NemoToastStyle) {
        toastTask?.cancel()
        toastStyle = style
        toastMessage = message
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            toastMessage = nil
        }
    }
}

#Preview {
    NavigationStack {
        AccountManagementView()
            .environment(AuthStore(authService: MockAuthService(initialUser: User(
                id: "preview_user",
                username: "佐藤健太郎",
                email: "satou@nemo.jp",
                avatarUrl: "preset:ocean",
                hasGoogleLinked: true,
                isOnlyGoogleIdentity: false
            ))))
    }
}
