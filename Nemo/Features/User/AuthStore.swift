import SwiftUI
import Foundation

/// 认证流程所处的交互阶段
public enum AuthStage: Hashable, Sendable {
    case welcome
    case login
    case register
}

/// 顶层导航鉴权受控状态
public enum AuthNavigationState: Equatable, Sendable {
    case launching
    case unauthenticated
    case authenticating
    case authenticated
}

/// 全局用户认证与会话状态管理中枢
@MainActor
@Observable
public final class AuthStore {
    public var currentUser: User?
    public var currentStage: AuthStage = .welcome
    public var isLoading: Bool = false
    public var errorMessage: String?
    public var successMessage: String?
    public var isSessionResolved: Bool = false

    /// 账户管理与异步操作专有状态
    public var isActionProcessing: Bool = false
    public var operationError: String?
    public var operationSuccess: String?

    /// 重置密码流程保护标记（避免未登录找回密码验证 OTP 后过早切走界面）
    public var isPasswordResetInProgress: Bool = false

    /// 新用户首次登录后是否需要进入完善名片引导页
    public var needsProfileSetup: Bool = false

    /// 老用户主动登录成功后是否展示云端备份恢复引导页
    public var needsCloudRestorePrompt: Bool = false

    /// 当前是否已处于有效登录状态
    public var isLoggedIn: Bool {
        currentUser != nil
    }

    /// 统一全局导航流转状态
    public var navigationState: AuthNavigationState {
        if !isSessionResolved {
            return .launching
        }
        if isLoading {
            return .authenticating
        }
        if isLoggedIn {
            return .authenticated
        }
        return .unauthenticated
    }

    private let authService: AuthService

    public init(authService: AuthService = SupabaseAuthService.shared) {
        self.authService = authService
    }

    /// 应用冷启动或初始化时解析并恢复本地会话
    public func resolveSession() async {
        do {
            currentUser = try await authService.currentSessionUser()
            isSessionResolved = true
        } catch {
            isSessionResolved = true
        }

        // 持续监听认证会话变更
        await authService.observeAuthState { [weak self] updatedUser in
            Task { @MainActor in
                self?.currentUser = updatedUser
                self?.isSessionResolved = true
            }
        }
    }

    /// 邮箱密码登录
    @discardableResult
    public func login(email: String, password: String) async -> Bool {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            errorMessage = "请输入邮箱和密码"
            return false
        }

        guard trimmedEmail.contains("@") else {
            errorMessage = "请输入有效的电子邮箱地址"
            return false
        }

        isLoading = true
        errorMessage = nil
        successMessage = nil

        do {
            let user = try await authService.login(email: trimmedEmail, password: password)
            currentUser = user
            needsProfileSetup = user.isNewUser
            needsCloudRestorePrompt = !user.isNewUser
            isLoading = false
            successMessage = "登录成功"
            return true
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// 邮箱密码注册
    @discardableResult
    public func register(username: String, email: String, password: String) async -> Bool {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            errorMessage = "请补全邮箱和密码"
            return false
        }

        guard trimmedEmail.contains("@") else {
            errorMessage = "请输入有效的电子邮箱地址"
            return false
        }

        guard password.count >= 8 else {
            errorMessage = "密码长度不能少于 8 位"
            return false
        }

        let trimmedName = String(username.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        let emailPrefix = trimmedEmail.split(separator: "@").first.map { String($0.prefix(16)) } ?? "用户"
        let finalUsername = trimmedName.isEmpty ? emailPrefix : trimmedName

        isLoading = true
        errorMessage = nil
        successMessage = nil

        do {
            let user = try await authService.register(username: finalUsername, email: trimmedEmail, password: password)
            currentUser = user
            needsProfileSetup = user.isNewUser
            needsCloudRestorePrompt = false
            isLoading = false
            successMessage = "注册成功"
            return true
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Google 快捷登录
    @discardableResult
    public func signInWithGoogle() async -> Bool {
        isLoading = true
        errorMessage = nil
        successMessage = nil

        do {
            let user = try await authService.signInWithGoogle()
            currentUser = user
            needsProfileSetup = user.isNewUser
            needsCloudRestorePrompt = !user.isNewUser
            isLoading = false
            successMessage = "Google 登录成功"
            return true
        } catch {
            isLoading = false
            errorMessage = "Google 登录失败: \(error.localizedDescription)"
            return false
        }
    }

    /// 跳过新用户完善名片引导
    public func skipProfileSetup() {
        needsProfileSetup = false
    }

    /// 结束老用户登录后云端备份恢复引导
    public func completeCloudRestorePrompt() {
        needsCloudRestorePrompt = false
    }

    /// 保存新用户完善名片（昵称与可选独立密码）
    @discardableResult
    public func completeProfileSetup(nickname: String, password: String?) async -> Bool {
        guard !isLoading else { return false }
        isLoading = true
        errorMessage = nil

        if let password, !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            do {
                try await authService.completePasswordReset(newPassword: password)
            } catch {
                isLoading = false
                errorMessage = "设置密码失败: \(error.localizedDescription)"
                return false
            }
        }

        let cleanNickname = String(nickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        if !cleanNickname.isEmpty, cleanNickname != currentUser?.username {
            do {
                let updated = try await authService.updateUsername(newUsername: cleanNickname)
                currentUser = updated
            } catch {
                isLoading = false
                errorMessage = "设置昵称失败: \(error.localizedDescription)"
                return false
            }
        }

        isLoading = false
        needsProfileSetup = false
        return true
    }

    /// 退出登录
    public func logout() async {
        isLoading = true
        do {
            try await authService.logout()
            currentUser = nil
            currentStage = .welcome
            needsProfileSetup = false
            needsCloudRestorePrompt = false
            isPasswordResetInProgress = false
            isSessionResolved = true
            isLoading = false
        } catch {
            currentUser = nil
            currentStage = .welcome
            needsProfileSetup = false
            needsCloudRestorePrompt = false
            isPasswordResetInProgress = false
            isSessionResolved = true
            isLoading = false
        }
    }

    /// 清理全局提示消息
    public func clearMessages() {
        errorMessage = nil
        successMessage = nil
    }

    /// 清理账户操作专属提示消息
    public func clearOperationMessages() {
        operationError = nil
        operationSuccess = nil
    }

    // MARK: - 账户管理业务操作

    /// 修改用户名
    @discardableResult
    public func updateUsername(_ newUsername: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        let trimmed = newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            operationError = "用户名不能为空"
            return false
        }
        let safeName = String(trimmed.prefix(16))
        if let current = currentUser?.username, current == safeName {
            operationError = "新用户名不能与当前用户名相同"
            return false
        }

        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            let updated = try await authService.updateUsername(newUsername: safeName)
            currentUser = updated
            isActionProcessing = false
            operationSuccess = "用户名更新成功"
            return true
        } catch {
            isActionProcessing = false
            operationError = error.localizedDescription
            return false
        }
    }

    /// 发起修改邮箱请求（发送 OTP）
    @discardableResult
    public func requestEmailChange(newEmail: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        let trimmed = newEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        let illegalChars = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        let hasIllegalChars = trimmed.rangeOfCharacter(from: illegalChars) != nil
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, !hasIllegalChars else {
            operationError = "请输入有效的电子邮箱地址"
            return false
        }
        let domainParts = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard domainParts.count >= 2, domainParts.allSatisfy({ !$0.isEmpty }) else {
            operationError = "请输入有效的电子邮箱地址"
            return false
        }
        if let current = currentUser?.email, current.lowercased() == trimmed.lowercased() {
            operationError = "新邮箱不能与当前邮箱相同"
            return false
        }
        if currentUser?.isOnlyGoogleIdentity == true {
            operationError = "Google 托管账号不支持修改邮箱"
            return false
        }

        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            try await authService.updateEmail(newEmail: trimmed)
            isActionProcessing = false
            operationSuccess = "验证码已发送至新邮箱"
            return true
        } catch {
            isActionProcessing = false
            let desc = error.localizedDescription
            if desc.lowercased().contains("rate limit") {
                operationError = "邮件发送过于频繁，请稍后再试"
            } else {
                operationError = desc
            }
            return false
        }
    }

    /// 校验修改邮箱 OTP 验证码
    @discardableResult
    public func verifyEmailChange(newEmail: String, otp: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        let trimmedOtp = otp.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedOtp.isEmpty else {
            operationError = "请输入验证码"
            return false
        }
        guard trimmedOtp.count == 8, trimmedOtp.allSatisfy(\.isNumber) else {
            operationError = "请输入 8 位验证码"
            return false
        }

        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            let updated = try await authService.verifyEmailChangeOtp(email: newEmail.trimmingCharacters(in: .whitespacesAndNewlines), token: trimmedOtp)
            currentUser = updated
            isActionProcessing = false
            operationSuccess = "邮箱修改成功"
            return true
        } catch {
            isActionProcessing = false
            operationError = friendlyErrorMessage(error)
            return false
        }
    }

    /// 请求重置密码 OTP 验证码
    @discardableResult
    public func requestPasswordResetOtp(email: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        let illegalChars = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        let hasIllegalChars = trimmed.rangeOfCharacter(from: illegalChars) != nil
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, !hasIllegalChars else {
            operationError = "请输入有效的电子邮箱地址"
            return false
        }
        let domainParts = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard domainParts.count >= 2, domainParts.allSatisfy({ !$0.isEmpty }) else {
            operationError = "请输入有效的电子邮箱地址"
            return false
        }

        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            try await authService.sendPasswordResetOtp(email: trimmed)
            isActionProcessing = false
            operationSuccess = "重置验证码已发送"
            return true
        } catch {
            isActionProcessing = false
            let desc = error.localizedDescription
            if desc.lowercased().contains("rate limit") {
                operationError = "邮件发送过于频繁，请稍后再试"
            } else {
                operationError = desc
            }
            return false
        }
    }

    /// 校验重置密码 OTP 验证码
    @discardableResult
    public func verifyPasswordResetOtp(email: String, otp: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        let trimmedOtp = otp.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedOtp.isEmpty else {
            operationError = "请输入验证码"
            return false
        }
        guard trimmedOtp.count == 8, trimmedOtp.allSatisfy(\.isNumber) else {
            operationError = "请输入 8 位验证码"
            return false
        }

        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            try await authService.verifyPasswordResetOtp(email: email.trimmingCharacters(in: .whitespacesAndNewlines), token: trimmedOtp)
            if let refreshedUser = try? await authService.currentSessionUser() {
                currentUser = refreshedUser
            }
            isActionProcessing = false
            operationSuccess = "验证成功"
            return true
        } catch {
            isActionProcessing = false
            operationError = friendlyErrorMessage(error)
            return false
        }
    }

    /// 完成密码重置并设置新密码
    @discardableResult
    public func completePasswordReset(newPassword: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        guard newPassword.count >= 8 else {
            operationError = "密码长度不能少于 8 位"
            return false
        }

        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            try await authService.completePasswordReset(newPassword: newPassword)
            isActionProcessing = false
            operationSuccess = "密码重置成功"
            return true
        } catch {
            isActionProcessing = false
            operationError = friendlyErrorMessage(error)
            return false
        }
    }

    /// 注销账户（两阶段物理级联删除）
    @discardableResult
    public func deleteAccount(credential: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        guard let user = currentUser else {
            operationError = "用户未登录"
            return false
        }

        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            try await authService.deleteAccount(credential: credential, isOnlyGoogleIdentity: user.isOnlyGoogleIdentity)
            // 物理删除成功后本地核清理
            try? await AuthLocalStorage.shared.clearSession()
            try? await LearningLocalStorage.shared.clearAllData()
            NotificationCenter.default.post(name: Notification.Name("NemoAccountSessionCleared"), object: nil)
            currentUser = nil
            currentStage = .welcome
            needsProfileSetup = false
            needsCloudRestorePrompt = false
            isActionProcessing = false
            operationSuccess = "账号已成功销毁"
            return true
        } catch {
            isActionProcessing = false
            operationError = friendlyErrorMessage(error)
            return false
        }
    }

    /// 更新用户头像（预设协议或远程 URL）
    @discardableResult
    public func updateAvatar(avatarUrl: String) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        var finalUrl = avatarUrl
        if finalUrl.hasPrefix("http://") || finalUrl.hasPrefix("https://") {
            if !finalUrl.contains("?t=") && !finalUrl.contains("&t=") {
                let separator = finalUrl.contains("?") ? "&" : "?"
                let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
                finalUrl = "\(finalUrl)\(separator)t=\(timestamp)"
            }
        }

        do {
            let updated = try await authService.updateAvatarUrl(avatarUrl: finalUrl)
            currentUser = updated
            isActionProcessing = false
            operationSuccess = "头像更新成功"
            return true
        } catch {
            isActionProcessing = false
            operationError = friendlyErrorMessage(error)
            return false
        }
    }

    /// 上传用户头像二进制数据至云端存储并同步资料
    @discardableResult
    public func uploadAvatar(imageData: Data) async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        do {
            let updated = try await authService.uploadAvatar(imageData: imageData)
            currentUser = updated
            isActionProcessing = false
            operationSuccess = "头像上传成功"
            return true
        } catch {
            isActionProcessing = false
            operationError = friendlyErrorMessage(error)
            return false
        }
    }

    private func friendlyErrorMessage(_ error: Error) -> String {
        let desc = error.localizedDescription
        let lower = desc.lowercased()
        if lower.contains("rate limit") {
            return "邮件发送过于频繁，请稍后再试"
        }
        if lower.contains("bearer token") {
            return "登录状态已过期或网络异常，请重新登录后再尝试此操作。"
        }
        return desc
    }

    /// 退出登录并执行单用户模式核清理
    @discardableResult
    public func logoutWithNuclearClear() async -> Bool {
        guard !isActionProcessing else {
            operationError = "操作正在进行中，请稍候"
            return false
        }
        isActionProcessing = true
        operationError = nil
        operationSuccess = nil

        // 1. 云端注销（若网络不可用忽略网络错误，确保本地强制核清理）
        try? await authService.logout()

        // 2. 本地持久化凭据彻底抹除
        try? await AuthLocalStorage.shared.clearSession()

        // 3. 本地单用户学习进度与卡片彻底抹除
        try? await LearningLocalStorage.shared.clearAllData()
        NotificationCenter.default.post(name: Notification.Name("NemoAccountSessionCleared"), object: nil)

        // 4. 内存认证状态彻底清空
        currentUser = nil
        currentStage = .welcome
        needsProfileSetup = false
        needsCloudRestorePrompt = false
        isSessionResolved = true
        isActionProcessing = false
        operationSuccess = "已安全退出登录"
        return true
    }
}

// MARK: - 导航守卫状态判断扩展
public extension AuthStore {
    /// 是否满足进入主界面的放行条件
    var shouldShowMainInterface: Bool {
        isSessionResolved && isLoggedIn && !isPasswordResetInProgress
    }

    /// 是否应展示登录/注册认证阻断界面
    var shouldShowAuthentication: Bool {
        isSessionResolved && (!isLoggedIn || isPasswordResetInProgress)
    }
}
