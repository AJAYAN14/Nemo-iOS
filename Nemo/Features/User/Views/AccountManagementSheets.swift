//
//  AccountManagementSheets.swift
//  Nemo
//

import SwiftUI
import PhotosUI

// MARK: - 头像渲染辅助组件

public struct NemoAvatarView: View {
    public let avatarUrl: String?
    public let size: CGFloat
    public let showEditBadge: Bool
    public var onEditTap: (() -> Void)?

    public init(avatarUrl: String?, size: CGFloat = 80, showEditBadge: Bool = false, onEditTap: (() -> Void)? = nil) {
        self.avatarUrl = avatarUrl
        self.size = size
        self.showEditBadge = showEditBadge
        self.onEditTap = onEditTap
    }

    private var presetGradients: [LinearGradient] {
        [
            LinearGradient(colors: [.blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.purple, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.green, .mint], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.teal, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.pink, .red], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.yellow, .orange], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.cyan, .teal], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.mint, .green], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.red, .pink], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.orange, .red], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.indigo, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [.gray, .secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
        ]
    }

    @ViewBuilder
    private var avatarContent: some View {
        if let avatarUrl = avatarUrl, !avatarUrl.isEmpty {
            if avatarUrl.starts(with: "preset:"),
               let indexStr = avatarUrl.components(separatedBy: ":").last,
               let index = Int(indexStr), index >= 1, index <= presetGradients.count {
                Circle()
                    .fill(presetGradients[index - 1])
                    .frame(width: size, height: size)
                    .overlay {
                        Image(systemName: "sparkles")
                            .font(.system(size: size * 0.4, weight: .semibold))
                            .foregroundStyle(.white)
                    }
            } else if let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: size, height: size)
                            .clipShape(Circle())
                    default:
                        Circle()
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                            .frame(width: size, height: size)
                            .overlay {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: size))
                                    .foregroundStyle(.blue)
                            }
                    }
                }
            } else {
                Circle()
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .frame(width: size, height: size)
                    .overlay {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: size))
                            .foregroundStyle(.blue)
                    }
            }
        } else {
            Circle()
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: size))
                        .foregroundStyle(.blue)
                }
        }
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            avatarContent
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 3)

            if showEditBadge {
                Button {
                    onEditTap?()
                } label: {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: size * 0.32, height: size * 0.32)
                        .overlay {
                            Image(systemName: "camera.fill")
                                .font(.system(size: size * 0.16, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .overlay {
                            Circle()
                                .stroke(Color(uiColor: .systemGroupedBackground), lineWidth: 2)
                        }
                }
                .buttonStyle(.plain)
                .offset(x: 2, y: 2)
            }
        }
    }
}

// MARK: - 1. 修改用户名抽屉

public struct AccountUpdateUsernameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var usernameInput: String = ""
    @State private var localError: String?

    public init() {}

    private var isSaveDisabled: Bool {
        let trimmed = usernameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == (authStore.currentUser?.username ?? "") || authStore.isActionProcessing
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("新用户名", text: $usernameInput)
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
                    }
                } header: {
                    Text("输入新昵称")
                } footer: {
                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else {
                        Text("支持 1-16 个字符，更新后将同步至所有关联设备。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("修改用户名")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        authStore.clearOperationMessages()
                        dismiss()
                    }
                    .disabled(authStore.isActionProcessing)
                }

                ToolbarItem(placement: .confirmationAction) {
                    if authStore.isActionProcessing {
                        ProgressView()
                    } else {
                        Button("保存") {
                            Task {
                                let success = await authStore.updateUsername(usernameInput)
                                if success {
                                    dismiss()
                                } else {
                                    localError = authStore.operationError
                                }
                            }
                        }
                        .bold()
                        .disabled(isSaveDisabled)
                    }
                }
            }
            .onAppear {
                authStore.clearOperationMessages()
                usernameInput = authStore.currentUser?.username ?? ""
            }
        }
    }
}

// MARK: - 2. 修改邮箱两阶段抽屉

public struct AccountUpdateEmailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var stage: Int = 0 // 0: 输入新邮箱, 1: 输入 OTP
    @State private var newEmailInput: String = ""
    @State private var otpInput: String = ""
    @State private var localError: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                if stage == 0 {
                    Section {
                        TextField("新电子邮箱地址", text: $newEmailInput)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: newEmailInput) { _, _ in localError = nil }
                    } header: {
                        Text("第一步：输入新邮箱")
                    } footer: {
                        if let error = localError ?? authStore.operationError {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        } else {
                            Text("我们将向该邮箱发送一封包含 8 位数字验证码的确认邮件。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        Button {
                            Task {
                                let success = await authStore.requestEmailChange(newEmail: newEmailInput)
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
                                } else {
                                    Text("发送验证码")
                                        .bold()
                                }
                                Spacer()
                            }
                        }
                        .disabled(newEmailInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || authStore.isActionProcessing)
                    }
                } else {
                    Section {
                        HStack {
                            Text("已发送至")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(newEmailInput)
                                .font(.subheadline.weight(.medium))
                        }

                        TextField("8位验证码", text: $otpInput)
                            .keyboardType(.numberPad)
                            .onChange(of: otpInput) { _, newValue in
                                if newValue.count > 8 {
                                    otpInput = String(newValue.prefix(8))
                                }
                                localError = nil
                            }
                    } header: {
                        Text("第二步：输入邮件验证码")
                    } footer: {
                        if let error = localError ?? authStore.operationError {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        } else {
                            Text("请在邮件中查收 8 位数字验证码并填写。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        Button {
                            Task {
                                let success = await authStore.verifyEmailChange(newEmail: newEmailInput, otp: otpInput)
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
                                } else {
                                    Text("确认修改")
                                        .bold()
                                }
                                Spacer()
                            }
                        }
                        .disabled(otpInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 6 || authStore.isActionProcessing)

                        Button("返回重新输入邮箱") {
                            stage = 0
                            otpInput = ""
                            localError = nil
                        }
                        .foregroundStyle(.secondary)
                        .disabled(authStore.isActionProcessing)
                    }
                }
            }
            .navigationTitle("修改邮箱")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        authStore.clearOperationMessages()
                        dismiss()
                    }
                    .disabled(authStore.isActionProcessing)
                }
            }
            .onAppear {
                authStore.clearOperationMessages()
            }
        }
    }
}

// MARK: - 3. 重置密码三阶段抽屉

public struct AccountResetPasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var stage: Int = 0 // 0: 邮箱发码, 1: 验证 OTP, 2: 输入新密码
    @State private var emailInput: String = ""
    @State private var otpInput: String = ""
    @State private var newPasswordInput: String = ""
    @State private var confirmPasswordInput: String = ""
    @State private var isPasswordVisible: Bool = false
    @State private var localError: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                if stage == 0 {
                    Section {
                        TextField("账号邮箱", text: $emailInput)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: emailInput) { _, _ in localError = nil }
                    } header: {
                        Text("第一步：确认账号邮箱")
                    } footer: {
                        if let error = localError ?? authStore.operationError {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        } else {
                            Text("我们将向该邮箱发送 8 位密码重置验证码。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        Button {
                            Task {
                                let success = await authStore.requestPasswordResetOtp(email: emailInput)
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
                                } else {
                                    Text("发送重置验证码")
                                        .bold()
                                }
                                Spacer()
                            }
                        }
                        .disabled(emailInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || authStore.isActionProcessing)
                    }
                } else if stage == 1 {
                    Section {
                        HStack {
                            Text("已发送至")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(emailInput)
                                .font(.subheadline.weight(.medium))
                        }

                        TextField("8位验证码", text: $otpInput)
                            .keyboardType(.numberPad)
                            .onChange(of: otpInput) { _, newValue in
                                if newValue.count > 8 {
                                    otpInput = String(newValue.prefix(8))
                                }
                                localError = nil
                            }
                    } header: {
                        Text("第二步：输入重置验证码")
                    } footer: {
                        if let error = localError ?? authStore.operationError {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        } else {
                            Text("请输入邮件中包含的 8 位验证码完成身份核验。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        Button {
                            Task {
                                let success = await authStore.verifyPasswordResetOtp(email: emailInput, otp: otpInput)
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
                                } else {
                                    Text("核验验证码")
                                        .bold()
                                }
                                Spacer()
                            }
                        }
                        .disabled(otpInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 6 || authStore.isActionProcessing)

                        Button("重新发送验证码") {
                            stage = 0
                            otpInput = ""
                            localError = nil
                        }
                        .foregroundStyle(.secondary)
                        .disabled(authStore.isActionProcessing)
                    }
                } else {
                    Section {
                        HStack {
                            if isPasswordVisible {
                                TextField("新密码（不少于 8 位）", text: $newPasswordInput)
                            } else {
                                SecureField("新密码（不少于 8 位）", text: $newPasswordInput)
                            }
                            Button {
                                isPasswordVisible.toggle()
                            } label: {
                                Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if isPasswordVisible {
                            TextField("确认新密码", text: $confirmPasswordInput)
                        } else {
                            SecureField("确认新密码", text: $confirmPasswordInput)
                        }
                    } header: {
                        Text("第三步：设置新密码")
                    } footer: {
                        if let error = localError ?? authStore.operationError {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        } else {
                            Text("密码长度不能少于 8 位，且两次输入的密码必须一致。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        Button {
                            if newPasswordInput.count < 8 {
                                localError = "密码长度不能少于 8 位"
                                return
                            }
                            if newPasswordInput != confirmPasswordInput {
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
                                } else {
                                    Text("确认保存新密码")
                                        .bold()
                                }
                                Spacer()
                            }
                        }
                        .disabled(newPasswordInput.isEmpty || confirmPasswordInput.isEmpty || authStore.isActionProcessing)
                    }
                }
            }
            .navigationTitle("重置密码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        authStore.clearOperationMessages()
                        dismiss()
                    }
                    .disabled(authStore.isActionProcessing)
                }
            }
            .onAppear {
                authStore.clearOperationMessages()
                emailInput = authStore.currentUser?.email ?? ""
            }
        }
    }
}

// MARK: - 4. 注销账户两阶段高危抽屉

public struct AccountDeleteConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var stage: Int = 0 // 0: 凭证核验, 1: 终极二次确认
    @State private var credentialInput: String = ""
    @State private var isRiskAcknowledged: Bool = false
    @State private var localError: String?

    public init() {}

    private var isGoogleOnly: Bool {
        authStore.currentUser?.isOnlyGoogleIdentity == true
    }

    public var body: some View {
        NavigationStack {
            Form {
                if stage == 0 {
                    Section {
                        if isGoogleOnly {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("由于您是通过 Google 账号一键注册登录，为确保本人操作，请手动完整输入当前绑定的邮箱地址：")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                Text(authStore.currentUser?.email ?? "")
                                    .font(.caption.bold())
                                    .foregroundStyle(.blue)
                            }
                            .padding(.vertical, 4)

                            TextField("输入完整邮箱地址", text: $credentialInput)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .onChange(of: credentialInput) { _, _ in localError = nil }
                        } else {
                            Text("注销账号属于不可逆高危操作，请先输入当前登录密码进行安全核验：")
                                .font(.footnote)
                                .foregroundStyle(.secondary)

                            SecureField("当前账号密码", text: $credentialInput)
                                .onChange(of: credentialInput) { _, _ in localError = nil }
                        }
                    } header: {
                        Text("第一阶段：身份凭据核验")
                    } footer: {
                        if let error = localError {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }

                    Section {
                        Button {
                            let trimmed = credentialInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            if isGoogleOnly {
                                let currentEmail = authStore.currentUser?.email ?? ""
                                if trimmed.lowercased() != currentEmail.lowercased() {
                                    localError = "输入邮箱与当前账号不一致"
                                    return
                                }
                            } else {
                                if trimmed.isEmpty {
                                    localError = "请输入当前账号密码"
                                    return
                                }
                            }
                            stage = 1
                            localError = nil
                        } label: {
                            HStack {
                                Spacer()
                                Text("继续下一步")
                                    .bold()
                                    .foregroundStyle(.red)
                                Spacer()
                            }
                        }
                        .disabled(credentialInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } else {
                    Section {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.title2)
                                    .foregroundStyle(.red)

                                Text("警告：账号销毁不可逆！")
                                    .font(.headline)
                                    .foregroundStyle(.red)
                            }

                            Text("注销后，您的云端词汇学习进度、语法复习状态、FSRS 算法记忆参数、每日打卡记录及备份快照将被永久物理抹除，且无法通过任何方式恢复。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)

                        Toggle("我已知晓并自愿承担所有数据丢失风险", isOn: $isRiskAcknowledged)
                            .font(.subheadline)
                    } header: {
                        Text("第二阶段：终极危险确认")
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
                                } else {
                                    Text("确认物理注销账号")
                                        .bold()
                                }
                                Spacer()
                            }
                        }
                        .disabled(!isRiskAcknowledged || authStore.isActionProcessing)
                    }
                }
            }
            .navigationTitle("注销账户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        authStore.clearOperationMessages()
                        dismiss()
                    }
                    .disabled(authStore.isActionProcessing)
                }
            }
            .onAppear {
                authStore.clearOperationMessages()
            }
        }
    }
}

// MARK: - 5. 头像选择抽屉（16款预设渐变/相册/移除）

public struct AccountAvatarPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var authStore

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var localError: String?

    public init() {}

    private let presetCount: Int = 16

    private let columns = [
        GridItem(.adaptive(minimum: 64), spacing: 16)
    ]

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 当前头像预览
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            NemoAvatarView(avatarUrl: authStore.currentUser?.avatarUrl, size: 84)
                            Text("当前头像")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.top, 10)

                    // 相册选择
                    VStack(alignment: .leading, spacing: 10) {
                        Text("自定义相册")
                            .font(.headline)
                            .foregroundStyle(.primary)

                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            HStack(spacing: 12) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 20))
                                    .foregroundStyle(.blue)

                                Text("从手机相册中选择新照片")
                                    .font(.body)
                                    .foregroundStyle(.primary)

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                            }
                            .padding()
                            .background(Color(uiColor: .secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .onChange(of: selectedPhotoItem) { _, newItem in
                            guard let newItem = newItem else { return }
                            Task {
                                if let data = try? await newItem.loadTransferable(type: Data.self) {
                                    // 限制体积小于 20MB
                                    if data.count > 20 * 1024 * 1024 {
                                        localError = "选取的图片体积不能超过 20MB"
                                        return
                                    }
                                    let uploadData: Data
                                    #if canImport(UIKit)
                                    if let uiImage = UIImage(data: data), let compressed = uiImage.jpegData(compressionQuality: 0.7) {
                                        uploadData = compressed
                                    } else {
                                        uploadData = data
                                    }
                                    #else
                                    uploadData = data
                                    #endif
                                    let base64String = "data:image/jpeg;base64," + uploadData.base64EncodedString()
                                    let success = await authStore.updateAvatar(avatarUrl: base64String)
                                    if success {
                                        dismiss()
                                    } else {
                                        localError = authStore.operationError
                                    }
                                }
                            }
                        }
                    }

                    // 预设多彩渐变系列
                    VStack(alignment: .leading, spacing: 10) {
                        Text("精选色彩预设")
                            .font(.headline)
                            .foregroundStyle(.primary)

                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(1...presetCount, id: \.self) { index in
                                let protocolUrl = "preset:\(index)"
                                let isSelected = (authStore.currentUser?.avatarUrl == protocolUrl)

                                Button {
                                    Task {
                                        let success = await authStore.updateAvatar(avatarUrl: protocolUrl)
                                        if success {
                                            dismiss()
                                        } else {
                                            localError = authStore.operationError
                                        }
                                    }
                                } label: {
                                    NemoAvatarView(avatarUrl: protocolUrl, size: 64)
                                        .overlay {
                                            if isSelected {
                                                Circle()
                                                    .stroke(Color.blue, lineWidth: 3)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    // 移除头像
                    if authStore.currentUser?.avatarUrl != nil {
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
                            HStack {
                                Spacer()
                                Image(systemName: "trash")
                                Text("恢复默认头像")
                                Spacer()
                            }
                            .padding()
                            .background(Color(uiColor: .secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }

                    if let error = localError ?? authStore.operationError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .padding(.horizontal)
                    }
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("更换头像")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        authStore.clearOperationMessages()
                        dismiss()
                    }
                }
            }
        }
    }
}
