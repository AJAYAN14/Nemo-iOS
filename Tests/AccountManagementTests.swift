import Foundation

/// 账户管理与安全设置全量自动化测试套件
public struct AccountManagementTests {
    public static func registerAll() {
        // MARK: - ACCT-001: 修改用户名
        TestRegistry.shared.register(TestCase(
            id: "ACCT-001",
            name: "修改用户名校验、边界截断与更新",
            tier: "Tier1",
            action: {
                let initialUser = User(
                    id: "test_user_001",
                    username: "旧用户名",
                    email: "test@nemo.jp",
                    sessionToken: "token_123",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: initialUser)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                // 1. 空白或全空格校验
                let emptyResult = await authStore.updateUsername("   ")
                expectFalse(emptyResult, "空白用户名应被拦截拒绝")
                let emptyErr = await MainActor.run { authStore.operationError }
                expectEqual(emptyErr, "用户名不能为空", "应提示用户名不能为空")

                // 2. 同名修改校验
                let sameResult = await authStore.updateUsername("旧用户名")
                expectFalse(sameResult, "同名修改应被拦截拒绝")
                let sameErr = await MainActor.run { authStore.operationError }
                expectEqual(sameErr, "新用户名不能与当前用户名相同", "应提示新用户名不能与当前用户名相同")

                // 3. 超长字符自动截断至 16 位
                let longName = "超过十六个字符的长名字名字名字名字"
                let longResult = await authStore.updateUsername(longName)
                expectTrue(longResult, "超长用户名截断后应修改成功")
                let currentName = await MainActor.run { authStore.currentUser?.username }
                expectEqual(currentName, String(longName.prefix(16)), "用户名应精确截断至 16 字符")

                // 4. 正常修改测试
                let validResult = await authStore.updateUsername("新昵称太郎")
                expectTrue(validResult, "正常昵称应更新成功")
                let updatedName = await MainActor.run { authStore.currentUser?.username }
                expectEqual(updatedName, "新昵称太郎", "当前用户名应更新为新昵称太郎")
            }
        ))

        // MARK: - ACCT-002: 修改邮箱
        TestRegistry.shared.register(TestCase(
            id: "ACCT-002",
            name: "修改邮箱两阶段 OTP 流转与 Google 账号隔离",
            tier: "Tier1",
            action: {
                // 1. 纯 Google 账号条件隔离拦截
                let googleUser = User(
                    id: "google_user_001",
                    username: "Google用户",
                    email: "google@nemo.jp",
                    sessionToken: "token_google",
                    hasGoogleLinked: true,
                    isOnlyGoogleIdentity: true
                )
                let googleService = MockAuthService(initialUser: googleUser)
                let googleStore = await MainActor.run { AuthStore(authService: googleService) }
                await googleStore.resolveSession()

                let googleChangeResult = await googleStore.requestEmailChange(newEmail: "new@nemo.jp")
                expectFalse(googleChangeResult, "纯 Google 账号不可修改邮箱")
                let googleErr = await MainActor.run { googleStore.operationError }
                expectEqual(googleErr, "Google 托管账号不支持修改邮箱", "应提示 Google 账号不支持修改邮箱")

                // 2. 普通账号修改邮箱
                let normalUser = User(
                    id: "normal_user_001",
                    username: "普通用户",
                    email: "old@nemo.jp",
                    sessionToken: "token_normal",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let normalService = MockAuthService(initialUser: normalUser)
                let normalStore = await MainActor.run { AuthStore(authService: normalService) }
                await normalStore.resolveSession()

                // 无效邮箱拦截
                let invalidResult = await normalStore.requestEmailChange(newEmail: "invalid_email_format")
                expectFalse(invalidResult, "非邮箱格式应被拦截")

                // 同邮箱拦截
                let sameEmailResult = await normalStore.requestEmailChange(newEmail: "old@nemo.jp")
                expectFalse(sameEmailResult, "与当前邮箱一致应被拦截")

                // Stage 0: 成功发码
                let sendSuccess = await normalStore.requestEmailChange(newEmail: "new_address@nemo.jp")
                expectTrue(sendSuccess, "有效新邮箱应成功触发发送验证码")

                // Stage 1: 错误 OTP 校验拦截
                let wrongOtpResult = await normalStore.verifyEmailChange(newEmail: "new_address@nemo.jp", otp: "00000000")
                expectFalse(wrongOtpResult, "错误验证码必须被拦截")

                // Stage 1: 正确 OTP 校验通过并更新邮箱
                let rightOtpResult = await normalStore.verifyEmailChange(newEmail: "new_address@nemo.jp", otp: "12345678")
                expectTrue(rightOtpResult, "正确验证码应校验通过")
                let newEmail = await MainActor.run { normalStore.currentUser?.email }
                expectEqual(newEmail, "new_address@nemo.jp", "用户邮箱应已成功更新为新邮箱")
            }
        ))

        // MARK: - ACCT-003: 重置密码
        TestRegistry.shared.register(TestCase(
            id: "ACCT-003",
            name: "重置密码三阶段业务流转",
            tier: "Tier1",
            action: {
                let user = User(
                    id: "pwd_user_001",
                    username: "密码测试",
                    email: "reset@nemo.jp",
                    sessionToken: "token_pwd",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: user)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                // Stage 0: 发送重置验证码
                let sendResult = await authStore.requestPasswordResetOtp(email: "reset@nemo.jp")
                expectTrue(sendResult, "应成功发送重置密码验证码")

                // Stage 1: 少于 8 位验证码必须被严格拦截
                let shortOtp = await authStore.verifyPasswordResetOtp(email: "reset@nemo.jp", otp: "123456")
                expectFalse(shortOtp, "少于 8 位验证码应被拦截")
                let shortOtpErr = await MainActor.run { authStore.operationError }
                expectEqual(shortOtpErr, "请输入 8 位验证码", "应提示请输入 8 位验证码")

                // Stage 1: 校验验证码（错误验证码被拦截）
                let wrongOtp = await authStore.verifyPasswordResetOtp(email: "reset@nemo.jp", otp: "99999999")
                expectFalse(wrongOtp, "错误重置验证码应被拦截")

                // 正确验证码通过
                let validOtp = await authStore.verifyPasswordResetOtp(email: "reset@nemo.jp", otp: "12345678")
                expectTrue(validOtp, "正确验证码应核验通过")

                // Stage 2: 密码少于 8 位被拦截
                let shortPwd = await authStore.completePasswordReset(newPassword: "short")
                expectFalse(shortPwd, "密码少于 8 位应被拦截")

                // 正常重置新密码
                let successPwd = await authStore.completePasswordReset(newPassword: "NewSecretPassword2026")
                expectTrue(successPwd, "新密码重置应成功保存")
            }
        ))

        // MARK: - ACCT-004: 注销账户
        TestRegistry.shared.register(TestCase(
            id: "ACCT-004",
            name: "注销账号身份凭据核验、云函数容灾与物理删除",
            tier: "Tier1",
            action: {
                // 1. Google 身份凭证核验（邮箱不匹配阻断）
                let googleUser = User(
                    id: "del_google_user",
                    username: "Google销号",
                    email: "destroy@google.com",
                    sessionToken: "token_destroy",
                    hasGoogleLinked: true,
                    isOnlyGoogleIdentity: true
                )
                let googleService = MockAuthService(initialUser: googleUser)
                let googleStore = await MainActor.run { AuthStore(authService: googleService) }
                await googleStore.resolveSession()

                let wrongEmailResult = await googleStore.deleteAccount(credential: "wrong@google.com")
                expectFalse(wrongEmailResult, "Google 账号注销时邮箱不匹配必须被拦截")

                // 2. 服务端失败容灾阻断（云函数抛错时绝不执行本地清理）
                googleService.shouldSimulateDeleteFailure = true
                let failServerResult = await googleStore.deleteAccount(credential: "destroy@google.com")
                expectFalse(failServerResult, "服务端失败时应注销失败")
                let stillLoggedIn = await MainActor.run { googleStore.isLoggedIn }
                expectTrue(stillLoggedIn, "服务端注销失败时必须保留当前用户，禁止擅自执行本地清理")

                // 3. 服务端成功后彻底销毁
                googleService.shouldSimulateDeleteFailure = false
                let successDelete = await googleStore.deleteAccount(credential: "destroy@google.com")
                expectTrue(successDelete, "凭证完全匹配且服务正常时应成功注销")
                let isLoggedOut = await MainActor.run { googleStore.isLoggedIn }
                expectFalse(isLoggedOut, "注销成功后用户应处于未登录状态")
            }
        ))

        // MARK: - ACCT-005: 退出登录单用户核清理
        TestRegistry.shared.register(TestCase(
            id: "ACCT-005",
            name: "退出登录单用户核清理隔离",
            tier: "Tier1",
            action: {
                let user = User(
                    id: "nuclear_user",
                    username: "核清理测试",
                    email: "nuclear@nemo.jp",
                    sessionToken: "token_nuclear",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: user)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                let isInitiallyLoggedIn = await MainActor.run { authStore.isLoggedIn }
                expectTrue(isInitiallyLoggedIn, "初始应为已登录状态")

                // 执行核清理登出
                let logoutSuccess = await authStore.logoutWithNuclearClear()
                expectTrue(logoutSuccess, "核清理登出应成功")

                let isAfterLoggedIn = await MainActor.run { authStore.isLoggedIn }
                expectFalse(isAfterLoggedIn, "核清理后登录状态应为 false")

                let currentStage = await MainActor.run { authStore.currentStage }
                expectEqual(currentStage, AuthStage.welcome, "核清理后应恢复至 welcome 欢迎状态")

                let sessionAfter = await AuthLocalStorage.shared.loadSession()
                expectNil(sessionAfter, "本地持久化会话凭证应已被彻底抹除")
            }
        ))

        // MARK: - ACCT-006: 头像更换与预设协议
        TestRegistry.shared.register(TestCase(
            id: "ACCT-006",
            name: "头像预设协议与远程 URL 更新",
            tier: "Tier1",
            action: {
                let user = User(
                    id: "avatar_user",
                    username: "头像测试",
                    email: "avatar@nemo.jp",
                    avatarUrl: nil,
                    sessionToken: "token_avatar",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: user)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                // 1. 设置标准预设渐变头像 preset:sunset
                let presetSuccess = await authStore.updateAvatar(avatarUrl: "preset:sunset")
                expectTrue(presetSuccess, "标准预设头像 preset:sunset 应更新成功")
                let avatarUrl1 = await MainActor.run { authStore.currentUser?.avatarUrl }
                expectEqual(avatarUrl1, "preset:sunset", "用户头像应为 preset:sunset")

                // 2. 上传二进制头像数据至存储桶
                let sampleJpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
                let uploadSuccess = await authStore.uploadAvatar(imageData: sampleJpeg)
                expectTrue(uploadSuccess, "二进制头像上传应成功")
                let uploadedAvatarUrl = await MainActor.run { authStore.currentUser?.avatarUrl }
                expectTrue(uploadedAvatarUrl?.contains("/avatars/") == true, "上传后的头像应为存储桶 URL")
                expectTrue(uploadedAvatarUrl?.contains("?t=") == true, "上传后的头像 URL 必须附加防缓存参数 ?t=")

                // 3. 清除头像（恢复默认）
                let clearSuccess = await authStore.updateAvatar(avatarUrl: "")
                expectTrue(clearSuccess, "头像清除应成功")
                let avatarUrl2 = await MainActor.run { authStore.currentUser?.avatarUrl }
                expectNil(avatarUrl2, "用户头像应恢复为 nil")

                // 4. 网络头像自动附加防缓存时间戳
                let networkUrl = "https://cdn.nemo.jp/avatars/user_1.png"
                let networkSuccess = await authStore.updateAvatar(avatarUrl: networkUrl)
                expectTrue(networkSuccess, "网络头像更新应成功")
                let avatarUrl3 = await MainActor.run { authStore.currentUser?.avatarUrl }
                expectNotNil(avatarUrl3, "用户头像不应为空")
                expectTrue(avatarUrl3?.contains("?t=") == true, "网络头像 URL 必须附加防缓存参数 ?t=")
            }
        ))

        // MARK: - ACCT-007: 状态机防越权与未发码拦截
        TestRegistry.shared.register(TestCase(
            id: "ACCT-007",
            name: "未发码直接调用 OTP 校验被严格拒绝",
            tier: "Tier1",
            action: {
                let user = User(
                    id: "exploit_target",
                    username: "测试靶机",
                    email: "victim@nemo.jp",
                    sessionToken: "token_target",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: user)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                // 1. 未调用 requestEmailChange，直接尝试 verifyEmailChange
                let emailExploit = await authStore.verifyEmailChange(newEmail: "attacker@evil.com", otp: "12345678")
                expectFalse(emailExploit, "未发码直接校验邮箱修改 OTP 必须被拒绝")
                let emailErr = await MainActor.run { authStore.operationError }
                expectEqual(emailErr, "未发起修改邮箱请求或验证码已过期", "应给出未发起修改邮箱请求的明确提示")
                let currentEmail = await MainActor.run { authStore.currentUser?.email }
                expectEqual(currentEmail, "victim@nemo.jp", "用户邮箱绝不能被篡改")

                // 2. 未调用 requestPasswordResetOtp，直接尝试 verifyPasswordResetOtp
                let pwdExploit = await authStore.verifyPasswordResetOtp(email: "victim@nemo.jp", otp: "12345678")
                expectFalse(pwdExploit, "未发码直接校验重置密码 OTP 必须被拒绝")
                let pwdErr = await MainActor.run { authStore.operationError }
                expectEqual(pwdErr, "未发起重置密码请求或验证码已过期", "应给出未发起重置密码请求的明确提示")

                // 3. 畸形邮箱格式拦截校验
                let malformed1 = await authStore.requestEmailChange(newEmail: "@")
                expectFalse(malformed1, "单个@邮箱必须被拦截")
                let malformed2 = await authStore.requestEmailChange(newEmail: "user@")
                expectFalse(malformed2, "缺少域名的邮箱必须被拦截")
                let malformed3 = await authStore.requestEmailChange(newEmail: "@domain.com")
                expectFalse(malformed3, "缺少前缀的邮箱必须被拦截")
                let malformed4 = await authStore.requestEmailChange(newEmail: "user@domain")
                expectFalse(malformed4, "缺少顶级域点的邮箱必须被拦截")
            }
        ))

        // MARK: - ACCT-008: 状态中枢并发重入防御守卫
        TestRegistry.shared.register(TestCase(
            id: "ACCT-008",
            name: "isActionProcessing 期间重复调用被防御性拦截",
            tier: "Tier1",
            action: {
                let user = User(
                    id: "reentry_user",
                    username: "并发测试",
                    email: "reentry@nemo.jp",
                    sessionToken: "token_reentry",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: user)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                // 手动激活并发正在处理中状态
                await MainActor.run {
                    authStore.isActionProcessing = true
                }

                // 验证所有业务操作均被防御性拦截
                let usernameBlocked = await authStore.updateUsername("新名字")
                expectFalse(usernameBlocked, "正在处理中应拦截 updateUsername")
                let usernameErr = await MainActor.run { authStore.operationError }
                expectEqual(usernameErr, "操作正在进行中，请稍候", "应提示操作正在进行中")

                let emailBlocked = await authStore.requestEmailChange(newEmail: "new@nemo.jp")
                expectFalse(emailBlocked, "正在处理中应拦截 requestEmailChange")

                let verifyEmailBlocked = await authStore.verifyEmailChange(newEmail: "new@nemo.jp", otp: "12345678")
                expectFalse(verifyEmailBlocked, "正在处理中应拦截 verifyEmailChange")

                let resetOtpBlocked = await authStore.requestPasswordResetOtp(email: "reentry@nemo.jp")
                expectFalse(resetOtpBlocked, "正在处理中应拦截 requestPasswordResetOtp")

                let verifyResetBlocked = await authStore.verifyPasswordResetOtp(email: "reentry@nemo.jp", otp: "12345678")
                expectFalse(verifyResetBlocked, "正在处理中应拦截 verifyPasswordResetOtp")

                let completeResetBlocked = await authStore.completePasswordReset(newPassword: "NewSecretPassword123")
                expectFalse(completeResetBlocked, "正在处理中应拦截 completePasswordReset")

                let deleteBlocked = await authStore.deleteAccount(credential: "12345678")
                expectFalse(deleteBlocked, "正在处理中应拦截 deleteAccount")

                let avatarBlocked = await authStore.updateAvatar(avatarUrl: "preset:1")
                expectFalse(avatarBlocked, "正在处理中应拦截 updateAvatar")

                let logoutBlocked = await authStore.logoutWithNuclearClear()
                expectFalse(logoutBlocked, "正在处理中应拦截 logoutWithNuclearClear")

                // 恢复状态后可正常执行
                await MainActor.run {
                    authStore.isActionProcessing = false
                }
                let recoverResult = await authStore.updateUsername("恢复昵称")
                expectTrue(recoverResult, "重置状态后应可正常恢复执行")
            }
        ))

        // MARK: - ACCT-009: 核清理登出时清空 LearningLocalStorage
        TestRegistry.shared.register(TestCase(
            id: "ACCT-009",
            name: "核清理登出时 LearningLocalStorage 被彻底清空",
            tier: "Tier1",
            action: {
                let user = User(
                    id: "nuclear_learning_user",
                    username: "学习清理测试",
                    email: "learn_clear@nemo.jp",
                    sessionToken: "token_learn_clear",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: user)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                // 设置 LearningLocalStorage 的状态标记
                await LearningLocalStorage.shared.prepareTestData()
                let hasDataBefore = await LearningLocalStorage.shared.hasActiveData
                expectTrue(hasDataBefore, "准备阶段 LearningLocalStorage 应有活跃数据")

                // 执行核清理登出
                let logoutSuccess = await authStore.logoutWithNuclearClear()
                expectTrue(logoutSuccess, "核清理登出应成功")

                // 断言 LearningLocalStorage 数据已被彻底清空
                let hasDataAfter = await LearningLocalStorage.shared.hasActiveData
                expectFalse(hasDataAfter, "核清理后 LearningLocalStorage 本地学习进度必须被彻底清空")

                // 同时断言 AuthLocalStorage 也被清空
                let sessionAfter = await AuthLocalStorage.shared.loadSession()
                expectNil(sessionAfter, "AuthLocalStorage 会话凭证应已被清空")
            }
        ))

        // MARK: - ACCT-010: 严格邮箱格式校验与边界逃逸防御
        TestRegistry.shared.register(TestCase(
            id: "ACCT-010",
            name: "严格邮箱格式拆分校验与逃逸拦截",
            tier: "Tier1",
            action: {
                let user = User(
                    id: "email_validation_user",
                    username: "邮箱校验用户",
                    email: "current_user@nemo.jp",
                    sessionToken: "token_email_val",
                    hasGoogleLinked: false,
                    isOnlyGoogleIdentity: false
                )
                let mockService = MockAuthService(initialUser: user)
                let authStore = await MainActor.run { AuthStore(authService: mockService) }
                await authStore.resolveSession()

                let invalidEmails = [
                    "@",
                    "user@",
                    "@domain.com",
                    "user@@domain.com",
                    "user@.com",
                    "user@domain.",
                    "user with space@domain.com",
                    "user\t@domain.com",
                    "user\n@domain.com",
                    "user\r@domain.com",
                    "user\0@domain.com"
                ]

                for badEmail in invalidEmails {
                    let result = await authStore.requestEmailChange(newEmail: badEmail)
                    expectFalse(result, "非法邮箱 [\(badEmail)] 在 requestEmailChange 中应被拦截拒绝")
                    let errMsg = await MainActor.run { authStore.operationError }
                    expectEqual(errMsg, "请输入有效的电子邮箱地址", "非法邮箱 [\(badEmail)] 应提示请输入有效的电子邮箱地址")
                }

                for badEmail in invalidEmails {
                    let result = await authStore.requestPasswordResetOtp(email: badEmail)
                    expectFalse(result, "非法邮箱 [\(badEmail)] 在 requestPasswordResetOtp 中应被拦截拒绝")
                    let errMsg = await MainActor.run { authStore.operationError }
                    expectEqual(errMsg, "请输入有效的电子邮箱地址", "非法邮箱 [\(badEmail)] 应提示请输入有效的电子邮箱地址")
                }

                for badEmail in invalidEmails {
                    var threwInUpdateEmail = false
                    do {
                        try await mockService.updateEmail(newEmail: badEmail)
                    } catch {
                        threwInUpdateEmail = true
                    }
                    expectTrue(threwInUpdateEmail, "MockAuthService.updateEmail 必须拦截非法邮箱 [\(badEmail)]")

                    var threwInReset = false
                    do {
                        try await mockService.sendPasswordResetOtp(email: badEmail)
                    } catch {
                        threwInReset = true
                    }
                    expectTrue(threwInReset, "MockAuthService.sendPasswordResetOtp 必须拦截非法邮箱 [\(badEmail)]")
                }

                let validNewEmail = "valid_user_2026@domain.com"
                let validChangeResult = await authStore.requestEmailChange(newEmail: validNewEmail)
                expectTrue(validChangeResult, "合规新邮箱应成功发起修改")
                let validResetResult = await authStore.requestPasswordResetOtp(email: validNewEmail)
                expectTrue(validResetResult, "合规邮箱应成功发送重置密码验证码")
            }
        ))
    }
}

// MARK: - 测试专用的 LearningLocalStorage 实现 (保证单体编译通过与核清理断言)
public actor LearningLocalStorage {
    public static let shared = LearningLocalStorage()

    private var activeDataCount: Int = 0

    public init() {}

    public func prepareTestData() {
        activeDataCount = 5
    }

    public var hasActiveData: Bool {
        activeDataCount > 0
    }

    public func clearAllData() async throws {
        activeDataCount = 0
    }
}
