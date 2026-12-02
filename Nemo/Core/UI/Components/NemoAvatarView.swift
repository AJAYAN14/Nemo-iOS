import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// 远程头像内存与磁盘缓存加载器
@MainActor
private enum NemoAvatarImageLoader {
    #if canImport(UIKit)
    private static let memoryCache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 100
        return cache
    }()
    #elseif canImport(AppKit)
    private static let memoryCache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 100
        return cache
    }()
    #endif

    private static let urlCache = URLCache(
        memoryCapacity: 20 * 1024 * 1024,
        diskCapacity: 100 * 1024 * 1024,
        diskPath: "NemoAvatarCache"
    )

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = urlCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    static func cachedImage(for url: URL) -> Image? {
        #if canImport(UIKit)
        if let mem = memoryCache.object(forKey: url as NSURL) {
            return Image(uiImage: mem)
        }
        if let cached = urlCache.cachedResponse(for: URLRequest(url: url)),
           let uiImage = UIImage(data: cached.data) {
            memoryCache.setObject(uiImage, forKey: url as NSURL)
            return Image(uiImage: uiImage)
        }
        #elseif canImport(AppKit)
        if let mem = memoryCache.object(forKey: url as NSURL) {
            return Image(nsImage: mem)
        }
        if let cached = urlCache.cachedResponse(for: URLRequest(url: url)),
           let nsImage = NSImage(data: cached.data) {
            memoryCache.setObject(nsImage, forKey: url as NSURL)
            return Image(nsImage: nsImage)
        }
        #endif
        return nil
    }

    static func loadImage(from url: URL) async -> Image? {
        if let cached = cachedImage(for: url) {
            return cached
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15

        guard let (data, response) = try? await session.data(for: request),
              let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode),
              !data.isEmpty else {
            return nil
        }

        #if canImport(UIKit)
        guard let uiImage = UIImage(data: data) else { return nil }
        memoryCache.setObject(uiImage, forKey: url as NSURL)
        urlCache.storeCachedResponse(
            CachedURLResponse(response: response, data: data, storagePolicy: .allowed),
            for: URLRequest(url: url)
        )
        return Image(uiImage: uiImage)
        #elseif canImport(AppKit)
        guard let nsImage = NSImage(data: data) else { return nil }
        memoryCache.setObject(nsImage, forKey: url as NSURL)
        urlCache.storeCachedResponse(
            CachedURLResponse(response: response, data: data, storagePolicy: .allowed),
            for: URLRequest(url: url)
        )
        return Image(nsImage: nsImage)
        #else
        return nil
        #endif
    }
}

/// 预设渐变头像描述模型
public struct NemoPresetAvatar: Identifiable, Hashable {
    public let id: String
    public let name: String
    public let emoji: String
    public let colors: [Color]

    public init(id: String, name: String, emoji: String, colors: [Color]) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.colors = colors
    }

    /// 预设协议路径前缀
    public static let protocolPrefix = "preset:"

    /// 全部 16 款预设渐变头像列表
    public static let allPresets: [NemoPresetAvatar] = [
        NemoPresetAvatar(id: "sunset", name: "日落", emoji: "🌅", colors: [.red, .orange, .yellow]),
        NemoPresetAvatar(id: "ocean", name: "海洋", emoji: "🌊", colors: [.indigo, .blue, .cyan]),
        NemoPresetAvatar(id: "forest", name: "森林", emoji: "🌲", colors: [.mint, .teal, .green]),
        NemoPresetAvatar(id: "lavender", name: "薰衣草", emoji: "💜", colors: [.purple, .indigo, .pink]),
        NemoPresetAvatar(id: "mint", name: "薄荷", emoji: "🍃", colors: [.mint, .cyan, .teal]),
        NemoPresetAvatar(id: "coral", name: "珊瑚", emoji: "🪸", colors: [.pink, .red, .orange]),
        NemoPresetAvatar(id: "golden", name: "金色", emoji: "✨", colors: [.yellow, .orange, .pink]),
        NemoPresetAvatar(id: "aurora", name: "极光", emoji: "🌌", colors: [.purple, .indigo, .blue]),
        NemoPresetAvatar(id: "peach", name: "蜜桃", emoji: "🍑", colors: [.orange, .pink, .yellow]),
        NemoPresetAvatar(id: "autumn", name: "秋叶", emoji: "🍂", colors: [.red, .orange, .brown]),
        NemoPresetAvatar(id: "sky", name: "天空", emoji: "☁️", colors: [.blue, .cyan, .mint]),
        NemoPresetAvatar(id: "lemon", name: "柠檬", emoji: "🍋", colors: [.yellow, .mint, .orange]),
        NemoPresetAvatar(id: "midnight", name: "午夜", emoji: "🌙", colors: [.indigo, .blue, .purple]),
        NemoPresetAvatar(id: "galaxy", name: "星系", emoji: "🌟", colors: [.purple, .indigo, .teal]),
        NemoPresetAvatar(id: "tropical", name: "热带", emoji: "🏖️", colors: [.pink, .orange, .yellow]),
        NemoPresetAvatar(id: "cherry", name: "樱花", emoji: "🌸", colors: [.pink, .purple, .red])
    ]

    /// 判断路径是否为预设头像协议
    public static func isPresetPath(_ path: String?) -> Bool {
        guard let path else { return false }
        return path.hasPrefix(protocolPrefix)
    }

    /// 根据协议路径解析对应预设头像（兼容字符串 ID 与旧数字索引）
    public static func resolve(from path: String?) -> NemoPresetAvatar? {
        guard let path, path.hasPrefix(protocolPrefix) else { return nil }
        let rawId = String(path.dropFirst(protocolPrefix.count))
        if let matched = allPresets.first(where: { $0.id == rawId }) {
            return matched
        }
        if let index = Int(rawId), index >= 1, index <= allPresets.count {
            return allPresets[index - 1]
        }
        return nil
    }

    /// 生成标准预设协议路径
    public var protocolPath: String {
        "\(Self.protocolPrefix)\(id)"
    }
}

/// 通用用户头像渲染组件
///
/// 支持远程图片加载、16 款预设渐变与 Emoji 渲染，以及基于用户名稳定哈希的首字母彩色兜底头像。
public struct NemoAvatarView: View {
    public let username: String
    public let avatarUrl: String?
    public let size: CGFloat
    public let showEditBadge: Bool
    public let editBadgeSystemImage: String
    public var onEditTap: (() -> Void)?

    @State private var remoteImage: Image?
    @State private var isLoadingRemoteImage: Bool = false

    /// 初始化用户头像视图
    /// - Parameters:
    ///   - username: 用户名，用于生成首字母兜底头像与稳定背景色
    ///   - avatarUrl: 头像地址或预设协议路径
    ///   - size: 头像直径，默认值为 80 pt
    ///   - showEditBadge: 是否显示右下角编辑角标，默认值为 false
    ///   - editBadgeSystemImage: 编辑角标 SF Symbols 图标名，默认值为 `camera.fill`
    ///   - onEditTap: 点击头像或编辑角标时的回调
    public init(
        username: String = "用户",
        avatarUrl: String?,
        size: CGFloat = 80,
        showEditBadge: Bool = false,
        editBadgeSystemImage: String = "camera.fill",
        onEditTap: (() -> Void)? = nil
    ) {
        self.username = username
        self.avatarUrl = avatarUrl
        self.size = size
        self.showEditBadge = showEditBadge
        self.editBadgeSystemImage = editBadgeSystemImage
        self.onEditTap = onEditTap
    }

    private static let fallbackPalette: [Color] = [
        .red, .pink, .purple, .indigo, .blue, .cyan,
        .teal, .mint, .green, .orange, .yellow, .brown
    ]

    private var initialCharacter: String {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    private var deterministicBackgroundColor: Color {
        var hash: Int32 = 0
        for unit in username.utf16 {
            hash = 31 &* hash &+ Int32(unit)
        }
        let positive = hash == Int32.min ? 0 : abs(Int(hash))
        return Self.fallbackPalette[positive % Self.fallbackPalette.count]
    }

    @ViewBuilder
    private var fallbackInitialView: some View {
        Circle()
            .fill(deterministicBackgroundColor)
            .frame(width: size, height: size)
            .overlay {
                Text(initialCharacter)
                    .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
    }

    @ViewBuilder
    private var avatarCore: some View {
        if let preset = NemoPresetAvatar.resolve(from: avatarUrl) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: preset.colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay {
                    Text(preset.emoji)
                        .font(.system(size: size * 0.42))
                }
        } else if let avatarUrl, !avatarUrl.isEmpty,
                  !NemoPresetAvatar.isPresetPath(avatarUrl),
                  let url = URL(string: avatarUrl) {
            if let resolvedImage = remoteImage ?? NemoAvatarImageLoader.cachedImage(for: url) {
                resolvedImage
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else if isLoadingRemoteImage {
                Circle()
                    .fill(Color.nemoTertiaryGroupedBackground)
                    .frame(width: size, height: size)
                    .overlay {
                        ProgressView()
                            .controlSize(.small)
                    }
            } else {
                fallbackInitialView
            }
        } else {
            fallbackInitialView
        }
    }

    private var remoteAvatarTaskKey: String {
        avatarUrl ?? ""
    }

    public var body: some View {
        avatarBody
            .task(id: remoteAvatarTaskKey) {
                guard let avatarUrl, !avatarUrl.isEmpty,
                      !NemoPresetAvatar.isPresetPath(avatarUrl),
                      let url = URL(string: avatarUrl) else {
                    remoteImage = nil
                    isLoadingRemoteImage = false
                    return
                }

                if let cached = NemoAvatarImageLoader.cachedImage(for: url) {
                    remoteImage = cached
                    isLoadingRemoteImage = false
                    return
                }

                remoteImage = nil
                isLoadingRemoteImage = true
                let loaded = await NemoAvatarImageLoader.loadImage(from: url)
                guard !Task.isCancelled else { return }
                remoteImage = loaded
                isLoadingRemoteImage = false
            }
    }

    @ViewBuilder
    private var avatarBody: some View {
        let baseContent = ZStack(alignment: .bottomTrailing) {
            avatarCore
                .clipShape(Circle())
                .overlay {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                }

            if showEditBadge {
                let badgeSize = max(22, size * 0.3)
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: badgeSize, height: badgeSize)
                    .overlay {
                        Image(systemName: editBadgeSystemImage)
                            .font(.system(size: badgeSize * 0.48, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .overlay {
                        Circle()
                            .strokeBorder(Color.nemoGroupedBackground, lineWidth: 2)
                    }
                    .offset(x: 2, y: 2)
            }
        }
        .contentShape(Circle())

        if let onEditTap {
            baseContent.onTapGesture {
                onEditTap()
            }
        } else {
            baseContent
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        NemoAvatarView(username: "佐藤健太郎", avatarUrl: nil, size: 72, showEditBadge: true)
        NemoAvatarView(username: "Nemo", avatarUrl: "preset:sunset", size: 72)
        NemoAvatarView(username: "Nemo", avatarUrl: "preset:aurora", size: 72)
    }
    .padding()
}
