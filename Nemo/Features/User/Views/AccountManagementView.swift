//
//  AccountManagementView.swift
//  Nemo
//

import SwiftUI

/// 账户管理与安全设置主视图
///
/// 遵循 Apple 原生 HIG，提供个人信息维护、邮箱变更、密码重置、高危注销及单用户核清理登出能力。
public struct AccountManagementView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    // 各种弹窗抽屉状态
    @State private var isAvatarPickerSheetPresented: Bool = false
    @State private var isUpdateUsernameSheetPresented: Bool = false
    @State private var isUpdateEmailSheetPresented: Bool = false
    @State private var isResetPasswordSheetPresented: Bool = false
    @State private var isDeleteAccountSheetPresented: Bool = false
    @State private var isLogoutAlertPresented: Bool = false

    public init() {}

    private var currentUser: User? {
        authStore.currentUser
    }

    public var body: some View {
        List {
            // MARK: - 头部个人资料大卡片
            Section {
                VStack(spacing: 16) {
                    NemoAvatarView(
                        avatarUrl: currentUser?.avatarUrl,
                        size: 80,
                        showEditBadge: true,
                        onEditTap: {
                            isAvatarPickerSheetPresented = true
                        }
                    )

                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            Text(currentUser?.username ?? "Nemo 用户")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if currentUser?.hasGoogleLinked == true {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(.blue)
                            }
                        }

                        if let email = currentUser?.email, !email.isEmpty {
                            Text(email)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        if currentUser?.hasGoogleLinked == true {
                            HStack(spacing: 4) {
                                Image(systemName: "g.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                                Text("已绑定 Google 账号")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 2)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color(uiColor: .secondarySystemGroupedBackground))
            }

            // MARK: - 分组 1: 个人信息
            Section {
                Button {
                    isUpdateUsernameSheetPresented = true
                } label: {
                    HStack {
                        Label("修改用户名", systemImage: "person.text.rectangle")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(currentUser?.username ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                }

                // 纯 Google 登录用户根据规格隐藏修改邮箱项
                if !(currentUser?.isOnlyGoogleIdentity ?? false) {
                    Button {
                        isUpdateEmailSheetPresented = true
                    } label: {
                        HStack {
                            Label("修改邮箱", systemImage: "envelope")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(currentUser?.email ?? "")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            } header: {
                NemoSectionHeader("个人信息")
            } footer: {
                if currentUser?.isOnlyGoogleIdentity == true {
                    Text("当前账户由 Google Provider 托管，暂不支持直接修改绑定邮箱。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            // MARK: - 分组 2: 安全设置
            Section {
                Button {
                    isResetPasswordSheetPresented = true
                } label: {
                    HStack {
                        Label("重置密码", systemImage: "lock.rotation")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                }
            } header: {
                NemoSectionHeader("安全设置")
            } footer: {
                Text("建议定期更新密码以保障您的学习与进度资产安全。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            // MARK: - 分组 3: 危险区域
            Section {
                Button(role: .destructive) {
                    isDeleteAccountSheetPresented = true
                } label: {
                    HStack {
                        Label("注销账户", systemImage: "xmark.shield.fill")
                            .foregroundStyle(.red)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                }
            } header: {
                NemoSectionHeader("危险区域")
            } footer: {
                Text("注销账户将永久级联清除您在云端的所有词库进度与学习历史，不可恢复。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            // MARK: - 底部独立操作: 退出登录
            Section {
                Button(role: .destructive) {
                    isLogoutAlertPresented = true
                } label: {
                    HStack {
                        Spacer()
                        if authStore.isActionProcessing {
                            ProgressView()
                        } else {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                            Text("退出登录")
                                .bold()
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
                .disabled(authStore.isActionProcessing)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("账户管理")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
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
        .alert("退出登录", isPresented: $isLogoutAlertPresented) {
            Button("取消", role: .cancel) {}
            Button("退出登录", role: .destructive) {
                Task {
                    let success = await authStore.logoutWithNuclearClear()
                    if success {
                        dismiss()
                    }
                }
            }
        } message: {
            Text("确定要退出当前账号吗？为了保障单用户隐私隔离，本地会话将被安全抹除。")
        }
        .onChange(of: authStore.isLoggedIn) { _, isLoggedIn in
            if !isLoggedIn {
                dismiss()
            }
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
                hasGoogleLinked: true,
                isOnlyGoogleIdentity: false
            ))))
    }
}
