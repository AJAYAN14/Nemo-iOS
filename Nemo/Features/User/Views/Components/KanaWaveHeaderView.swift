import SwiftUI
#if canImport(UIKit) && canImport(WebKit)
import UIKit
import WebKit
#endif

/// 顶部装饰性假名流动天幕视图（通过 WKWebView WebGL 2 1:1 渲染同款着色器）
public struct KanaWaveHeaderView: View {
    public var fadeColor: Color?

    @Environment(\.colorScheme) private var colorScheme

    public init(fadeColor: Color? = nil) {
        self.fadeColor = fadeColor
    }

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var resolvedFadeHex: String {
        if let fadeColor {
            #if canImport(UIKit)
            let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
            let uiColor = UIColor(fadeColor).resolvedColor(with: traits)
            var r: CGFloat = 0
            var g: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
                let ri = Int(round(min(max(r, 0), 1) * 255))
                let gi = Int(round(min(max(g, 0), 1) * 255))
                let bi = Int(round(min(max(b, 0), 1) * 255))
                return String(format: "#%02x%02x%02x", ri, gi, bi)
            }
            #endif
        }
        return isDark ? "#0d0c11" : "#f7f9fc"
    }

    public var body: some View {
        #if canImport(UIKit) && canImport(WebKit)
        KanaWaveWebView(isDark: isDark, fadeHex: resolvedFadeHex)
        #else
        Color.clear
        #endif
    }
}

#if canImport(UIKit) && canImport(WebKit)

private struct KanaWaveWebView: UIViewRepresentable {
    let isDark: Bool
    let fadeHex: String

    func makeCoordinator() -> Coordinator {
        Coordinator(isDark: isDark, fadeHex: fadeHex)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = false

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.underPageBackgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = context.coordinator
        webView.alpha = 0

        if let html = Self.loadKanaWaveHTML() {
            webView.loadHTMLString(html, baseURL: nil)
        }

        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.isDark = isDark
        context.coordinator.fadeHex = fadeHex
        context.coordinator.applyTheme(on: uiView)
    }

    private static func loadKanaWaveHTML() -> String? {
        let candidateURL =
            Bundle.main.url(forResource: "kana_wave", withExtension: "html")
            ?? Bundle.main.url(forResource: "kana_wave", withExtension: "html", subdirectory: "Shaders")
            ?? Bundle.main.url(forResource: "kana_wave", withExtension: "html", subdirectory: "Resources/Shaders")

        guard let url = candidateURL else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var isDark: Bool
        var fadeHex: String
        private var isLoaded: Bool = false

        init(isDark: Bool, fadeHex: String) {
            self.isDark = isDark
            self.fadeHex = fadeHex
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            applyTheme(on: webView)
            UIView.animate(withDuration: 0.25) {
                webView.alpha = 1
            }
        }

        func applyTheme(on webView: WKWebView) {
            guard isLoaded else { return }
            let fadeGradient = Self.makeFadeGradient(hex: fadeHex)
            let script = "if (window.setTheme) window.setTheme(\(isDark ? "true" : "false"), null, '\(fadeGradient)');"
            webView.evaluateJavaScript(script, completionHandler: nil)
        }

        private static func makeFadeGradient(hex: String) -> String {
            let clean = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            guard clean.count == 6, let value = UInt32(clean, radix: 16) else {
                return "linear-gradient(to bottom, rgba(13,12,17,0) 0%, #0d0c11 100%)"
            }
            let r = (value >> 16) & 0xFF
            let g = (value >> 8) & 0xFF
            let b = value & 0xFF
            return "linear-gradient(to bottom, rgba(\(r),\(g),\(b),0) 0%, #\(clean) 100%)"
        }
    }
}

#endif
