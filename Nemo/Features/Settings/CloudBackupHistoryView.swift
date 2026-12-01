import SwiftUI

/// 云端备份历史界面
///
/// 支持两种呈现角色：
/// 1. 设置页二级管理页面（`isFromLogin = false`）：标准导航栏与刷新工具按钮；
/// 2. 老用户登录引导页（`isFromLogin = true`）：顶部同步向导 Header 与底部悬浮跳过胶囊按钮。
public struct CloudBackupHistoryView: View {
    public let isFromLogin: Bool
    public let onSkipRestore: (() -> Void)?
    public let onRestoreSuccess: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var store: CloudBackupStore

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年MM月dd日 HH:mm:ss"
        return formatter
    }()

    public init(
        isFromLogin: Bool = false,
        store: CloudBackupStore = .shared,
        onSkipRestore: (() -> Void)? = nil,
        onRestoreSuccess: (() -> Void)? = nil
    ) {
        self.isFromLogin = isFromLogin
        self._store = State(initialValue: store)
        self.onSkipRestore = onSkipRestore
        self.onRestoreSuccess = onRestoreSuccess
    }

    private var isDictionaryPreparing: Bool {
        !store.isDictionaryReady || store.isDictionarySyncing
    }

    public var body: some View {
        ZStack(alignment: .center) {
            Color.nemoGroupedBackground
                .ignoresSafeArea()

            contentBody

            if store.isRestoring {
                restoringOverlay
                    .transition(.opacity)
                    .zIndex(3)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if isFromLogin {
                loginHeroHeader
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isFromLogin && !store.isBusy && store.restoreSuccessMessage == nil {
                bottomSkipButton
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.isBusy)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.restoreSuccessMessage != nil)
        .modifier(ConditionalNavBarModifier(isFromLogin: isFromLogin, isBusy: store.isBusy) {
            Task {
                await store.loadCloudBackups(showRefreshToast: true)
            }
        })
        .nemoToast(message: store.toastMessage, style: store.toastStyle)
        .task {
            await store.loadCloudBackups(showRefreshToast: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoDictionarySyncDidFinish"))) { _ in
            Task {
                await store.refreshDictionaryStatus()
            }
        }
        .sheet(
            isPresented: Binding(
                get: { store.pendingRestoreFileName != nil },
                set: { if !$0 { store.cancelRestoreStrategy() } }
            )
        ) {
            if let fileName = store.pendingRestoreFileName {
                RestoreStrategySheet(
                    fileName: fileName,
                    onSelectStrategy: { strategy in
                        Task {
                            await store.previewRestore(fileName: fileName, strategy: strategy)
                        }
                    },
                    onCancel: {
                        store.cancelRestoreStrategy()
                    }
                )
            }
        }
        .sheet(
            item: Binding(
                get: { store.restorePreview },
                set: { if $0 == nil { store.cancelRestorePreview() } }
            )
        ) { preview in
            RestorePreviewSheet(
                preview: preview,
                onConfirm: {
                    Task {
                        await store.confirmRestore()
                    }
                },
                onCancel: {
                    store.cancelRestorePreview()
                }
            )
        }
        .sheet(
            isPresented: Binding(
                get: { store.restoreSuccessMessage != nil },
                set: { if !$0 { store.clearRestoreSuccess() } }
            )
        ) {
            if let message = store.restoreSuccessMessage {
                RestoreSuccessSheet(
                    message: message,
                    isFromLogin: isFromLogin,
                    onConfirm: {
                        store.clearRestoreSuccess()
                        if isFromLogin {
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(250))
                                onRestoreSuccess?()
                            }
                        }
                    }
                )
            }
        }
    }

    // MARK: - 主内容区

    @ViewBuilder
    private var contentBody: some View {
        if isFromLogin && isDictionaryPreparing && store.cloudBackupList.isEmpty {
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)

                Text("正在准备基础词库...")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)

                Text("请稍候，基础词库下载完成后将自动展示历史备份")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.isCloudSyncing && store.cloudBackupList.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("正在同步云端备份...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.cloudBackupList.isEmpty {
            ScrollView {
                ContentUnavailableView {
                    Label("暂无云端备份", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("返回上一页点击“备份到云端”将数据安全地保存在云端")
                } actions: {
                    Button("刷新列表") {
                        Task {
                            await store.loadCloudBackups(showRefreshToast: true)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .containerRelativeFrame([.horizontal, .vertical])
            }
            .refreshable {
                await store.loadCloudBackups(showRefreshToast: true)
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if isDictionaryPreparing {
                        preparingDictionaryBanner
                    }

                    ForEach(Array(store.cloudBackupList.enumerated()), id: \.element.id) { index, backup in
                        backupItemRow(
                            backup: backup,
                            isLatest: isFromLogin && index == 0,
                            isRestoreEnabled: !isDictionaryPreparing && !store.isBusy
                        )
                    }
                }
                .padding(.horizontal, isFromLogin ? 20 : 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .refreshable {
                await store.loadCloudBackups(showRefreshToast: true)
            }
        }
    }

    // MARK: - 恢复处理中遮罩

    private var restoringOverlay: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)

                Text(store.restoringStatusText.isEmpty ? "正在处理备份..." : store.restoringStatusText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .background(.ultraThickMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.15), radius: 16, y: 6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(store.restoringStatusText.isEmpty ? "正在处理备份" : store.restoringStatusText)
    }

    // MARK: - 登录引导模式 Hero 顶栏

    private var loginHeroHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "icloud.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text("云端档案同步")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                )

                Text("恢复你的学习档案")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.primary)

                Text("检测到云端历史记录，选择一份备份同步至本机")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            NemoFrostedGlassButton(
                shape: Circle(),
                isEnabled: !store.isBusy,
                action: {
                    Task {
                        await store.loadCloudBackups(showRefreshToast: true)
                    }
                }
            ) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .rotationEffect(.degrees(store.isCloudSyncing ? 360 : 0))
                    .animation(
                        store.isCloudSyncing
                            ? .linear(duration: 1.0).repeatForever(autoreverses: false)
                            : .default,
                        value: store.isCloudSyncing
                    )
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel("刷新列表")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background {
            LinearGradient(
                stops: [
                    .init(color: Color.nemoGroupedBackground.opacity(0.96), location: 0.0),
                    .init(color: Color.nemoGroupedBackground.opacity(0.82), location: 0.65),
                    .init(color: Color.nemoGroupedBackground.opacity(0.35), location: 0.88),
                    .init(color: Color.nemoGroupedBackground.opacity(0.0), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: - 底部悬浮跳过按钮

    private var bottomSkipButton: some View {
        VStack {
            NemoColoredGlassButton(
                tint: .blue,
                cornerRadius: 26,
                height: 52,
                action: {
                    if let onSkipRestore {
                        onSkipRestore()
                    } else {
                        dismiss()
                    }
                }
            ) {
                Text("跳过，稍后在设置中恢复")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .background {
            LinearGradient(
                colors: [
                    Color.nemoGroupedBackground.opacity(0.0),
                    Color.nemoGroupedBackground.opacity(0.75),
                    Color.nemoGroupedBackground.opacity(0.95)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: - 子视图部件

    private var preparingDictionaryBanner: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text("基础词库正在准备中，请稍候恢复...")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.red)
            Spacer()
        }
        .padding(14)
        .background(Color.red.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func backupItemRow(
        backup: BackupInfo,
        isLatest: Bool,
        isRestoreEnabled: Bool
    ) -> some View {
        let formattedDate = Self.dateFormatter.string(from: backup.createdDate)
        let sizeKb = String(format: "%.1f", Double(backup.sizeBytes) / 1024.0)

        NemoCard(cornerRadius: 16, padding: 16) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(formattedDate)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .monospacedDigit()

                        if isLatest {
                            Text("最新进度")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.12))
                                )
                        }
                    }

                    Text("文件大小: \(sizeKb) KB")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()

                Button {
                    Task {
                        await store.selectRestoreFile(backup.fileName)
                    }
                } label: {
                    Image(systemName: "icloud.and.arrow.down")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isRestoreEnabled ? Color.accentColor : Color.secondary.opacity(0.4))
                        .frame(width: 40, height: 40)
                        .background(
                            Circle()
                                .fill(
                                    isRestoreEnabled
                                        ? Color.accentColor.opacity(0.12)
                                        : Color.secondary.opacity(0.08)
                                )
                        )
                }
                .buttonStyle(.nemoPressable)
                .disabled(!isRestoreEnabled)
                .accessibilityLabel(isRestoreEnabled ? "恢复此备份" : "词库准备中，暂不可恢复")
            }
        }
        .overlay {
            if isLatest {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1.2)
            }
        }
    }
}

/// 根据进入模式（设置页 Push vs 登录引导全屏）条件挂载导航栏与工具栏
private struct ConditionalNavBarModifier: ViewModifier {
    let isFromLogin: Bool
    let isBusy: Bool
    let onRefresh: () -> Void

    func body(content: Content) -> some View {
        if isFromLogin {
            content
        } else {
            content
                .navigationTitle("云端备份历史")
                .navigationBarTitleDisplayMode(.inline)
                .nemoTopAppBarEffect()
                .background {
                    NemoTabBarFollowsThePush()
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: onRefresh) {
                            if isBusy {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                        .disabled(isBusy)
                        .accessibilityLabel("刷新列表")
                    }
                }
        }
    }
}

#Preview {
    NavigationStack {
        CloudBackupHistoryView()
    }
}
