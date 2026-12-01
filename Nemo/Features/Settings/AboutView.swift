import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 关于 Nemo 界面
///
/// 提供云端更新日志展示、开源项目入口与构建规格信息。
public struct AboutView: View {
    @Environment(\.openURL) private var openURL

    @State private var store = AboutStore()
    @State private var isTabBarHidden: Bool = false
    @State private var toastMessage: String? = nil
    @State private var toastStyle: NemoToastStyle = .info
    @State private var toastTask: Task<Void, Never>? = nil

    private let githubRepoUrl = "https://github.com/AJAYAN14/Nemo"

    public init() {}

    public var body: some View {
        List {
            // MARK: - 版本更新日志
            Section {
                DisclosureGroup(isExpanded: $store.isChangelogExpanded.animation(.easeInOut(duration: 0.2))) {
                    changelogContentView
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(
                            systemName: "info.circle.fill",
                            tint: .blue,
                            size: 28,
                            cornerRadius: 7
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text("更新日志")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text(changelogStatusTip)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(.secondary)
            } header: {
                NemoSectionHeader("版本更新日志")
            }

            // MARK: - 开源与社区
            Section {
                Button {
                    handleOpenGitHubTap()
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(
                            systemName: "chevron.left.forwardslash.chevron.right",
                            tint: .blue,
                            size: 28,
                            cornerRadius: 7
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text("GitHub 项目")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text("访问开源代码仓库，欢迎 Star & Issue")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    showToast("感谢使用 Nemo！陪伴你的每一次记忆成长。", style: .info)
                } label: {
                    HStack(spacing: 12) {
                        NemoSettingIcon(
                            systemName: "person.fill",
                            tint: .purple,
                            size: 28,
                            cornerRadius: 7
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text("主开发者")
                                .font(.body)
                                .foregroundStyle(.primary)

                            Text("AJAYAN14 • 致力于极致体验的日语学习伴侣")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            } header: {
                NemoSectionHeader("开源与社区")
            }

            // MARK: - 版本与构建信息
            Section {
                LabeledContent("应用名称", value: "Nemo")
                LabeledContent("当前版本", value: "v\(store.versionName)")
                LabeledContent("内部构建代号 (Build)", value: "\(store.versionCode)")
                LabeledContent("技术架构", value: "SwiftUI + Swift 6")
            } header: {
                NemoSectionHeader("版本与构建信息")
            }
        }
        .listStyle(.insetGrouped)
        .nemoTopAppBarEffect()
        .navigationTitle("关于 Nemo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isTabBarHidden ? .hidden : .visible, for: .tabBar)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: isTabBarHidden)
        .onAppear {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                isTabBarHidden = true
            }
        }
        .onDisappear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                isTabBarHidden = false
            }
        }
        .task {
            await store.loadInitialData()
        }
        .nemoToast(message: toastMessage, style: toastStyle)
    }

    // MARK: - 子视图

    private var changelogStatusTip: String {
        if store.isLoadingLog {
            return "正在拉取云端更新日志..."
        }
        return store.isChangelogExpanded ? "点击收起详细更新日志" : "点击展开详细更新日志"
    }

    @ViewBuilder
    private var changelogContentView: some View {
        if store.isLoadingLog {
            HStack(spacing: 10) {
                Spacer()
                ProgressView()
                    .controlSize(.small)
                Text("正在同步后端更新日志...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.vertical, 8)
        } else if store.updateConfig != nil {
            if !store.logLines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(store.logLines.enumerated()), id: \.offset) { _, cleanLine in
                        HStack(alignment: .top, spacing: 8) {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 6, height: 6)
                                .padding(.top, 7)

                            Text(cleanLine)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 4)
            } else {
                Text("云端暂未配置本版本更新详情。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(store.errorMessage ?? "未能成功获取云端更新日志")
                    .font(.caption)
                    .foregroundStyle(.red)

                Button {
                    Task {
                        await store.fetchUpdateLog(forceRefresh: true)
                    }
                } label: {
                    Label("重新拉取日志", systemImage: "arrow.clockwise")
                        .font(.footnote.weight(.medium))
                }
                .buttonStyle(.borderless)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - 交互逻辑

    private func handleOpenGitHubTap() {
        #if canImport(UIKit)
        UIPasteboard.general.string = githubRepoUrl
        #endif

        guard let url = URL(string: githubRepoUrl) else {
            showToast("已复制项目地址：\(githubRepoUrl)", style: .info)
            return
        }

        openURL(url) { accepted in
            if accepted {
                showToast("已复制项目地址并打开浏览器", style: .success)
            } else {
                showToast("已复制项目地址：\(githubRepoUrl)", style: .info)
            }
        }
    }

    private func showToast(_ message: String, style: NemoToastStyle) {
        toastTask?.cancel()
        toastMessage = message
        toastStyle = style
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            toastMessage = nil
        }
    }
}

#Preview {
    NavigationStack {
        AboutView()
    }
}
