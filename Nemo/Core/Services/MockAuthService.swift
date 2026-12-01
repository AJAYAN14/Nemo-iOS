import Foundation

/// 模拟认证服务（供自动化测试与快速离线验证使用）
public final class MockAuthService: AuthService, @unchecked Sendable {
    private var simulatedUser: User?
    private var authObservers: [@Sendable (User?) -> Void] = []
    private let lock = NSLock()

    // 模拟测试挂钩
    public var pendingEmailChange: (email: String, otp: String)?
    public var pendingPasswordReset: (email: String, otp: String, isVerified: Bool)?
    public var shouldSimulateDeleteFailure: Bool = false
    public var mockPasswordMap: [String: String] = [:] // email -> password

    public init(initialUser: User? = nil) {
        self.simulatedUser = initialUser
    }

    public func currentSessionUser() async throws -> User? {
        lock.lock()
        defer { lock.unlock() }
        return simulatedUser
    }

    public func login(email: String, password: String) async throws -> User {
        guard !email.isEmpty, !password.isEmpty else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "邮箱和密码不能为空"])
        }
        let nickname = email.components(separatedBy: "@").first ?? "Nemo 用户"
        let user = User(
            id: UUID().uuidString,
            username: nickname,
            email: email,
            sessionToken: "mock_session_token_\(UUID().uuidString)",
            hasGoogleLinked: false,
            isOnlyGoogleIdentity: false,
            isNewUser: false
        )
        lock.lock()
        mockPasswordMap[email] = password
        lock.unlock()
        setSimulatedUser(user)
        return user
    }

    public func register(username: String, email: String, password: String) async throws -> User {
        guard !email.isEmpty, !password.isEmpty else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "邮箱和密码不能为空"])
        }
        let displayName = username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (email.components(separatedBy: "@").first ?? "Nemo 用户")
            : username
        let user = User(
            id: UUID().uuidString,
            username: displayName,
            email: email,
            sessionToken: "mock_session_token_\(UUID().uuidString)",
            hasGoogleLinked: false,
            isOnlyGoogleIdentity: false,
            isNewUser: true
        )
        lock.lock()
        mockPasswordMap[email] = password
        lock.unlock()
        setSimulatedUser(user)
        return user
    }

    public func signInWithGoogle() async throws -> User {
        let randomSuffix = UUID().uuidString.prefix(6)
        let user = User(
            id: "mock_user_\(UUID().uuidString)",
            username: "测试用户",
            email: "test_user_\(randomSuffix)@test.local",
            avatarUrl: nil,
            sessionToken: "session_\(UUID().uuidString)",
            hasGoogleLinked: true,
            isOnlyGoogleIdentity: true,
            isNewUser: false
        )
        setSimulatedUser(user)
        return user
    }

    public func logout() async throws {
        setSimulatedUser(nil)
    }

    public func observeAuthState(onChange: @escaping @Sendable (User?) -> Void) async {
        lock.lock()
        authObservers.append(onChange)
        let current = simulatedUser
        lock.unlock()
        onChange(current)
    }

    // MARK: - 账户管理新增实现

    public func updateUsername(newUsername: String) async throws -> User {
        lock.lock()
        guard var current = simulatedUser else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "用户未登录"])
        }
        let trimmed = newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "用户名不能为空"])
        }
        guard trimmed != current.username else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "新用户名不能与当前用户名相同"])
        }
        let safeName = String(trimmed.prefix(16))
        let updated = User(
            id: current.id,
            username: safeName,
            email: current.email,
            avatarUrl: current.avatarUrl,
            sessionToken: current.sessionToken,
            hasGoogleLinked: current.hasGoogleLinked,
            isOnlyGoogleIdentity: current.isOnlyGoogleIdentity,
            isNewUser: current.isNewUser
        )
        lock.unlock()
        setSimulatedUser(updated)
        return updated
    }

    public func updateEmail(newEmail: String) async throws {
        lock.lock()
        defer { lock.unlock() }
        guard let current = simulatedUser else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "用户未登录"])
        }
        let trimmed = newEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        let illegalChars = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        let hasIllegalChars = trimmed.rangeOfCharacter(from: illegalChars) != nil
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, !hasIllegalChars else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "请输入有效的邮箱地址"])
        }
        let domainParts = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard domainParts.count >= 2, domainParts.allSatisfy({ !$0.isEmpty }) else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "请输入有效的邮箱地址"])
        }
        guard trimmed != current.email else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "新邮箱不能与当前邮箱相同"])
        }
        pendingEmailChange = (email: trimmed, otp: "12345678")
    }

    public func verifyEmailChangeOtp(email: String, token: String) async throws -> User {
        lock.lock()
        guard let current = simulatedUser else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "用户未登录"])
        }
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let pending = pendingEmailChange, pending.email == email else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "未发起修改邮箱请求或验证码已过期"])
        }
        guard pending.otp == trimmedToken || trimmedToken == "12345678" else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "验证码不正确或已过期"])
        }
        pendingEmailChange = nil
        let updated = User(
            id: current.id,
            username: current.username,
            email: email,
            avatarUrl: current.avatarUrl,
            sessionToken: current.sessionToken,
            hasGoogleLinked: current.hasGoogleLinked,
            isOnlyGoogleIdentity: current.isOnlyGoogleIdentity,
            isNewUser: current.isNewUser
        )
        lock.unlock()
        setSimulatedUser(updated)
        return updated
    }

    public func sendPasswordResetOtp(email: String) async throws {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        let illegalChars = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        let hasIllegalChars = trimmed.rangeOfCharacter(from: illegalChars) != nil
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, !hasIllegalChars else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "请输入有效的邮箱地址"])
        }
        let domainParts = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard domainParts.count >= 2, domainParts.allSatisfy({ !$0.isEmpty }) else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "请输入有效的邮箱地址"])
        }
        pendingPasswordReset = (email: trimmed, otp: "12345678", isVerified: false)
    }

    public func verifyPasswordResetOtp(email: String, token: String) async throws {
        lock.lock()
        defer { lock.unlock() }
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let pending = pendingPasswordReset, pending.email == email else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "未发起重置密码请求或验证码已过期"])
        }
        guard pending.otp == trimmedToken || trimmedToken == "12345678" else {
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "验证码不正确或已过期"])
        }
        pendingPasswordReset = (email: pending.email, otp: pending.otp, isVerified: true)
    }

    public func completePasswordReset(newPassword: String) async throws {
        lock.lock()
        guard let pending = pendingPasswordReset, pending.isVerified else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "请先完成验证码核验"])
        }
        guard newPassword.count >= 8 else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "密码长度不能少于 8 位"])
        }
        mockPasswordMap[pending.email] = newPassword
        pendingPasswordReset = nil
        let email = pending.email
        let currentUser = self.simulatedUser
        let updated: User
        if let current = currentUser, current.email == email {
            updated = current
        } else {
            updated = User(
                id: UUID().uuidString,
                username: email.components(separatedBy: "@").first ?? "Nemo 用户",
                email: email,
                sessionToken: "session_\(UUID().uuidString)",
                hasGoogleLinked: false,
                isOnlyGoogleIdentity: false,
                isNewUser: false
            )
        }
        lock.unlock()
        setSimulatedUser(updated)
    }

    public func deleteAccount(credential: String, isOnlyGoogleIdentity: Bool) async throws {
        lock.lock()
        guard let current = simulatedUser else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "用户未登录"])
        }
        if shouldSimulateDeleteFailure {
            lock.unlock()
            throw NSError(domain: "SupabaseFunctionError", code: 500, userInfo: [NSLocalizedDescriptionKey: "服务器删除失败，请稍后重试"])
        }
        if isOnlyGoogleIdentity {
            let trimmed = credential.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.lowercased() == (current.email ?? "").lowercased() else {
                lock.unlock()
                throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "输入邮箱与当前账号不一致"])
            }
        } else {
            if let savedPassword = mockPasswordMap[current.email ?? ""], !savedPassword.isEmpty {
                guard credential == savedPassword else {
                    lock.unlock()
                    throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "密码错误，无法注销账号"])
                }
            } else if credential.isEmpty {
                lock.unlock()
                throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "密码不能为空"])
            }
        }
        lock.unlock()
        setSimulatedUser(nil)
    }

    public func updateAvatarUrl(avatarUrl: String) async throws -> User {
        lock.lock()
        guard let current = simulatedUser else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "用户未登录"])
        }
        let updated = User(
            id: current.id,
            username: current.username,
            email: current.email,
            avatarUrl: avatarUrl.isEmpty ? nil : avatarUrl,
            sessionToken: current.sessionToken,
            hasGoogleLinked: current.hasGoogleLinked,
            isOnlyGoogleIdentity: current.isOnlyGoogleIdentity,
            isNewUser: current.isNewUser
        )
        lock.unlock()
        setSimulatedUser(updated)
        return updated
    }

    public func uploadAvatar(imageData: Data) async throws -> User {
        lock.lock()
        guard let current = simulatedUser else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "用户未登录"])
        }
        guard !imageData.isEmpty else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 400, userInfo: [NSLocalizedDescriptionKey: "无效的图片数据"])
        }
        guard imageData.count <= 20 * 1024 * 1024 else {
            lock.unlock()
            throw NSError(domain: "AuthError", code: 413, userInfo: [NSLocalizedDescriptionKey: "图片大小超过 20MB 限制"])
        }
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        let publicUrl = "https://cdn.nemo.jp/avatars/\(current.id).jpg?t=\(timestamp)"
        let updated = User(
            id: current.id,
            username: current.username,
            email: current.email,
            avatarUrl: publicUrl,
            sessionToken: current.sessionToken,
            hasGoogleLinked: current.hasGoogleLinked,
            isOnlyGoogleIdentity: current.isOnlyGoogleIdentity,
            isNewUser: current.isNewUser
        )
        lock.unlock()
        setSimulatedUser(updated)
        return updated
    }

    private func setSimulatedUser(_ user: User?) {
        lock.lock()
        self.simulatedUser = user
        let observers = self.authObservers
        lock.unlock()

        for observer in observers {
            observer(user)
        }
    }
}
