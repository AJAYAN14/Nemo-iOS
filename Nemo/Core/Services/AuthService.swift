import Foundation

/// 认证服务通用抽象协议
public protocol AuthService: Sendable {
    /// 获取当前有效会话对应的用户，若未登录或已失效则返回 nil
    func currentSessionUser() async throws -> User?

    /// 邮箱密码登录
    func login(email: String, password: String) async throws -> User

    /// 邮箱注册新账号
    func register(username: String, email: String, password: String) async throws -> User

    /// Google 账号快捷登录
    func signInWithGoogle() async throws -> User

    /// 退出登录并清除会话
    func logout() async throws

    /// 监听认证状态变更
    func observeAuthState(onChange: @escaping @Sendable (User?) -> Void) async

    // MARK: - 账户管理新增接口

    /// 更新用户名/昵称
    func updateUsername(newUsername: String) async throws -> User

    /// 发起修改邮箱请求（向新邮箱发送验证 OTP）
    func updateEmail(newEmail: String) async throws

    /// 校验邮箱变更 OTP 验证码
    func verifyEmailChangeOtp(email: String, token: String) async throws -> User

    /// 发送重置密码 OTP 验证码
    func sendPasswordResetOtp(email: String) async throws

    /// 校验重置密码 OTP 验证码
    func verifyPasswordResetOtp(email: String, token: String) async throws

    /// 完成密码重置并更新密码
    func completePasswordReset(newPassword: String) async throws

    /// 注销账户（物理级联删除）
    func deleteAccount(credential: String, isOnlyGoogleIdentity: Bool) async throws

    /// 更新头像 URL 或预设头像协议路径
    func updateAvatarUrl(avatarUrl: String) async throws -> User

    /// 上传头像图片二进制数据至云端存储并更新用户资料
    func uploadAvatar(imageData: Data) async throws -> User
}
