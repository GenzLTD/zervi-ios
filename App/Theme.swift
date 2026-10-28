// MARK: - Theme.swift
// 配色取自 talent-ai.com.cn 实测色板
import SwiftUI

extension Color {
    /// 深海军蓝（Hero/深色区背景）
    static let navyDark = Color(red: 0x07/255, green: 0x12/255, blue: 0x25/255)
    /// 主蓝渐变两端
    static let brandBlue = Color(red: 0x0a/255, green: 0x66/255, blue: 0xc2/255)
    static let brandCyan = Color(red: 0x00/255, green: 0x77/255, blue: 0xb5/255)
    /// 浅蓝底色（卡片/分区背景）
    static let iceBlue = Color(red: 0xee/255, green: 0xf4/255, blue: 0xff/255)
    static let lavender = Color(red: 0xe9/255, green: 0xee/255, blue: 0xfb/255)
    /// 正文灰蓝
    static let inkBlue = Color(red: 0x30/255, green: 0x40/255, blue: 0x5f/255)
    static let bodyGray = Color(red: 0x46/255, green: 0x50/255, blue: 0x66/255)
    /// 靛蓝点缀
    static let indigoSoft = Color(red: 0xa5/255, green: 0xb4/255, blue: 0xfc/255)
    /// PlanetX 母舰夜色与荧光绿，和小程序 hub 同一套。
    static let planetNight = Color(red: 0.04, green: 0.04, blue: 0.10)
    static let planetLime = Color(red: 0.78, green: 1, blue: 0.31)
}

func planetxTierName(_ tier: String) -> String {
    switch tier {
    case "supporter": return "赞助版"
    case "pro": return "专业版"
    case "enterprise": return "企业版"
    default: return "免费版"
    }
}

// 让 .inkBlue / .iceBlue 等简写在 foregroundStyle/background(ShapeStyle) 上下文可用
extension ShapeStyle where Self == Color {
    static var navyDark: Color { .navyDark }
    static var brandBlue: Color { .brandBlue }
    static var brandCyan: Color { .brandCyan }
    static var iceBlue: Color { .iceBlue }
    static var lavender: Color { .lavender }
    static var inkBlue: Color { .inkBlue }
    static var bodyGray: Color { .bodyGray }
    static var indigoSoft: Color { .indigoSoft }
}
