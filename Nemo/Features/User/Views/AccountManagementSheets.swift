import SwiftUI
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 1. 修改用户名抽屉

/// 修改用户名弹窗视图
public struct AccountUpdateUsernameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var usernameInput: String = ""
    @State private var localError: String?

    public init() {}

    private var currentUsername: String {
        authStore.currentUser?.username ?? ""
    }

    private var trimmedInput: String {
        usernameInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isConfirmDisabled: Bool {
        trimmedInput.isEmpty || trimmedInput.count > 16 || trimmedInput == currentUsername || authStore.isActionProcessing
    }

    public var body: some View {
        Form {
            Section {
                HStack {
                    TextField("新用户名（最多16字）", text: $usernameInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: usernameInput) { _, newValue in
                            if newValue.count > 16 {
                                usernameInput = String(newValue.prefix(16))
                            }
                            localError = nil
                        }

                    Text("\(usernameInput.count)/16")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            } header: {
                NemoSectionHeader("请输入新的用户名")
            } footer: {
                if let error = localError ?? authStore.operationError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                } else {
                    Text("请输入新的用户名，这将是您在应用中的显示名称。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button {
                    submitUsername()
                } label: {
                    HStack {
                        Spacer()
                        if authStore.isActionProcessing {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Text("确认修改")
                                .font(.headline)
                        }
                        Spacer()
                    }
                    .frame(height: 46)
                }
                .nemoPrimaryActionButtonStyle()
                .nemoCapsuleButtonBorderShape()
                .tint(.blue)
                .disabled(isConfirmDisabled)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .nemoConfigurationFormSpacing()
        .nemoTopAppBarEffect()
        .nemoSheetContainer(title: "修改用户名") {
            authStore.clearOperationMessages()
            dismiss()
        }
        .interactiveDismissDisabled(authStore.isActionProcessing)
        .onAppear {
            authStore.clearOperationMessages()
            usernameInput = currentUsername
        }
    }

    private func submitUsername() {
        guard !trimmedInput.isEmpty && trimmedInput.count <= 16 else {
            localError = "用户名需在 1~16 个字符以内"
            return
        }
        guard trimmedInput != currentUsername else {
            localError = "新用户名不能与当前用户名相同"
            return
        }
        Task {
            let success = await authStore.updateUsername(trimmedInput)
            if success {
                dismiss()
            } else {
                localError = authStore.operationError
            }
        }
    }
}

// MARK: - 2. 修改邮箱两阶段抽屉

/// 修改邮箱两阶段弹窗视图
public struct AccountUpdateEmailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var stage: Int = 0
    @State private var newEmailInput: String = ""
    @State private var otpInput: String = ""
    @State private var localError: String?

    public init() {}

    private var trimmedEmail: String {
        newEmailInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var body: some View {
        Form {
            if stage == 0 {
                Section {
                    TextField("新邮箱", text: $newEmailInput)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: newEmailInput) { _, _ in localError = nil }
                } header: {
                    NemoSectionHeader("第一步：输入新邮箱")
                } footer: {
                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else {
                        Text("请输入新的邮箱地址，我们将发送验证码。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        Task {
                            let success = await authStore.requestEmailChange(newEmail: trimmedEmail)
                            if success {
                                stage = 1
                                localError = nil
                            } else {
                                localError = authStore.operationError
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if authStore.isActionProcessing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("下一步")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                        .frame(height: 46)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.green)
                    .disabled(trimmedEmail.isEmpty || authStore.isActionProcessing)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    HStack {
                        Text("已发送至")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(trimmedEmail)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                    }

                    TextField("8 位验证码", text: $otpInput)
                        .keyboardType(.numberPad)
                        .onChange(of: otpInput) { _, newValue in
                            let digitsOnly = newValue.filter(\.isNumber)
                            otpInput = String(digitsOnly.prefix(8))
                            localError = nil
                        }
                } header: {
                    NemoSectionHeader("第二步：输入验证码")
                } footer: {
                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else {
                        Text("请输入发送至 \(trimmedEmail) 的 8 位验证码。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        guard otpInput.count == 8 else {
                            localError = "请输入 8 位验证码"
                            return
                        }
                        Task {
                            let success = await authStore.verifyEmailChange(newEmail: trimmedEmail, otp: otpInput)
                            if success {
                                dismiss()
                            } else {
                                localError = authStore.operationError
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if authStore.isActionProcessing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("确认修改")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                        .frame(height: 46)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.green)
                    .disabled(otpInput.count != 8 || authStore.isActionProcessing)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    Button {
                        stage = 0
                        otpInput = ""
                        localError = nil
                        authStore.clearOperationMessages()
                    } label: {
                        HStack {
                            Spacer()
                            Text("返回修改邮箱")
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                    .disabled(authStore.isActionProcessing)
                }
            }
        }
        .nemoConfigurationFormSpacing()
        .nemoTopAppBarEffect()
        .nemoSheetContainer(title: stage == 0 ? "修改邮箱" : "输入验证码") {
            authStore.clearOperationMessages()
            dismiss()
        }
        .interactiveDismissDisabled(authStore.isActionProcessing)
        .onAppear {
            authStore.clearOperationMessages()
            newEmailInput = authStore.currentUser?.email ?? ""
        }
    }
}

// MARK: - 3. 重置密码三阶段抽屉

/// 重置密码三阶段弹窗视图
public struct AccountResetPasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    public var initialEmail: String

    @State private var stage: Int = 0
    @State private var emailInput: String = ""
    @State private var otpInput: String = ""
    @State private var newPasswordInput: String = ""
    @State private var confirmPasswordInput: String = ""
    @State private var isPasswordVisible: Bool = false
    @State private var localError: String?

    public init(initialEmail: String = "") {
        self.initialEmail = initialEmail
    }

    private var trimmedEmail: String {
        emailInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var sheetTitle: String {
        switch stage {
        case 1: return "输入验证码"
        case 2: return "设置新密码"
        default: return "重置密码"
        }
    }

    public var body: some View {
        Form {
            if stage == 0 {
                Section {
                    TextField("邮箱地址", text: $emailInput)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: emailInput) { _, _ in localError = nil }
                } header: {
                    NemoSectionHeader("第一步：确认邮箱地址")
                } footer: {
                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else {
                        Text("我们将向您的邮箱发送验证码。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        Task {
                            let success = await authStore.requestPasswordResetOtp(email: trimmedEmail)
                            if success {
                                stage = 1
                                localError = nil
                            } else {
                                localError = authStore.operationError
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if authStore.isActionProcessing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("下一步")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                        .frame(height: 46)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.orange)
                    .disabled(trimmedEmail.isEmpty || authStore.isActionProcessing)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            } else if stage == 1 {
                Section {
                    HStack {
                        Text("已发送至")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(trimmedEmail)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                    }

                    TextField("8 位验证码", text: $otpInput)
                        .keyboardType(.numberPad)
                        .onChange(of: otpInput) { _, newValue in
                            let digitsOnly = newValue.filter(\.isNumber)
                            otpInput = String(digitsOnly.prefix(8))
                            localError = nil
                        }
                } header: {
                    NemoSectionHeader("第二步：输入验证码")
                } footer: {
                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else {
                        Text("请输入发送至 \(trimmedEmail) 的 8 位验证码。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        guard otpInput.count == 8 else {
                            localError = "请输入 8 位验证码"
                            return
                        }
                        Task {
                            let success = await authStore.verifyPasswordResetOtp(email: trimmedEmail, otp: otpInput)
                            if success {
                                stage = 2
                                localError = nil
                            } else {
                                localError = authStore.operationError
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if authStore.isActionProcessing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("下一步")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                        .frame(height: 46)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.orange)
                    .disabled(otpInput.count != 8 || authStore.isActionProcessing)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    Button {
                        stage = 0
                        otpInput = ""
                        localError = nil
                        authStore.clearOperationMessages()
                    } label: {
                        HStack {
                            Spacer()
                            Text("返回重新发送")
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                    .disabled(authStore.isActionProcessing)
                }
            } else {
                Section {
                    HStack {
                        if isPasswordVisible {
                            TextField("新密码（不少于 8 位）", text: $newPasswordInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("新密码（不少于 8 位）", text: $newPasswordInput)
                        }

                        Button {
                            isPasswordVisible.toggle()
                        } label: {
                            Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    if isPasswordVisible {
                        TextField("确认新密码", text: $confirmPasswordInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("确认新密码", text: $confirmPasswordInput)
                    }
                } header: {
                    NemoSectionHeader("第三步：设置新密码")
                } footer: {
                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else {
                        Text("验证成功，请设置您的新密码（长度至少为 8 位）。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        guard newPasswordInput.count >= 8 else {
                            localError = "密码长度至少为 8 位"
                            return
                        }
                        guard newPasswordInput == confirmPasswordInput else {
                            localError = "两次输入的密码不一致"
                            return
                        }
                        Task {
                            let success = await authStore.completePasswordReset(newPassword: newPasswordInput)
                            if success {
                                dismiss()
                            } else {
                                localError = authStore.operationError
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if authStore.isActionProcessing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("重置密码")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                        .frame(height: 46)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.orange)
                    .disabled(newPasswordInput.isEmpty || confirmPasswordInput.isEmpty || authStore.isActionProcessing)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
        }
        .nemoConfigurationFormSpacing()
        .nemoTopAppBarEffect()
        .nemoSheetContainer(title: sheetTitle) {
            authStore.clearOperationMessages()
            dismiss()
        }
        .interactiveDismissDisabled(authStore.isActionProcessing)
        .onAppear {
            authStore.clearOperationMessages()
            emailInput = authStore.currentUser?.email ?? initialEmail
        }
    }
}

// MARK: - 4. 注销账户两阶段高危抽屉

/// 注销账户两阶段弹窗视图
public struct AccountDeleteConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var stage: Int = 0
    @State private var credentialInput: String = ""
    @State private var isRiskAcknowledged: Bool = false
    @State private var localError: String?

    public init() {}

    private var isGoogleOnly: Bool {
        authStore.currentUser?.isOnlyGoogleIdentity == true
    }

    private var currentEmail: String {
        authStore.currentUser?.email ?? ""
    }

    public var body: some View {
        Form {
            if stage == 0 {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("注销账户是不可逆的操作，将永久删除您的所有数据，包括：")
                            .font(.subheadline)
                            .foregroundStyle(.primary)

                        VStack(alignment: .leading, spacing: 6) {
                            Label("学习进度和统计数据", systemImage: "chart.bar.xaxis")
                            Label("测试记录和错题记录", systemImage: "checklist")
                            Label("个人设置和偏好", systemImage: "slider.horizontal.3")
                            Label("头像和用户信息", systemImage: "person.crop.circle")
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    NemoSectionHeader("风险说明")
                }

                Section {
                    if isGoogleOnly {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("请输入当前邮箱以确认注销：")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Text(currentEmail)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.blue)
                        }
                        .padding(.vertical, 2)

                        TextField("邮箱地址", text: $credentialInput)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: credentialInput) { _, _ in localError = nil }
                    } else {
                        Text("请输入您的密码以确认注销：")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        SecureField("验证登录密码", text: $credentialInput)
                            .onChange(of: credentialInput) { _, _ in localError = nil }
                    }
                } header: {
                    NemoSectionHeader("身份凭据核验")
                } footer: {
                    if let error = localError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        verifyCredentialAndAdvance()
                    } label: {
                        HStack {
                            Spacer()
                            Text("下一步")
                                .font(.headline)
                            Spacer()
                        }
                        .frame(height: 46)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.red)
                    .disabled(credentialInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.title2)
                                .foregroundStyle(.red)

                            Text("最终确认")
                                .font(.headline)
                                .foregroundStyle(.red)
                        }

                        Text("您确定要永久注销您的账户吗？\n此操作无法撤销！")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.red)
                    }
                    .padding(.vertical, 4)

                    Toggle("我已知晓并自愿承担所有数据丢失风险", isOn: $isRiskAcknowledged)
                        .font(.subheadline)
                        .tint(.red)
                } footer: {
                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        Task {
                            let success = await authStore.deleteAccount(credential: credentialInput)
                            if success {
                                dismiss()
                            } else {
                                localError = authStore.operationError
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if authStore.isActionProcessing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("确认注销")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                        .frame(height: 46)
                    }
                    .nemoPrimaryActionButtonStyle()
                    .nemoCapsuleButtonBorderShape()
                    .tint(.red)
                    .disabled(!isRiskAcknowledged || authStore.isActionProcessing)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    Button {
                        stage = 0
                        isRiskAcknowledged = false
                        localError = nil
                        authStore.clearOperationMessages()
                    } label: {
                        HStack {
                            Spacer()
                            Text("返回")
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                    .disabled(authStore.isActionProcessing)
                }
            }
        }
        .nemoConfigurationFormSpacing()
        .nemoTopAppBarEffect()
        .nemoSheetContainer(title: "注销账户") {
            authStore.clearOperationMessages()
            dismiss()
        }
        .interactiveDismissDisabled(authStore.isActionProcessing)
        .onAppear {
            authStore.clearOperationMessages()
        }
    }

    private func verifyCredentialAndAdvance() {
        let trimmed = credentialInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if isGoogleOnly {
            guard trimmed.lowercased() == currentEmail.lowercased() else {
                localError = "邮箱输入不匹配，请重新输入"
                return
            }
        } else {
            guard !credentialInput.isEmpty else {
                localError = "请输入密码"
                return
            }
        }
        localError = nil
        stage = 1
    }
}

// MARK: - 5. 头像编辑与预设选择抽屉

/// 编辑头像抽屉视图（支持相册、拍照、16 款预设头像及移除）
public struct AccountAvatarPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isCameraPresented: Bool = false
    @State private var isPresetGridPresented: Bool = false
    @State private var localError: String?

    public init() {}

    private var currentAvatarUrl: String? {
        authStore.currentUser?.avatarUrl
    }

    private var currentUsername: String {
        authStore.currentUser?.username ?? "用户"
    }

    private var statusHintText: String {
        if authStore.isActionProcessing {
            return "正在处理头像…"
        }
        if currentAvatarUrl?.isEmpty != false {
            return "尚未设置个性头像"
        }
        return "当前的视觉识别符号"
    }

    private let presetColumns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 4)

    public var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // 当前头像预览与状态说明
                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                            .frame(width: 124, height: 124)

                        NemoAvatarView(
                            username: currentUsername,
                            avatarUrl: currentAvatarUrl,
                            size: 112
                        )
                        .overlay {
                            Circle()
                                .strokeBorder(Color.nemoSecondaryGroupedBackground, lineWidth: 2)
                        }

                        if authStore.isActionProcessing {
                            Circle()
                                .fill(Color.black.opacity(0.45))
                                .frame(width: 112, height: 112)
                                .overlay {
                                    ProgressView()
                                        .tint(.white)
                                }
                        }
                    }

                    Text(statusHintText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 8)

                // 四宫格操作入口
                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            avatarActionTile(
                                icon: "photo.on.rectangle.angled",
                                title: "相册",
                                tint: .blue
                            )
                        }
                        .buttonStyle(NemoPressableButtonStyle())
                        .disabled(authStore.isActionProcessing)

                        Button {
                            localError = nil
                            isCameraPresented = true
                        } label: {
                            avatarActionTile(
                                icon: "camera.fill",
                                title: "拍照",
                                tint: .green
                            )
                        }
                        .buttonStyle(NemoPressableButtonStyle())
                        .disabled(authStore.isActionProcessing)
                    }

                    HStack(spacing: 14) {
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                                isPresetGridPresented.toggle()
                            }
                        } label: {
                            avatarActionTile(
                                icon: "paintpalette.fill",
                                title: "预设",
                                tint: .purple
                            )
                        }
                        .buttonStyle(NemoPressableButtonStyle())
                        .disabled(authStore.isActionProcessing)

                        if let url = currentAvatarUrl, !url.isEmpty {
                            Button(role: .destructive) {
                                Task {
                                    let success = await authStore.updateAvatar(avatarUrl: "")
                                    if success {
                                        dismiss()
                                    } else {
                                        localError = authStore.operationError
                                    }
                                }
                            } label: {
                                avatarActionTile(
                                    icon: "trash.fill",
                                    title: "移除",
                                    tint: .red
                                )
                            }
                            .buttonStyle(NemoPressableButtonStyle())
                            .disabled(authStore.isActionProcessing)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: 74)
                        }
                    }
                }

                // 16 款预设渐变头像面板
                if isPresetGridPresented {
                    NemoCard(cornerRadius: 18, padding: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("选择预设头像")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("从精美的渐变色头像中选择一个")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            LazyVGrid(columns: presetColumns, spacing: 14) {
                                ForEach(NemoPresetAvatar.allPresets) { preset in
                                    let isSelected = NemoPresetAvatar.resolve(from: currentAvatarUrl)?.id == preset.id
                                    Button {
                                        Task {
                                            let success = await authStore.updateAvatar(avatarUrl: preset.protocolPath)
                                            if success {
                                                dismiss()
                                            } else {
                                                localError = authStore.operationError
                                            }
                                        }
                                    } label: {
                                        VStack(spacing: 6) {
                                            NemoAvatarView(
                                                username: currentUsername,
                                                avatarUrl: preset.protocolPath,
                                                size: 58
                                            )
                                            .overlay {
                                                if isSelected {
                                                    Circle()
                                                        .strokeBorder(Color.accentColor, lineWidth: 3)
                                                }
                                            }

                                            Text(preset.name)
                                                .font(.caption2.weight(isSelected ? .bold : .regular))
                                                .foregroundStyle(isSelected ? .primary : .secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(authStore.isActionProcessing)
                                }
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if let error = localError ?? authStore.operationError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Color.nemoGroupedBackground)
        .nemoTopAppBarEffect()
        .nemoSheetContainer(title: "编辑头像") {
            authStore.clearOperationMessages()
            dismiss()
        }
        .interactiveDismissDisabled(authStore.isActionProcessing)
        .onAppear {
            authStore.clearOperationMessages()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await handleGallerySelection(newItem)
            }
        }
        .fullScreenCover(isPresented: $isCameraPresented) {
            NemoCameraPickerView(
                onImageCaptured: { jpegData in
                    isCameraPresented = false
                    Task {
                        await uploadAvatarData(jpegData)
                    }
                },
                onUnavailable: {
                    isCameraPresented = false
                    localError = "未找到可用的系统相机"
                },
                onCancel: {
                    isCameraPresented = false
                }
            )
        }
    }

    @ViewBuilder
    private func avatarActionTile(icon: String, title: String, tint: Color) -> some View {
        let resolvedTint = authStore.isActionProcessing ? tint.opacity(0.45) : tint
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
            Text(title)
                .font(.subheadline.weight(.medium))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 74)
        .background(resolvedTint)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func handleGallerySelection(_ item: PhotosPickerItem) async {
        selectedPhotoItem = nil
        do {
            guard let rawData = try await item.loadTransferable(type: Data.self) else {
                localError = "无法读取所选图片"
                return
            }
            let maxBytes = 20 * 1024 * 1024
            if rawData.count > maxBytes {
                localError = "图片大小超过 20MB 限制"
                return
            }
            let uploadData: Data
            #if canImport(UIKit)
            if let image = UIImage(data: rawData),
               let jpegData = image.jpegData(compressionQuality: 0.85) {
                uploadData = jpegData
            } else {
                uploadData = rawData
            }
            #else
            uploadData = rawData
            #endif
            await uploadAvatarData(uploadData)
        } catch {
            localError = "无法读取所选图片"
        }
    }

    private func uploadAvatarData(_ data: Data) async {
        let maxBytes = 20 * 1024 * 1024
        guard data.count <= maxBytes else {
            localError = "图片大小超过 20MB 限制"
            return
        }
        let success = await authStore.uploadAvatar(imageData: data)
        if success {
            dismiss()
        } else {
            localError = authStore.operationError
        }
    }
}
