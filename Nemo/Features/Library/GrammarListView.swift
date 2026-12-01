import SwiftUI

/// 语法列表界面状态中枢。
@MainActor
@Observable
final class GrammarListStore {
    var allGrammars: [Grammar] = []
    var learnedGrammarIds: Set<Int> = []
    var selectedLevel: JLPTLevel = .all
    var selectedFilter: StudyFilter = .all
    var searchText: String = ""
    var isLoading: Bool = true
    var isSyncing: Bool = false
    var syncStatusText: String? = nil
    var errorMessage: String? = nil
    var toastMessage: String? = nil
    var toastStyle: NemoToastStyle = .info
    private var toastTask: Task<Void, Never>? = nil

    /// 标题：全量时显示“语法列表”，选中分级时动态联动
    var headerTitle: String {
        if selectedLevel == .all {
            return "语法列表"
        } else {
            return "语法列表 (\(selectedLevel.rawValue))"
        }
    }

    private var statusAndQueryMatchedGrammars: [Grammar] {
        allGrammars.filter { grammar in
            let matchFilter: Bool
            switch selectedFilter {
            case .all:
                matchFilter = true
            case .learned:
                matchFilter = learnedGrammarIds.contains(grammar.id)
            case .unlearned:
                matchFilter = !learnedGrammarIds.contains(grammar.id)
            }
            return matchFilter && grammar.matches(query: searchText)
        }
    }

    var filteredTotalCount: Int {
        statusAndQueryMatchedGrammars.count
    }

    /// 各等级统计字典
    var countsByLevel: [JLPTLevel: Int] {
        let base = statusAndQueryMatchedGrammars
        var dict: [JLPTLevel: Int] = [:]
        for level in [JLPTLevel.n1, .n2, .n3, .n4, .n5] {
            dict[level] = base.filter { $0.level.uppercased() == level.rawValue }.count
        }
        return dict
    }

    /// 根据当前所选学习状态、等级与搜索词过滤后的语法列表
    var filteredGrammars: [Grammar] {
        statusAndQueryMatchedGrammars.filter { grammar in
            if selectedLevel == .all {
                return true
            }
            return grammar.level.uppercased() == selectedLevel.rawValue
        }
    }

    /// 同步读取本地持久化学习进度，刷新已掌握语法 ID 集合
    func reloadStudyStates() async {
        let states = (try? await LearningLocalStorage.shared.getAllGrammarStudyStates()) ?? [:]
        self.learnedGrammarIds = Set(states.values.filter { $0.repetitionCount > 0 }.map(\.grammarId))
    }

    /// 从本地缓存重载语法列表
    func reloadFromLocalCache() async {
        do {
            let cached = try await DictionaryLocalStorage.shared.loadGrammars().filter { !$0.isDelisted }
            if !cached.isEmpty {
                self.allGrammars = cached
                self.errorMessage = nil
                self.isLoading = false
            }
        } catch {
            // 忽略读取异常
        }
    }

    /// 初始化载入：优先读取本地离线沙盒，若无数据则自动触发云端同步
    func loadInitialData() async {
        await reloadStudyStates()
        do {
            let cached = try await DictionaryLocalStorage.shared.loadGrammars().filter { !$0.isDelisted }
            if !cached.isEmpty {
                self.allGrammars = cached
                self.isLoading = false
                return
            }
        } catch {
            // 本地读取异常时继续尝试云端同步
        }

        await syncFromRemote(forceIncremental: false)
    }

    /// 经由统一同步中枢拉取云端更新并刷新列表
    func syncFromRemote(forceIncremental: Bool = false) async {
        isSyncing = true
        errorMessage = nil
        syncStatusText = forceIncremental ? "正在检查语法库更新..." : "正在连接云端语法库..."

        do {
            let result = try await DictionarySyncManager.shared.performDictionarySync(
                forceFullSync: false,
                forceIncremental: forceIncremental
            )
            let updatedGrammars = try await DictionaryLocalStorage.shared.loadGrammars().filter { !$0.isDelisted }
            self.allGrammars = updatedGrammars
            await reloadStudyStates()

            if forceIncremental {
                if result.updatedWords > 0 || result.updatedGrammars > 0 {
                    var parts: [String] = []
                    if result.updatedWords > 0 { parts.append("\(result.updatedWords) 个单词") }
                    if result.updatedGrammars > 0 { parts.append("\(result.updatedGrammars) 条语法") }
                    showToast("已增量更新 " + parts.joined(separator: "、"), style: .success)
                } else {
                    showToast("已是最新语法库 (V\(result.remoteVersion))", style: .info)
                }
            }
        } catch {
            if allGrammars.isEmpty {
                self.errorMessage = "语法库同步失败，请检查网络连接"
            } else if forceIncremental {
                showToast("语法库同步失败，请检查网络连接", style: .error)
            }
        }

        self.isLoading = false
        self.isSyncing = false
        self.syncStatusText = nil
    }

    /// 原生下拉刷新增量触发
    func refresh() async {
        await syncFromRemote(forceIncremental: true)
    }

    private func showToast(_ message: String, style: NemoToastStyle) {
        toastTask?.cancel()
        toastStyle = style
        toastMessage = message
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}

/// 语法列表主界面视图（支持二级推入导航与底层悬浮胶囊搜索栏规范）。
public struct GrammarListView: View {
    @State private var store = GrammarListStore()
    @State private var showScrollToTop: Bool = false

    public init() {}

    public var body: some View {
        ScrollViewReader { scrollProxy in
            VStack(spacing: 8) {
                // 苹果原生状态分段控制器
                Picker("学习状态", selection: $store.selectedFilter) {
                    ForEach(StudyFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)

                // 主内容区域
                ZStack(alignment: .bottomTrailing) {
                    Color(uiColor: .systemGroupedBackground)
                        .ignoresSafeArea()

                    if store.isLoading {
                        DictionarySkeletonView()
                    } else if store.isSyncing && store.allGrammars.isEmpty {
                        syncingProgressCard
                    } else if store.filteredGrammars.isEmpty {
                        emptyStateView
                    } else {
                        grammarsListView(scrollProxy: scrollProxy)
                    }

                    // 词库通用磨砂回顶悬浮按钮（100% 对齐 Android LibraryScrollToTopButton）
                    if showScrollToTop {
                        LibraryScrollToTopButton {
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                                scrollProxy.scrollTo("TOP_ANCHOR", anchor: .top)
                            }
                        }
                        .padding(.trailing, 20)
                        .padding(.bottom, 24)
                    }
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.82), value: store.selectedFilter)
            .animation(.spring(response: 0.35, dampingFraction: 0.82), value: store.selectedLevel)
            .animation(.spring(response: 0.35, dampingFraction: 0.82), value: showScrollToTop)
            .onChange(of: store.searchText) { _, _ in
                showScrollToTop = false
                scrollProxy.scrollTo("TOP_ANCHOR", anchor: .top)
            }
            .onChange(of: store.selectedFilter) { _, _ in
                showScrollToTop = false
                scrollProxy.scrollTo("TOP_ANCHOR", anchor: .top)
            }
            .onChange(of: store.selectedLevel) { _, _ in
                showScrollToTop = false
                scrollProxy.scrollTo("TOP_ANCHOR", anchor: .top)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .background {
            NemoTabBarFollowsThePush()
        }
        .navigationTitle(store.headerTitle)
        .navigationBarTitleDisplayMode(.inline)
        // 100% 对齐参考项目 Clash-Client 原生架构：placement: .toolbar + DefaultToolbarItem(kind: .search, placement: .bottomBar)
        .searchable(
            text: $store.searchText,
            placement: .toolbar,
            prompt: Text("搜索语法句型或核心释义")
        )
        .toolbar {
            // 顶栏右侧：原生分级筛选菜单
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Section("JLPT 等级筛选") {
                        Button {
                            withAnimation { store.selectedLevel = .all }
                        } label: {
                            if store.selectedLevel == .all {
                                Label("全部级别 (\(store.filteredTotalCount) 条)", systemImage: "checkmark")
                            } else {
                                Text("全部级别 (\(store.filteredTotalCount) 条)")
                            }
                        }

                        Divider()

                        ForEach([JLPTLevel.n5, .n4, .n3, .n2, .n1]) { level in
                            let count = store.countsByLevel[level] ?? 0
                            Button {
                                withAnimation { store.selectedLevel = level }
                            } label: {
                                if store.selectedLevel == level {
                                    Label("\(level.rawValue) (\(count) 条)", systemImage: "checkmark")
                                } else {
                                    Text("\(level.rawValue) (\(count) 条)")
                                }
                            }
                        }
                    }
                } label: {
                    Label(
                        "等级筛选",
                        systemImage: store.selectedLevel == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
                    )
                    .font(.body)
                }
            }

            // 底部悬浮搜索栏：原生指派至 .bottomBar
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
        }
        .toolbar(.hidden, for: .tabBar)
        // 原生下拉刷新
        .refreshable {
            await store.refresh()
        }
        .task {
            await store.loadInitialData()
        }
        .onAppear {
            Task { await store.reloadStudyStates() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoLearningSessionDidFinish"))) { _ in
            Task { await store.reloadStudyStates() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NemoDictionarySyncDidFinish"))) { _ in
            Task { await store.reloadFromLocalCache() }
        }
        .nemoToast(message: store.toastMessage, style: store.toastStyle)
    }

    // MARK: - 语法列表渲染（基于 Cell 复用 List 保证大体量满帧，支持入场动效）
    private func grammarsListView(scrollProxy: ScrollViewProxy) -> some View {
        List {
            Color.clear
                .frame(height: 0.1)
                .id("TOP_ANCHOR")
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            ForEach(Array(store.filteredGrammars.enumerated()), id: \.element.id) { index, grammar in
                GrammarListItemView(grammar: grammar)
                    .animateListItem()
                    .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .onAppear {
                        if index >= 6 {
                            if !showScrollToTop {
                                showScrollToTop = true
                            }
                        } else if index <= 2 {
                            if showScrollToTop {
                                showScrollToTop = false
                            }
                        }
                    }
            }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
    }

    // MARK: - 首次同步进度卡片
    private var syncingProgressCard: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)

            Text(store.syncStatusText ?? "正在从云端拉取语法库...")
                .font(.headline)
                .foregroundStyle(.primary)

            Text("首次同步约 740+ 条目，完成持久化后可全离线秒开")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .padding(.horizontal, 32)
    }

    // MARK: - 搜索空状态
    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)

            if !store.searchText.isEmpty {
                Text("未找到与 “\(store.searchText)” 相关的语法")
                    .font(.body)
                    .foregroundStyle(.secondary)
            } else if let error = store.errorMessage {
                Text(error)
                    .font(.body)
                    .foregroundStyle(.secondary)

                Button("重试同步") {
                    Task { await store.syncFromRemote() }
                }
                .font(.callout.weight(.semibold))
                .buttonStyle(.borderedProminent)
            } else {
                Text(store.selectedFilter == .all ? "暂无 \(store.selectedLevel.title) 级别的语法条目" : "当前筛选条件下暂无\(store.selectedFilter.title)语法条目")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(32)
    }
}
