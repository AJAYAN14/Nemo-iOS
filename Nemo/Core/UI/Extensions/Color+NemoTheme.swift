//
//  Color+NemoTheme.swift
//  Nemo
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public extension Color {
    /// 全局系统一级分组背景语义色
    ///
    /// 遵循 Apple HIG 规范，浅色模式呈现浅灰（#F2F2F7），深色模式呈现纯黑（#000000）。
    static var nemoGroupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color.gray.opacity(0.12)
        #endif
    }

    /// 全局系统二级分组背景语义色（卡片与容器主体底色）
    ///
    /// 浅色模式呈现纯白（#FFFFFF），深色模式呈现深层抬升灰（#1C1C1E）。
    static var nemoSecondaryGroupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Color.white
        #endif
    }

    /// 全局系统三级分组背景语义色（徽章与微缩容器底色）
    static var nemoTertiaryGroupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .tertiarySystemGroupedBackground)
        #else
        Color.gray.opacity(0.2)
        #endif
    }

    // MARK: - 启动屏品牌语义调色盘（纯正原生高保真）

    /// 启动屏深海呼吸环境光晕深海蓝
    static let nemoSplashGlowSky = Color(red: 0x0E / 255.0, green: 0xA5 / 255.0, blue: 0xE9 / 255.0)
    /// 启动屏深海呼吸环境光晕青绿
    static let nemoSplashGlowTeal = Color(red: 0x2D / 255.0, green: 0xD4 / 255.0, blue: 0xBF / 255.0)
    /// 启动屏浅色模式天蓝光晕
    static let nemoSplashGlowLightBlue = Color(red: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0)
    /// 启动屏浅色模式柔橙光晕
    static let nemoSplashGlowOrange = Color(red: 0xFB / 255.0, green: 0x92 / 255.0, blue: 0x3C / 255.0)

    /// 启动屏漂浮装饰玫瑰粉心形
    static let nemoSplashShapeRose = Color(red: 0xFB / 255.0, green: 0x71 / 255.0, blue: 0x85 / 255.0)
    /// 启动屏漂浮装饰浅紫心形
    static let nemoSplashShapeViolet = Color(red: 0xA7 / 255.0, green: 0x8B / 255.0, blue: 0xFA / 255.0)
    /// 启动屏漂浮装饰明蓝圆角块
    static let nemoSplashShapeBlue = Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0)

    // MARK: - 认证与天幕语义色彩（匹配 Metal 天幕底部渐变融合）

    /// 认证界面深色模式画布底色 (#0D0C11)
    static let nemoAuthBackgroundDark = Color(red: 0x0D / 255.0, green: 0x0C / 255.0, blue: 0x11 / 255.0)
    /// 认证界面浅色模式画布底色 (#F7F9FC)
    static let nemoAuthBackgroundLight = Color(red: 0xF7 / 255.0, green: 0xF9 / 255.0, blue: 0xFC / 255.0)
    /// 完善名片页深色模式画布底色 (#100F14)
    static let nemoProfileSetupBackgroundDark = Color(red: 0x10 / 255.0, green: 0x0F / 255.0, blue: 0x14 / 255.0)
    /// 认证主行动玻璃色调（深色）
    static let nemoAuthGlassTintDark = Color(red: 0x25 / 255.0, green: 0x63 / 255.0, blue: 0xEB / 255.0)
    /// 认证主行动玻璃色调（浅色）
    static let nemoAuthGlassTintLight = Color(red: 0x0E / 255.0, green: 0x68 / 255.0, blue: 0xFF / 255.0)
    /// 认证输入框深色底色 (#16151B)
    static let nemoAuthFieldDark = Color(red: 0x16 / 255.0, green: 0x15 / 255.0, blue: 0x1B / 255.0)
}
