//
//  NemoApp.swift
//  Nemo
//

import SwiftUI

/// Nemo iOS 应用程序入口
///
/// 负责全局窗口构建与外观模式（深浅色调度）的统一生命周期管理。
@main
struct NemoApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage("settings_dark_mode_option") private var storedDarkMode: String = "auto"
    @AppStorage("settings_auto_strategy") private var storedAutoStrategy: String = "follow_system"
    @AppStorage("settings_dark_start_time") private var darkModeStartTime: String = "21:00"
    @AppStorage("settings_dark_end_time") private var darkModeEndTime: String = "07:00"

    /// 全局认证与会话状态中枢
    @State private var authStore = AuthStore()

    /// 控制启动开屏动画的完成状态
    @State private var isSplashAnimationFinished: Bool = false

    /// 是否应保持开屏保护罩遮挡（等待动画播放完毕且会话完成解析）
    private var isCoverActive: Bool {
        !authStore.isSessionResolved || !isSplashAnimationFinished
    }

    /// 当前生效的全局颜色外观配置
    ///
    /// 当设为自动跟随系统时返回 `nil`，交由系统级外观调度；当设为自定时段时根据时间窗口计算返回 `.dark` 或 `.light`。
    private var currentColorScheme: ColorScheme? {
        if storedDarkMode == "light" {
            return .light
        } else if storedDarkMode == "dark" {
            return .dark
        } else {
            if storedAutoStrategy == "scheduled" {
                return isCurrentTimeInDarkWindow() ? .dark : .light
            }
            return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.nemoGroupedBackground
                    .ignoresSafeArea()

                // 1. 核心导航守卫：仅当开屏转场就绪且会话解析完成，才挂载主界面或登录页，避免启动动画期抢占主线程与 GPU
                if !isCoverActive {
                    if authStore.shouldShowMainInterface {
                        if authStore.needsProfileSetup {
                            ProfileSetupView()
                                .transition(.opacity)
                        } else if authStore.needsCloudRestorePrompt {
                            CloudBackupHistoryView(
                                isFromLogin: true,
                                onSkipRestore: {
                                    authStore.completeCloudRestorePrompt()
                                },
                                onRestoreSuccess: {
                                    authStore.completeCloudRestorePrompt()
                                }
                            )
                            .transition(.opacity)
                        } else {
                            ContentView()
                                .transition(.opacity)
                        }
                    } else if authStore.shouldShowAuthentication {
                        // 未登录/未注册状态：全屏展示登录流程，严禁挂载主界面与底栏
                        LoginScreenView()
                            .transition(.opacity)
                    }
                }

                // 2. 启动开屏保护罩：在动效未完成或会话未解析时保持全屏遮挡
                if isCoverActive {
                    NemoSplashView {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            isSplashAnimationFinished = true
                        }
                    }
                    .transition(.opacity)
                    .zIndex(2)
                }
            }
            .environment(authStore)
            .task {
                // 优先解析本地会话；词库同步与权限探针错峰启动，避开开屏首帧渲染峰值
                async let sessionResolution: () = authStore.resolveSession()
                async let deferredStartup: () = runDeferredStartupTasks()
                _ = await (sessionResolution, deferredStartup)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task.detached(priority: .utility) {
                        await CloudBackupManager.shared.tryAutoBackup(intervalHours: 2)
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoAccountSessionCleared"))) { _ in
                Task {
                    await BackupSupplementalStorage.shared.clearAll()
                    await CloudBackupManager.shared.clearAutoBackupTimestamp()
                    await MainActor.run {
                        CloudBackupStore.shared.clearSessionState()
                    }
                }
            }
            .preferredColorScheme(currentColorScheme)
            .animation(.easeInOut(duration: 0.35), value: currentColorScheme)
        }
    }

    @MainActor
    private func runDeferredStartupTasks() async {
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        AppStartupManager.shared.performStartupSync()
        SystemPermissionCoordinator.shared.requestStartupPermissionsAndProbeNetwork()
        Task.detached(priority: .utility) {
            await CloudBackupManager.shared.tryAutoBackup(intervalHours: 2)
        }
    }

    /// 校验当前本地系统时间是否处于用户设定的深色时间窗口内
    /// - Returns: 若在深色时段内则返回 `true`，否则返回 `false`
    private func isCurrentTimeInDarkWindow() -> Bool {
        let calendar = Calendar.current
        let now = Date()
        let currentHour = calendar.component(.hour, from: now)
        let currentMinute = calendar.component(.minute, from: now)
        let currentTotal = currentHour * 60 + currentMinute

        let startParts = darkModeStartTime.split(separator: ":").compactMap { Int($0) }
        let endParts = darkModeEndTime.split(separator: ":").compactMap { Int($0) }

        guard startParts.count == 2, endParts.count == 2 else { return false }
        let startTotal = startParts[0] * 60 + startParts[1]
        let endTotal = endParts[0] * 60 + endParts[1]

        if startTotal < endTotal {
            return currentTotal >= startTotal && currentTotal < endTotal
        } else {
            // 处理跨午夜时段（例如 21:00 至次日 07:00）
            return currentTotal >= startTotal || currentTotal < endTotal
        }
    }
}
