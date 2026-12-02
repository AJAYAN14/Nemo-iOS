//
//  SettingsHomeView.swift
//  Nemo
//

import SwiftUI
import UniformTypeIdentifiers

/// 个人中心与全局系统设置主视图
///
/// 涵盖账户数据同步、主题与外观配置、学习目标规划、离线发音人与数据备份管理。
public struct SettingsHomeView: View {
    // 认证与会话状态
    @Environment(AuthStore.self) private var authStore
    @State private var isLoginSheetPresented: Bool = false
    @State private var isLogoutAlertPresented: Bool = false

    // 主题外观
    @AppStorage("settings_dark_mode_option") private var storedDarkMode: String = "auto"
    private var appearanceMode: String {
        switch storedDarkMode {
        case "light": return "浅色模式"
        case "dark": return "深色模式"
        default: return "跟随系统"
        }
    }

    // 学习设置配置
    @AppStorage(LearningPreferencesConfig.Keys.dailyWordGoal) private var dailyWordGoal: Int = LearningPreferencesConfig.Defaults.dailyWordGoal
    @AppStorage(LearningPreferencesConfig.Keys.dailyGrammarGoal) private var dailyGrammarGoal: Int = LearningPreferencesConfig.Defaults.dailyGrammarGoal
    @AppStorage(LearningPreferencesConfig.Keys.learningDayResetHour) private var learningDayResetHour: Int = LearningPreferencesConfig.Defaults.learningDayResetHour
    @AppStorage(LearningPreferencesConfig.Keys.isRandomNewContentEnabled) private var isRandomNewContentEnabled: Bool = LearningPreferencesConfig.Defaults.isRandomNewContentEnabled
    @AppStorage(MemoryAlgorithmConfig.Keys.targetRetention) private var targetRetention: Double = MemoryAlgorithmSettings.defaultSettings.targetRetention

    @State private var showRandomConfirmAlert: Bool = false
    @State private var pendingRandomValue: Bool = LearningPreferencesConfig.Defaults.isRandomNewContentEnabled
    @State private var displayStore = LearningDisplaySettingsStore.shared
    @State private var toastMessage: String? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    // 云端备份与本地导出导入
    @State private var backupStore = CloudBackupStore.shared
    @State private var showExportOptionsDialog: Bool = false
    @State private var isExportCompressed: Bool = true
    @State private var exportDocument: BackupExportDocument? = nil
    @State private var isFileExporterPresented: Bool = false
    @State private var exportDefaultFilename: String = "nemo_backup.json.gz"
    @State private var isFileImporterPresented: Bool = false
    @State private var showResetConfirmAlert: Bool = false
    @State private var formattedStorageSize: String = "计算中..."

    private let wordGoalOptions: [Int] = LearningPreferencesConfig.Options.wordGoalOptions
    private let grammarGoalOptions: [Int] = LearningPreferencesConfig.Options.grammarGoalOptions
    private let resetHourOptions: [(hour: Int, label: String)] = LearningPreferencesConfig.Options.resetHourOptions

    private static let exportFilenameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmm"
        return formatter
    }()

    private var activeToastMessage: String? {
        toastMessage ?? backupStore.toastMessage
    }

    private var activeToastStyle: NemoToastStyle {
        toastMessage != nil ? .success : backupStore.toastStyle
    }

    private func triggerLocalExport(compressed: Bool) {
        isExportCompressed = compressed
        let timestamp = Self.exportFilenameFormatter.string(from: Date())
        let ext = compressed ? "json.gz" : "json"
        exportDefaultFilename = "nemo_backup_\(timestamp).\(ext)"

        Task {
            if let data = await backupStore.prepareLocalExport(isCompressed: compressed) {
                exportDocument = BackupExportDocument(data: data)
                isFileExporterPresented = true
            }
        }
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            toastMessage = nil
        }
    }

    private func refreshStorageUsage() async {
        let totalBytes = await Task.detached(priority: .utility) {
            let fileManager = FileManager.default
            guard let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                return Int64(0)
            }
            let folders = ["NemoLearning", "NemoDictionary", "NemoBackup", "NemoAuth"]
            var sum: Int64 = 0
            for folder in folders {
                let dirUrl = appSupport.appendingPathComponent(folder, isDirectory: true)
                if let enumerator = fileManager.enumerator(
                    at: dirUrl,
                    includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) {
                    for case let fileUrl as URL in enumerator {
                        if let values = try? fileUrl.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                           values.isRegularFile == true,
                           let size = values.fileSize {
                            sum += Int64(size)
                        }
                    }
                }
            }
            return sum
        }.value

        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        formattedStorageSize = totalBytes == 0 ? "0 KB" : formatter.string(fromByteCount: totalBytes)
    }

    public init() {}

    public var body: some View {
        List {
            // MARK: - 账户与同步
            Section {
                if authStore.isLoggedIn {
                    NavigationLink {
                        AccountManagementView()
                    } label: {
                        HStack(spacing: 12) {
                            NemoAvatarView(
                                username: authStore.currentUser?.username ?? "Nemo 用户",
                                avatarUrl: authStore.currentUser?.avatarUrl,
                                size: 40
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(authStore.currentUser?.username ?? "Nemo 用户")
                                        .font(.headline)
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)

                                    if authStore.currentUser?.isOnlyGoogleIdentity == true {
                                        GoogleIconView()
                                            .frame(width: 14, height: 14)
                                    }
                                }

                                Text(authStore.currentUser?.email ?? "账号同步已开启")
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()
                        }
                    }
                } else {
                    Button {
                        isLoginSheetPresented = true
                    } label: {
                        HStack(spacing: 12) {
                            NemoAvatarView(username: "未", avatarUrl: nil, size: 40)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("未登录")
                                    .font(.headline)
                                    .foregroundStyle(Color.primary)
                                Text("点击登录以同步学习数据")
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(Color.secondary.opacity(0.6))
                        }
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    Task {
                        await backupStore.backupToCloud()
                    }
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "icloud.and.arrow.up.fill", tint: .cyan, size: 28, cornerRadius: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("备份到云端")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text("将当前进度安全保存在云端")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if backupStore.isCloudSyncing {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(backupStore.isBusy)

                NavigationLink {
                    CloudBackupHistoryView()
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "clock.arrow.circlepath", tint: .indigo, size: 28, cornerRadius: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("云端备份历史")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text("查看或从云端恢复历史备份")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                }
            } header: {
                NemoSectionHeader("账户与同步")
            }

            // MARK: - 主题与外观
            Section {
                NavigationLink {
                    ThemeSettingsView()
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "circle.righthalf.filled", tint: .purple, size: 28, cornerRadius: 7)

                        Text("主题与外观")
                            .font(.body)
                            .foregroundStyle(.primary)

                        Spacer()

                        Text(appearanceMode)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                NemoSectionHeader("主题与外观")
            }

            // MARK: - 学习设置
            Section {
                // 1. 每日单词目标
                HStack(spacing: 12) {
                    NemoSettingIcon(systemName: "target", tint: .orange, size: 28, cornerRadius: 7)

                    Text("每日单词目标")
                        .font(.body)
                        .foregroundStyle(.primary)

                    Spacer()

                    Picker("", selection: $dailyWordGoal) {
                        ForEach(wordGoalOptions, id: \.self) { goal in
                            Text("\(goal)个").tag(goal)
                        }
                    }
                    .pickerStyle(.menu)
                }

                // 2. 每日语法目标
                HStack(spacing: 12) {
                    NemoSettingIcon(systemName: "book.closed.fill", tint: .green, size: 28, cornerRadius: 7)

                    Text("每日语法目标")
                        .font(.body)
                        .foregroundStyle(.primary)

                    Spacer()

                    Picker("", selection: $dailyGrammarGoal) {
                        ForEach(grammarGoalOptions, id: \.self) { goal in
                            Text("\(goal)条").tag(goal)
                        }
                    }
                    .pickerStyle(.menu)
                }

                // 3. 学习日重置时间
                HStack(spacing: 12) {
                    NemoSettingIcon(systemName: "timer", tint: .mint, size: 28, cornerRadius: 7)

                    Text("学习日重置时间")
                        .font(.body)
                        .foregroundStyle(.primary)

                    Spacer()

                    Picker("", selection: $learningDayResetHour) {
                        ForEach(resetHourOptions, id: \.hour) { item in
                            Text(item.label).tag(item.hour)
                        }
                    }
                    .pickerStyle(.menu)
                }

                // 4. 新内容乱序抽取
                HStack(spacing: 12) {
                    NemoSettingIcon(systemName: "shuffle", tint: .teal, size: 28, cornerRadius: 7)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("新内容乱序抽取")
                            .font(.body)
                            .foregroundStyle(.primary)
                        Text(isRandomNewContentEnabled ? "随机抽取新内容" : "按顺序抽取新内容")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Toggle(
                        "",
                        isOn: Binding(
                            get: { isRandomNewContentEnabled },
                            set: { nextValue in
                                guard nextValue != isRandomNewContentEnabled else { return }
                                pendingRandomValue = nextValue
                                showRandomConfirmAlert = true
                            }
                        )
                    )
                    .labelsHidden()
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    pendingRandomValue = !isRandomNewContentEnabled
                    showRandomConfirmAlert = true
                }

                // 5. 学习界面排版
                NavigationLink {
                    LearningDisplaySettingsView()
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "textformat.size", tint: .blue, size: 28, cornerRadius: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("学习界面排版")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text(
                                displayStore.settings.isDefault
                                    ? "字号、字重、行距与字体风格（默认）"
                                    : String(format: "整体缩放 %.2fx · 已自定义排版", displayStore.settings.globalFontScale)
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                }

                // 6. 记忆算法配置
                NavigationLink {
                    MemoryAlgorithmSettingsView()
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "brain.head.profile", tint: .purple, size: 28, cornerRadius: 7)

                        Text("记忆算法配置")
                            .font(.body)
                            .foregroundStyle(.primary)

                        Spacer()

                        Text("保留率 \(Int((targetRetention * 100).rounded()))%")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                // 6. AI 工坊配置
                Button {
                    // TODO: 接入 AI 工坊配置页
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "sparkles", tint: .blue, size: 28, cornerRadius: 7)

                        Text("AI 工坊配置")
                            .font(.body)
                            .foregroundStyle(.primary)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            } header: {
                NemoSectionHeader("学习设置")
            } footer: {
                Text("学习目标与重置时点将影响每日新学分配。重置时间提供零点跨天保护，过了指定时点才计算新一天的打卡与任务。")
            }

            // MARK: - 语音设置
            Section {
                NavigationLink {
                    TtsSettingsView()
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "speaker.wave.2.fill", tint: .pink, size: 28, cornerRadius: 7)

                        Text("语音设置")
                            .font(.body)
                            .foregroundStyle(.primary)

                        Spacer()
                    }
                }
            } header: {
                NemoSectionHeader("语音设置")
            } footer: {
                Text("配置日语与中文发音人、朗读语速、音调以及翻卡自动朗读偏好。")
            }

            // MARK: - 数据管理
            Section {
                Button {
                    showExportOptionsDialog = true
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "square.and.arrow.up.fill", tint: .green, size: 28, cornerRadius: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("导出数据")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text("导出本地数据文件")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if backupStore.isLocalTransferring {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(backupStore.isLocalTransferring)

                Button {
                    isFileImporterPresented = true
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "square.and.arrow.down.fill", tint: .orange, size: 28, cornerRadius: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("导入本地数据")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text("从文件恢复进度")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                }
                .buttonStyle(.plain)
                .disabled(backupStore.isLocalTransferring)

                HStack(spacing: 12) {
                    NemoSettingIcon(systemName: "internaldrive.fill", tint: .cyan, size: 28, cornerRadius: 7)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("存储空间占用")
                            .font(.body)
                            .foregroundStyle(.primary)

                        Text("本地词库与学习进度缓存")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(formattedStorageSize)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Button(role: .destructive) {
                    showResetConfirmAlert = true
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "trash.fill", tint: .red, size: 28, cornerRadius: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("重置学习进度")
                                .font(.body)
                                .foregroundStyle(.red)

                            Text("清空所有数据 (慎用)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if backupStore.isResettingProgress {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(backupStore.isResettingProgress)

                if authStore.isLoggedIn {
                    Button(role: .destructive) {
                        isLogoutAlertPresented = true
                    } label: {
                        HStack(spacing: 12) {
                            NemoSettingIcon(systemName: "rectangle.portrait.and.arrow.right", tint: .red, size: 28, cornerRadius: 7)

                            Text("退出登录")
                                .font(.body)
                                .foregroundStyle(.red)

                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                NemoSectionHeader("数据管理")
            }

            // MARK: - 关于
            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(systemName: "info.circle.fill", tint: .gray, size: 28, cornerRadius: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("关于 Nemo")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text("版本 v\(AppVersionInfo.current().versionName) • 更新日志")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                NemoSectionHeader("关于")
            } footer: {
                Text("Nemo 专注于极致纯粹、无干扰的高效日语学习体验。")
            }
        }
        .listStyle(.insetGrouped)
        .nemoTopAppBarEffect()
        .navigationTitle("个人")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $isLoginSheetPresented) {
            LoginScreenView()
        }
        .alert("退出登录", isPresented: $isLogoutAlertPresented) {
            Button("取消", role: .cancel) {}
            Button("退出", role: .destructive) {
                Task {
                    await authStore.logoutWithNuclearClear()
                }
            }
        } message: {
            Text("确定要退出当前登录账号吗？本地单用户会话将被安全抹除。")
        }
        .alert(pendingRandomValue ? "开启乱序抽取" : "关闭乱序抽取", isPresented: $showRandomConfirmAlert) {
            Button("取消", role: .cancel) {}
            Button("确定") {
                isRandomNewContentEnabled = pendingRandomValue
            }
        } message: {
            Text(
                pendingRandomValue
                    ? "确定要开启新内容乱序抽取吗？开启后将在同等级内随机抽取新内容（下一次开始新学习或加餐时生效，当前进行中的会话不受影响）。"
                    : "确定要关闭新内容乱序抽取吗？关闭后将按顺序抽取新内容（下一次开始新学习或加餐时生效，当前进行中的会话不受影响）。"
            )
        }
        .onChange(of: dailyWordGoal) { oldValue, newValue in
            guard oldValue != newValue else { return }
            showToast("每日单词目标已更新为 \(newValue) 个")
        }
        .onChange(of: dailyGrammarGoal) { oldValue, newValue in
            guard oldValue != newValue else { return }
            showToast("每日语法目标已更新为 \(newValue) 条")
        }
        .alert("导出选项", isPresented: $showExportOptionsDialog) {
            Button("压缩导出 (推荐)") {
                triggerLocalExport(compressed: true)
            }
            Button("纯文本导出") {
                triggerLocalExport(compressed: false)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("压缩导出能大幅减小文件体积并保护数据结构；纯文本导出则文件较大，但可用文本编辑器直接阅读，适合用于调试。")
        }
        .fileExporter(
            isPresented: $isFileExporterPresented,
            document: exportDocument,
            contentType: isExportCompressed ? .data : .json,
            defaultFilename: exportDefaultFilename
        ) { result in
            exportDocument = nil
            backupStore.handleLocalExportCompletion(result)
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.json, .plainText, .gzip, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task {
                    await backupStore.importLocalBackup(from: url)
                    await refreshStorageUsage()
                }
            case .failure(let error):
                backupStore.showToast("选择文件失败: \(error.localizedDescription)", style: .error)
            }
        }
        .alert("确认重置", isPresented: $showResetConfirmAlert) {
            Button("取消", role: .cancel) {}
            Button("确认重置", role: .destructive) {
                Task {
                    await backupStore.resetLearningData()
                    await refreshStorageUsage()
                }
            }
        } message: {
            Text("您确定要重置所有学习进度吗？此操作将永久删除本地所有进度数据，且无法撤销。")
        }
        .task {
            await refreshStorageUsage()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoBackupDidRestore"))) { _ in
            Task {
                await refreshStorageUsage()
            }
        }
        .nemoToast(message: activeToastMessage, style: activeToastStyle)
    }
}

#Preview {
    NavigationStack {
        SettingsHomeView()
            .environment(AuthStore())
    }
}
