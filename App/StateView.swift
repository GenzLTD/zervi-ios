// MARK: - StateView.swift
// state-view + state-skeleton，文案表来自状态组件规格第 2、4 节。
// 颜色只引用 PxToken。
//
// 书面例外（页面可覆盖 title / desc，其余走内置表）：
// - 职位库空：不是时间线，不使用「开始测验」
// - 简历列表空：解析入口就在同一页
// - 职位正文空：行内说明，不带按钮
// - 合伙人职位空：这一版不能发布
// 未登录主行动在本端是「邮箱登录」，不是规格原稿里的「微信登录」。

import SwiftUI

extension Notification.Name {
    static let pxOpenLogin = Notification.Name("zervi.pxOpenLogin")
}

struct PxLoadFailure: Equatable {
    enum Kind: Equatable {
        case offline
        case timeout
        case server
        case unauth
        case other
    }

    let kind: Kind
    let errorId: String

    static func classify(_ error: Error) -> PxLoadFailure {
        let errorId = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(6)).uppercased()
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                return PxLoadFailure(kind: .offline, errorId: errorId)
            case .timedOut:
                return PxLoadFailure(kind: .timeout, errorId: errorId)
            default:
                break
            }
        }
        if let api = error as? APIClient.APIError {
            if api.status == 401 { return PxLoadFailure(kind: .unauth, errorId: errorId) }
            if (500..<600).contains(api.status) { return PxLoadFailure(kind: .server, errorId: errorId) }
        }
        return PxLoadFailure(kind: .other, errorId: errorId)
    }
}

enum PxStateType {
    case empty
    case error
    case noPermission
    case notOpen
    case offline
}

enum PxStateVariant {
    case first, insufficient, filtered
    case general, timeout, server
    case unauth, revoked, osDenied
    case pay, module, region
    case offline, slow
}

enum PxStateSize {
    case page, section, inline
}

struct StateView: View {
    let type: PxStateType
    var variant: PxStateVariant
    var size: PxStateSize = .section
    var errorId: String? = nil
    var titleOverride: String? = nil
    var descOverride: String? = nil
    var onPrimary: (() -> Void)? = nil
    var onSecondary: (() -> Void)? = nil

    init(
        type: PxStateType,
        variant: PxStateVariant,
        size: PxStateSize = .section,
        errorId: String? = nil,
        titleOverride: String? = nil,
        descOverride: String? = nil,
        onPrimary: (() -> Void)? = nil,
        onSecondary: (() -> Void)? = nil
    ) {
        self.type = type
        self.variant = variant
        self.size = size
        self.errorId = errorId
        self.titleOverride = titleOverride
        self.descOverride = descOverride
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
    }

    init(failure: PxLoadFailure, size: PxStateSize = .section, onPrimary: @escaping () -> Void) {
        switch failure.kind {
        case .offline:
            self.init(type: .offline, variant: .offline, size: size, onPrimary: onPrimary)
        case .timeout:
            self.init(type: .error, variant: .timeout, size: size, errorId: failure.errorId, onPrimary: onPrimary)
        case .server:
            self.init(type: .error, variant: .server, size: size, errorId: failure.errorId, onPrimary: onPrimary)
        case .unauth:
            self.init(type: .noPermission, variant: .unauth, size: size, errorId: failure.errorId, onPrimary: onPrimary)
        case .other:
            self.init(type: .error, variant: .general, size: size, errorId: failure.errorId, onPrimary: onPrimary)
        }
    }

    var body: some View {
        let copy = resolvedCopy
        VStack(spacing: 0) {
            Image(systemName: copy.symbol)
                .font(.system(size: iconSide, weight: .light))
                .foregroundStyle(copy.symbolColor)
                .frame(width: iconSide, height: iconSide)
                .accessibilityHidden(true)
            Text(copy.title)
                .font(.system(size: PxType.h2, weight: .semibold))
                .foregroundStyle(PxToken.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.top, PxSpace.s5)
            Text(copy.desc)
                .font(.system(size: PxType.bodySm))
                .foregroundStyle(PxToken.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: 280)
                .padding(.top, PxSpace.s3)
            if let primary = copy.primary, showsPrimary, let action = resolvedPrimary {
                Button(primary, action: action)
                    .font(.system(size: PxType.bodySm, weight: .semibold))
                    .foregroundStyle(PxToken.accentOn)
                    .frame(minWidth: 120)
                    .frame(height: 40)
                    .padding(.horizontal, PxSpace.s6)
                    .background(PxToken.accent, in: RoundedRectangle(cornerRadius: PxRadius.md))
                    .padding(.top, PxSpace.s6)
            }
            if let secondary = copy.secondary, let onSecondary {
                Button(secondary, action: onSecondary)
                    .font(.system(size: PxType.bodySm))
                    .foregroundStyle(PxToken.textSecondary)
                    .padding(.top, PxSpace.s3)
            }
            if let footnote = copy.footnote {
                Text(footnote)
                    .font(.system(size: PxType.micro))
                    .foregroundStyle(PxToken.textTertiary)
                    .padding(.top, PxSpace.s3)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, verticalPadding)
        .accessibilityElement(children: .combine)
    }

    private var resolvedCopy: PxStateCopy {
        var copy = PxStateCopy.builtIn(type: type, variant: variant, errorId: errorId)
        if let titleOverride { copy.title = titleOverride }
        if let descOverride { copy.desc = descOverride }
        return copy
    }

    private var resolvedPrimary: (() -> Void)? {
        if let onPrimary { return onPrimary }
        if type == .noPermission && variant == .unauth {
            return { NotificationCenter.default.post(name: .pxOpenLogin, object: nil) }
        }
        return nil
    }

    private var showsPrimary: Bool {
        if type == .empty && size == .inline { return false }
        return true
    }

    private var iconSide: CGFloat {
        switch size {
        case .page: return 40
        case .section: return 32
        case .inline: return 24
        }
    }

    private var verticalPadding: CGFloat {
        switch size {
        case .page: return PxSpace.s10
        case .section: return PxSpace.s8
        case .inline: return PxSpace.s5
        }
    }
}

private struct PxStateCopy {
    var title: String
    var desc: String
    var primary: String?
    var secondary: String?
    var footnote: String?
    var symbol: String
    var symbolColor: Color

    static func builtIn(type: PxStateType, variant: PxStateVariant, errorId: String?) -> PxStateCopy {
        let request = errorId.map { "请求 #\($0)" }
        switch type {
        case .empty:
            switch variant {
            case .insufficient:
                return PxStateCopy(
                    title: "还看不出来",
                    desc: "趋势需要至少 5 条记录，你现在有 2 条。",
                    primary: "再记一条",
                    secondary: nil,
                    footnote: nil,
                    symbol: "circle",
                    symbolColor: PxToken.textTertiary
                )
            case .filtered:
                return PxStateCopy(
                    title: "没有符合条件的记录",
                    desc: "最近 90 天内没有匹配项，试试放宽时间范围。",
                    primary: "清除筛选",
                    secondary: nil,
                    footnote: nil,
                    symbol: "circle",
                    symbolColor: PxToken.textTertiary
                )
            default:
                return PxStateCopy(
                    title: "这里还空着",
                    desc: "完成一次 3 分钟测验，时间线就会开始生长。",
                    primary: "开始测验",
                    secondary: nil,
                    footnote: nil,
                    symbol: "circle",
                    symbolColor: PxToken.textTertiary
                )
            }
        case .error:
            switch variant {
            case .timeout:
                return PxStateCopy(
                    title: "等太久了",
                    desc: "服务器没有在 15 秒内回应。",
                    primary: "重试",
                    secondary: "稍后再来",
                    footnote: nil,
                    symbol: "hourglass",
                    symbolColor: PxToken.statusDanger
                )
            case .server:
                return PxStateCopy(
                    title: "服务暂时不可用",
                    desc: "我们这边出了点状况，正在处理。",
                    primary: "重试",
                    secondary: "查看状态",
                    footnote: request,
                    symbol: "link",
                    symbolColor: PxToken.statusDanger
                )
            default:
                return PxStateCopy(
                    title: "没能加载出来",
                    desc: "这不是你的问题，再试一次通常就好了。",
                    primary: "重试",
                    secondary: nil,
                    footnote: request,
                    symbol: "link",
                    symbolColor: PxToken.statusDanger
                )
            }
        case .noPermission:
            switch variant {
            case .revoked:
                return PxStateCopy(
                    title: "授权已经撤回",
                    desc: "HR 现在看不到你的趋势了。重新授权不会补发历史。",
                    primary: "重新授权",
                    secondary: "查看授权记录",
                    footnote: nil,
                    symbol: "lock",
                    symbolColor: PxToken.textTertiary
                )
            case .osDenied:
                return PxStateCopy(
                    title: "没拿到相册权限",
                    desc: "只在你选证书照片时才会用到。",
                    primary: "去设置打开",
                    secondary: "用文字代替",
                    footnote: nil,
                    symbol: "lock",
                    symbolColor: PxToken.textTertiary
                )
            default:
                return PxStateCopy(
                    title: "先登录才能看",
                    desc: "你的记录只有你自己能看到。",
                    primary: "邮箱登录",
                    secondary: "了解隐私",
                    footnote: nil,
                    symbol: "lock",
                    symbolColor: PxToken.textTertiary
                )
            }
        case .notOpen:
            switch variant {
            case .module:
                return PxStateCopy(
                    title: "这个功能还没开放",
                    desc: "正在打磨，开放后会在时间线上提示你。",
                    primary: "返回",
                    secondary: nil,
                    footnote: nil,
                    symbol: "hourglass",
                    symbolColor: PxToken.statusWarning
                )
            case .region:
                return PxStateCopy(
                    title: "当前地区暂不支持",
                    desc: "该功能仅在部分地区提供。",
                    primary: "了解详情",
                    secondary: nil,
                    footnote: nil,
                    symbol: "hourglass",
                    symbolColor: PxToken.statusWarning
                )
            default:
                return PxStateCopy(
                    title: "本期不开放付费",
                    desc: "所有功能免费使用，不会扣款。",
                    primary: "继续使用",
                    secondary: nil,
                    footnote: nil,
                    symbol: "hourglass",
                    symbolColor: PxToken.statusWarning
                )
            }
        case .offline:
            if variant == .slow {
                return PxStateCopy(
                    title: "网络有点慢",
                    desc: "还在尝试，你可以先继续浏览。",
                    primary: "继续等待",
                    secondary: nil,
                    footnote: nil,
                    symbol: "wifi.exclamationmark",
                    symbolColor: PxToken.statusWarning
                )
            }
            return PxStateCopy(
                title: "网络断了",
                desc: "你刚才填写的内容已经存在本地。",
                primary: "重试",
                secondary: nil,
                footnote: "恢复网络后会自动重试",
                symbol: "wifi.slash",
                symbolColor: PxToken.statusWarning
            )
        }
    }
}

struct StateSkeleton: View {
    enum Variant {
        case list, card, detail, field
    }

    var variant: Variant
    var rows: Int = 4

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var highlighted = false

    var body: some View {
        content
            .accessibilityLabel("正在加载")
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: PxMotion.shimmer).repeatForever(autoreverses: true)) {
                    highlighted = true
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch variant {
        case .list:
            VStack(spacing: PxSpace.s3) {
                ForEach(0..<max(rows, 1), id: \.self) { _ in
                    bar(height: 56)
                }
            }
        case .card:
            bar(height: 88)
        case .detail:
            VStack(alignment: .leading, spacing: PxSpace.s3) {
                bar(height: 18)
                ForEach(0..<max(rows, 1), id: \.self) { _ in
                    bar(height: 12)
                }
            }
        case .field:
            HStack(spacing: PxSpace.s2) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(fill)
                        .frame(width: 6, height: 6)
                        .opacity(highlighted && index == 1 ? 1 : 0.45)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, PxSpace.s3)
        }
    }

    private func bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: PxRadius.sm)
            .fill(fill)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }

    private var fill: Color {
        highlighted ? PxToken.skeletonHighlight : PxToken.skeletonBase
    }
}
