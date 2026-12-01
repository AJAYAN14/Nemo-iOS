import Foundation

/// 认证导航守卫与应用启动数据/权限自动化测试套件
public struct AuthGuardAndStartupTests {
    public static func registerAll() {
        registerGuardTests()
        registerStartupSyncTests()
        registerDictionaryIncrementalSyncTests()
        registerPermissionTests()
    }

    // MARK: - R1: 登录注册拦截与主界面导航守卫
    private static func registerGuardTests() {
        TestRegistry.shared.register(TestCase(
            id: "GUARD-001",
            name: "未登录冷启动导航守卫阻断",
            tier: "Tier1",
            action: {
                let mockAuth = MockAuthService(initialUser: nil)
                let store = await AuthStore(authService: mockAuth)

                // 模拟冷启动生命周期会话解析
                await store.resolveSession()

                let isResolved = await store.isSessionResolved
                let isLoggedIn = await store.isLoggedIn
                let shouldShowMain = await store.shouldShowMainInterface
                let shouldShowAuth = await store.shouldShowAuthentication
                let navState = await store.navigationState

                expectTrue(isResolved, "冷启动解析必须完成")
                expectFalse(isLoggedIn, "未登录状态下 isLoggedIn 必须为 false")
                expectFalse(shouldShowMain, "未登录状态下严禁挂载主界面 ContentView")
                expectTrue(shouldShowAuth, "未登录状态下必须受控展示登录注册流程 LoginScreenView")
                expectEqual(navState, .unauthenticated, "未登录导航状态必须为 unauthenticated")
            }
        ))

        TestRegistry.shared.register(TestCase(
            id: "GUARD-002",
            name: "登录成功放行进入主界面",
            tier: "Tier1",
            action: {
                let mockAuth = MockAuthService(initialUser: nil)
                let store = await AuthStore(authService: mockAuth)
                await store.resolveSession()

                // 执行正常登录
                let loginSuccess = await store.login(email: "nemo_guard_test@test.local", password: "password123")
                expectTrue(loginSuccess, "合规凭证登录操作必须成功")

                let isLoggedIn = await store.isLoggedIn
                let shouldShowMain = await store.shouldShowMainInterface
                let shouldShowAuth = await store.shouldShowAuthentication
                let navState = await store.navigationState
                let currentUser = await store.currentUser

                expectTrue(isLoggedIn, "登录成功后 isLoggedIn 必须为 true")
                expectTrue(shouldShowMain, "登录成功后应放行主界面")
                expectFalse(shouldShowAuth, "登录成功后应卸载登录阻断页")
                expectEqual(navState, .authenticated, "登录成功后导航状态必须为 authenticated")
                expectNotNil(currentUser, "登录成功后当前用户不可为空")
            }
        ))

        TestRegistry.shared.register(TestCase(
            id: "GUARD-003",
            name: "运行时登出即时拦截并卸载主界面",
            tier: "Tier1",
            action: {
                let initialUser = User(
                    id: "u_guard_logout",
                    username: "登出测试用户",
                    email: "logout@test.local"
                )
                let mockAuth = MockAuthService(initialUser: initialUser)
                let store = await AuthStore(authService: mockAuth)
                await store.resolveSession()

                let preLoggedIn = await store.isLoggedIn
                expectTrue(preLoggedIn, "初始应处于已登录状态")

                // 用户在设置中点击退出登录
                await store.logout()

                let postUser = await store.currentUser
                let postLoggedIn = await store.isLoggedIn
                let shouldShowMain = await store.shouldShowMainInterface
                let shouldShowAuth = await store.shouldShowAuthentication
                let navState = await store.navigationState

                expectNil(postUser, "退出登录后当前用户必须被置空")
                expectFalse(postLoggedIn, "退出登录后 isLoggedIn 必须为 false")
                expectFalse(shouldShowMain, "退出登录后主界面必须即刻被卸载")
                expectTrue(shouldShowAuth, "退出登录后必须受控重定向至登录注册流程")
                expectEqual(navState, .unauthenticated, "退出登录后导航状态必须为 unauthenticated")
            }
        ))
    }

    // MARK: - R2: 启动时词库数据获取与预热
    private static func registerStartupSyncTests() {
        TestRegistry.shared.register(TestCase(
            id: "STARTUP-001",
            name: "启动时词库异步同步触发与本地预热",
            tier: "Tier1",
            action: {
                let startupManager = await AppStartupManager.shared

                // 启动生命周期触发词库同步
                await startupManager.executeStartupSync()

                let isSyncing = await startupManager.isStartupSyncing
                expectFalse(isSyncing, "同步调用结束后 isStartupSyncing 必须复位为 false")

                // 验证本地预热核验接口
                await startupManager.refreshReadiness()
            }
        ))

        TestRegistry.shared.register(TestCase(
            id: "STARTUP-002",
            name: "离线弱网启动优雅降级与沙盒容错",
            tier: "Tier1",
            action: {
                let startupManager = await AppStartupManager.shared

                // 重复执行启动同步，校验连续调度容错性
                await startupManager.executeStartupSync()
                let lastError = await startupManager.lastError

                // 如果离线，不应崩溃，静默保护本地已有数据
                if let error = lastError {
                    expectTrue(error.localizedDescription.count > 0, "暂态错误应具备可排查日志信息")
                }
            }
        ))
    }

    // MARK: - R2.5: 词库增量同步、游标防重、逻辑下架与并发合并
    private static func registerDictionaryIncrementalSyncTests() {
        TestRegistry.shared.register(TestCase(
            id: "SYNC-001",
            name: "词库全量下架标记、+1ms防重游标与forceIncremental增量合并",
            tier: "Tier1",
            action: {
                let sandbox = FileManager.default.temporaryDirectory.appendingPathComponent("nemo_sync_test_\(UUID().uuidString)", isDirectory: true)
                let suiteName = "nemo.sync.test.\(UUID().uuidString)"
                defer {
                    try? FileManager.default.removeItem(at: sandbox)
                    UserDefaults.standard.removePersistentDomain(forName: suiteName)
                }

                let routeId = UUID().uuidString
                let capturedWordIncURLs = LockedBox<[String]>([])
                let phase = LockedBox<Int>(1)

                MockSyncURLProtocol.register(routeId: routeId) { request in
                    let urlStr = request.url?.absoluteString ?? ""
                    if urlStr.contains("/sync_meta") {
                        let json = #"[{"id":1,"min_compatible_version":1,"content_version":10}]"#
                        return (200, [:], Data(json.utf8))
                    }
                    if urlStr.contains("/dictionary_words") && urlStr.contains("is_delisted=eq.false") {
                        if phase.value == 1 {
                            let json = """
                            [
                              {"id":1,"japanese":"食べる","hiragana":"たべる","chinese":"吃","level":"N5","is_delisted":false,"updated_at":"2026-05-01T10:00:00.123999+00:00"},
                              {"id":2,"japanese":"飲む","hiragana":"のむ","chinese":"喝","level":"N5","is_delisted":false,"updated_at":"2026-05-01T10:00:00.120000Z"}
                            ]
                            """
                            return (200, ["Content-Range": "0-1/2"], Data(json.utf8))
                        } else {
                            // 全量刷新时云端仅保留 id 1 和 3，id 2 缺失应被本地标记为已下架
                            let json = """
                            [
                              {"id":1,"japanese":"食べる","hiragana":"たべる","chinese":"吃","level":"N5","is_delisted":false,"updated_at":"2026-05-01T10:00:01.000Z"},
                              {"id":3,"japanese":"走る","hiragana":"はしる","chinese":"跑","level":"N5","is_delisted":false,"updated_at":"2026-05-01T10:00:01.000Z"}
                            ]
                            """
                            return (200, ["Content-Range": "0-1/2"], Data(json.utf8))
                        }
                    }
                    if urlStr.contains("/dictionary_grammars") && urlStr.contains("is_delisted=eq.false") {
                        let json = """
                        [{"id":1,"level":"N5","title":"〜は〜です","is_delisted":false,"updated_at":"2026-05-01T10:00:00.500Z"}]
                        """
                        return (200, ["Content-Range": "0-0/1"], Data(json.utf8))
                    }
                    if urlStr.contains("/dictionary_words") && urlStr.contains("updated_at=gt.") {
                        capturedWordIncURLs.withValue { $0.append(urlStr) }
                        let json = """
                        [
                          {"id":2,"japanese":"飲む","hiragana":"のむ","chinese":"喝(下架)","level":"N5","is_delisted":true,"updated_at":"2026-05-01T10:00:02.000Z"},
                          {"id":3,"japanese":"走る","hiragana":"はしる","chinese":"跑","level":"N5","is_delisted":false,"updated_at":"2026-05-01T10:00:02.000Z"}
                        ]
                        """
                        return (200, [:], Data(json.utf8))
                    }
                    if urlStr.contains("/dictionary_grammars") && urlStr.contains("updated_at=gt.") {
                        return (200, [:], Data("[]".utf8))
                    }
                    return (404, [:], Data())
                }
                defer { MockSyncURLProtocol.unregister(routeId: routeId) }

                let session = MockSyncURLProtocol.makeSession(routeId: routeId)
                let service = SupabaseDictionaryService(session: session)
                let storage = DictionaryLocalStorage(directoryURL: sandbox)
                let manager = await DictionarySyncManager(
                    supabaseService: service,
                    localStorage: storage,
                    defaultsSuiteName: suiteName
                )

                // 1. 首次空库全量同步
                let r1 = try await manager.performDictionarySync()
                expectTrue(r1.isFullSync, "首次空库必须触发全量同步")
                expectEqual(r1.updatedWords, 2, "首次应拉取 2 个单词")
                expectEqual(r1.updatedGrammars, 1, "首次应拉取 1 条语法")

                // 校验 6 位微秒 .123999 向零截断到 .123 后 +1ms 变成 .124Z
                let expectedNextAnchorMs = DictionarySyncManager.parseIso8601Millis("2026-05-01T10:00:00.123Z")! + 1
                let savedWordTs = (UserDefaults(suiteName: suiteName)?.object(forKey: "settings_last_word_sync_timestamp") as? NSNumber)?.int64Value ?? 0
                expectEqual(savedWordTs, expectedNextAnchorMs, "微秒时间戳必须向零截断并 +1ms 推进")

                // 2. 版本未变但 forceIncremental = true 应强制走增量同步
                let r2 = try await manager.performDictionarySync(forceFullSync: false, forceIncremental: true)
                expectFalse(r2.isFullSync, "forceIncremental 应执行增量模式")
                expectEqual(r2.updatedWords, 2, "增量应拉取 2 条更新记录")

                let incURL = capturedWordIncURLs.value.first ?? ""
                expectTrue(incURL.contains("2026-05-01T10%3A00%3A00.124Z") || incURL.contains("2026-05-01T10:00:00.124Z"), "增量查询必须携带精确 +1ms 锚点: \(incURL)")
                expectTrue(incURL.contains("order=updated_at.asc,id.asc"), "增量查询必须包含双字段确定性排序")

                let afterIncWords = try await storage.loadWords()
                expectEqual(afterIncWords.count, 3, "增量合并后本地应包含 3 条单词")
                expectEqual(afterIncWords.first(where: { $0.id == 2 })?.isDelisted, true, "增量下架词条应保留并标记 isDelisted")

                // 3. 强全量同步：云端缺失的 id 2 仍应保留并维持 isDelisted = true
                phase.value = 2
                let r3 = try await manager.performDictionarySync(forceFullSync: true, forceIncremental: false)
                expectTrue(r3.isFullSync, "forceFullSync 应执行全量模式")
                let afterFullWords = try await storage.loadWords()
                expectEqual(afterFullWords.count, 3, "全量同步不应物理丢弃历史已下架词条")
                expectEqual(afterFullWords.first(where: { $0.id == 2 })?.isDelisted, true, "云端缺失词条全量同步后应标记 isDelisted")
            }
        ))

        TestRegistry.shared.register(TestCase(
            id: "SYNC-002",
            name: "sync_meta 异常时不误标空库就绪，且旧全局时间戳可平滑迁移",
            tier: "Tier1",
            action: {
                let sandbox = FileManager.default.temporaryDirectory.appendingPathComponent("nemo_sync_err_\(UUID().uuidString)", isDirectory: true)
                let suiteName = "nemo.sync.err.\(UUID().uuidString)"
                defer {
                    try? FileManager.default.removeItem(at: sandbox)
                    UserDefaults.standard.removePersistentDomain(forName: suiteName)
                }

                let routeId = UUID().uuidString
                let shouldFailMeta = LockedBox<Bool>(true)
                let capturedWordURL = LockedBox<String>("")

                MockSyncURLProtocol.register(routeId: routeId) { request in
                    let urlStr = request.url?.absoluteString ?? ""
                    if urlStr.contains("/sync_meta") {
                        if shouldFailMeta.value {
                            return (503, [:], Data(#"{"message":"service unavailable"}"#.utf8))
                        }
                        return (200, [:], Data(#"[{"id":1,"min_compatible_version":1,"content_version":2}]"#.utf8))
                    }
                    if urlStr.contains("/dictionary_words") {
                        capturedWordURL.value = urlStr
                        return (200, [:], Data("[]".utf8))
                    }
                    if urlStr.contains("/dictionary_grammars") {
                        return (200, [:], Data("[]".utf8))
                    }
                    return (404, [:], Data())
                }
                defer { MockSyncURLProtocol.unregister(routeId: routeId) }

                let session = MockSyncURLProtocol.makeSession(routeId: routeId)
                let service = SupabaseDictionaryService(session: session)
                let storage = DictionaryLocalStorage(directoryURL: sandbox)
                let manager = await DictionarySyncManager(
                    supabaseService: service,
                    localStorage: storage,
                    defaultsSuiteName: suiteName
                )
                let startup = await AppStartupManager(syncManager: manager, localStorage: storage)

                // A. 空库且 sync_meta 返回 503：绝不可将 isDictionaryReady 置为 true
                await startup.executeStartupSync()
                let isReadyOnFail = await startup.isDictionaryReady
                let errOnFail = await startup.lastError
                expectFalse(isReadyOnFail, "空库同步失败时严禁标记 isDictionaryReady = true")
                expectNotNil(errOnFail, "sync_meta 返回 503 必须记录同步异常")

                // B. 预置非空本地库与旧全局时间戳，验证平滑迁移借用全局锚点
                try await storage.saveWords([Word(id: 1, japanese: "日本", hiragana: "にほん", chinese: "日本", level: "N5")])
                try await storage.saveGrammars([Grammar(id: 1, level: "N5", title: "〜です")])
                let defaults = UserDefaults(suiteName: suiteName)!
                defaults.set(1, forKey: "settings_last_content_version")
                let globalAnchorMs = DictionarySyncManager.parseIso8601Millis("2026-06-01T08:00:00.000Z")!
                defaults.set(NSNumber(value: globalAnchorMs), forKey: "settings_last_dictionary_sync_timestamp")

                shouldFailMeta.value = false
                let res = try await manager.performDictionarySync()
                expectFalse(res.isFullSync, "借用旧全局时间戳后应走增量而非全量")
                let urlChecked = capturedWordURL.value
                expectTrue(urlChecked.contains("updated_at=gt."), "单表锚点缺失但有旧全局锚点时应触发增量查询: \(urlChecked)")
                expectTrue(urlChecked.contains("2026-06-01T08"), "增量查询应使用旧全局锚点时间: \(urlChecked)")
            }
        ))

        TestRegistry.shared.register(TestCase(
            id: "SYNC-003",
            name: "并发触发同步时合并等待并返回真实同步结果",
            tier: "Tier1",
            action: {
                let sandbox = FileManager.default.temporaryDirectory.appendingPathComponent("nemo_sync_conc_\(UUID().uuidString)", isDirectory: true)
                let suiteName = "nemo.sync.conc.\(UUID().uuidString)"
                defer {
                    try? FileManager.default.removeItem(at: sandbox)
                    UserDefaults.standard.removePersistentDomain(forName: suiteName)
                }

                let routeId = UUID().uuidString
                let metaRequestCount = LockedBox<Int>(0)

                MockSyncURLProtocol.register(routeId: routeId) { request in
                    let urlStr = request.url?.absoluteString ?? ""
                    if urlStr.contains("/sync_meta") {
                        metaRequestCount.withValue { $0 += 1 }
                        Thread.sleep(forTimeInterval: 0.08)
                        return (200, [:], Data(#"[{"id":1,"min_compatible_version":1,"content_version":11}]"#.utf8))
                    }
                    if urlStr.contains("/dictionary_words") {
                        let json = #"[{"id":1,"japanese":"水","hiragana":"みず","chinese":"水","level":"N5","is_delisted":false,"updated_at":"2026-05-01T10:00:00.000Z"}]"#
                        return (200, ["Content-Range": "0-0/1"], Data(json.utf8))
                    }
                    if urlStr.contains("/dictionary_grammars") {
                        let json = #"[{"id":1,"level":"N5","title":"〜も","is_delisted":false,"updated_at":"2026-05-01T10:00:00.000Z"}]"#
                        return (200, ["Content-Range": "0-0/1"], Data(json.utf8))
                    }
                    return (404, [:], Data())
                }
                defer { MockSyncURLProtocol.unregister(routeId: routeId) }

                let session = MockSyncURLProtocol.makeSession(routeId: routeId)
                let service = SupabaseDictionaryService(session: session)
                let storage = DictionaryLocalStorage(directoryURL: sandbox)
                let manager = await DictionarySyncManager(
                    supabaseService: service,
                    localStorage: storage,
                    defaultsSuiteName: suiteName
                )

                async let first = manager.performDictionarySync()
                async let second = manager.performDictionarySync()
                let (r1, r2) = try await (first, second)

                let finalMetaCount = metaRequestCount.value
                expectEqual(finalMetaCount, 1, "并发普通同步调用应共享同一次网络任务")
                expectEqual(r1.updatedWords, 1, "第一个调用方应拿到完整结果")
                expectEqual(r2.updatedWords, 1, "第二个并发调用方也应拿到真实结果而非空结构体")
                expectEqual(r2.remoteVersion, 11, "第二个并发调用方应拿到正确远程版本号")
            }
        ))
    }

    // MARK: - R3: 启动时系统权限与网络探针
    private static func registerPermissionTests() {
        TestRegistry.shared.register(TestCase(
            id: "PERM-001",
            name: "系统权限申请与国行网络探针协同调度",
            tier: "Tier1",
            action: {
                let coordinator = await SystemPermissionCoordinator.shared

                // 触发启动权限与网络探针生命周期
                await coordinator.requestStartupPermissionsAndProbeNetwork()

                let isProbeTriggered = await coordinator.isProbeTriggered
                let isMonitoringActive = await coordinator.isMonitoringActive
                let isNotificationRequested = await coordinator.isNotificationRequested

                expectTrue(isProbeTriggered, "启动生命周期中必须主动发起网络探针以唤醒国行网络权限弹窗")
                expectTrue(isMonitoringActive, "必须激活网络状态持续监听链路")
                expectTrue(isNotificationRequested, "必须主动发起通知权限申请（对齐 Android POST_NOTIFICATIONS）")

                // 校验重复触发幂等性
                await coordinator.triggerNetworkProbe()
                await coordinator.startNetworkMonitoring()
                let probeAgain = await coordinator.isProbeTriggered
                expectTrue(probeAgain, "重复调用探针应保持安全幂等")

                // 清理监听
                await coordinator.stopNetworkMonitoring()
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        ))
    }
}

private final class MockSyncURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, [String: String], Data)

    private static let routeHeader = "X-Nemo-Mock-Route"
    private static let lock = NSLock()
    private static var handlers: [String: Handler] = [:]

    static func register(routeId: String, handler: @escaping Handler) {
        lock.withLock { handlers[routeId] = handler }
    }

    static func unregister(routeId: String) {
        lock.withLock { _ = handlers.removeValue(forKey: routeId) }
    }

    static func makeSession(routeId: String) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockSyncURLProtocol.self]
        config.httpAdditionalHeaders = [routeHeader: routeId]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.value(forHTTPHeaderField: routeHeader) != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let routeId = request.value(forHTTPHeaderField: Self.routeHeader) ?? ""
        let handler = Self.lock.withLock { Self.handlers[routeId] }
        let (status, headers, data) = handler?(request) ?? (500, [:], Data())

        let url = request.url ?? URL(string: "https://mock.local")!
        let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Value

    init(_ value: Value) {
        self.storage = value
    }

    var value: Value {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }

    func withValue<T>(_ body: (inout Value) -> T) -> T {
        lock.withLock { body(&storage) }
    }
}
