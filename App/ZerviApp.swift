// MARK: - ZerviApp.swift
import SwiftUI

@main
struct ZerviApp: App {
    /// 全 App 共用的登录态。隐私门通过后才从钥匙串恢复并校验 token。
    @StateObject private var auth = AuthStore()
    @StateObject private var gate = AppGate()
    /// 记住上次停留的 Tab（默认母舰）
    @State private var selectedTab = 0

    var body: some Scene {
        WindowGroup {
            Group {
                if !gate.privacyAccepted || !gate.ageConfirmed {
                    PrivacyGateView()
                } else if gate.identity.isEmpty {
                    OnboardingView()
                } else {
                    TabView(selection: $selectedTab) {
                        HubView()
                            .tabBarClearance()
                            .tabItem { Label("母舰", systemImage: "airplane") }
                            .tag(0)
                        AskView()
                            .tabBarClearance()
                            .tabItem { Label("问答", systemImage: "bubble.left.and.bubble.right") }
                            .tag(1)
                        CareerView()
                            .tabBarClearance()
                            .tabItem { Label("星途", systemImage: "briefcase") }
                            .tag(2)
                        ProfileView()
                            .tabBarClearance()
                            .tabItem { Label("我的", systemImage: "person.crop.circle") }
                            .tag(3)
                    }
                }
            }
            .tint(PxToken.accent)
            .environmentObject(auth)
            .environmentObject(gate)
            .task { beginSessionIfReady() }
            .onChange(of: gate.privacyAccepted) { _, _ in beginSessionIfReady() }
            .onChange(of: gate.ageConfirmed) { _, _ in beginSessionIfReady() }
            .onReceive(NotificationCenter.default.publisher(for: .pxOpenLogin)) { _ in
                selectedTab = 3
            }
        }
    }

    private func beginSessionIfReady() {
        if gate.privacyAccepted && gate.ageConfirmed {
            auth.startSession()
        }
    }
}

/// 浮动底栏盖住页面底部时，把安全区补到栏的上沿。系统已经让出这块时不再加。
extension View {
    func tabBarClearance() -> some View {
        modifier(TabBarClearanceModifier())
    }
}

private struct TabBarClearanceKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    var tabBarClearance: CGFloat {
        get { self[TabBarClearanceKey.self] }
        set { self[TabBarClearanceKey.self] = newValue }
    }
}

extension View {
    /// 滚动内容在浮动底栏上方结束，最后一行不再被玻璃栏盖住。
    func clearsFloatingTabBar() -> some View {
        modifier(FloatingTabBarScrollMargin())
    }
}

private struct FloatingTabBarScrollMargin: ViewModifier {
    @Environment(\.tabBarClearance) private var clearance

    func body(content: Content) -> some View {
        content.padding(.bottom, clearance)
    }
}

private struct TabBarClearanceModifier: ViewModifier {
    @State private var extra: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.tabBarClearance, extra)
            .background {
                TabBarClearanceProbe(applied: extra) { next in
                    extra = next
                }
            }
    }
}

private struct TabBarClearanceProbe: UIViewRepresentable {
    var applied: CGFloat
    var onChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> TabBarClearanceView {
        let view = TabBarClearanceView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: TabBarClearanceView, context: Context) {
        uiView.applied = applied
        uiView.onChange = onChange
        uiView.resolve()
    }
}

private final class TabBarClearanceView: UIView {
    var applied: CGFloat = 0
    var onChange: ((CGFloat) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        resolve()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        resolve()
    }

    func resolve() {
        guard let window, window.bounds.height > 1 else { return }
        guard let chrome = Self.findChrome(in: window, window: window) else { return }
        let frame = chrome.convert(chrome.bounds, to: window)
        // 整屏容器不是底栏。只认贴在屏幕下沿、高度像一条栏的视图。
        guard frame.height > 24, frame.height < 140,
              frame.minY > window.bounds.height * 0.55,
              frame.maxY > window.bounds.height * 0.85 else { return }
        let overlap = (pageScrollBottom(in: window) ?? window.bounds.maxY) - frame.minY
        // 滚动视图铺到屏幕底，系统的 contentInset 不会把第一屏的最后一行抬出玻璃栏。
        // 实测 44pt 仍压住星途底部按钮，91pt 会把母舰分段控件截断，取中间值。
        let clearance: CGFloat = overlap > 24 ? 68 : applied
        report(clearance)
    }

    private func report(_ value: CGFloat) {
        let next = (value * 2).rounded() / 2
        guard abs(next - applied) > 0.5 else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, abs(next - self.applied) > 0.5 else { return }
            self.onChange?(next)
        }
    }

    private func pageScrollBottom(in window: UIWindow) -> CGFloat? {
        var page: UIView = self
        while let parent = page.superview, !(parent is UIWindow) {
            page = parent
            if page.bounds.height >= window.bounds.height - 2 { break }
        }
        var lowest: CGFloat?
        func walk(_ view: UIView) {
            if String(describing: type(of: view)).contains("TabBar") { return }
            if let scroll = view as? UIScrollView {
                let frame = scroll.convert(scroll.bounds, to: window)
                if frame.width > window.bounds.width * 0.65, frame.height > 180 {
                    lowest = max(lowest ?? 0, frame.maxY)
                }
            }
            for subview in view.subviews { walk(subview) }
        }
        walk(page)
        return lowest
    }

    /// 浮动底栏在 iOS 26 上常常包在一块更高的容器里。取贴底、够宽、高度像一条栏的那一层。
    private static func findChrome(in view: UIView, window: UIWindow) -> UIView? {
        var best: UIView?
        var bestTop = CGFloat.greatestFiniteMagnitude
        func consider(_ candidate: UIView) {
            guard !candidate.isHidden, candidate.alpha > 0.01 else { return }
            let frame = candidate.convert(candidate.bounds, to: window)
            guard frame.height > 24, frame.height < 140,
                  frame.width > window.bounds.width * 0.55,
                  frame.minY > window.bounds.height * 0.55,
                  frame.maxY > window.bounds.height * 0.85,
                  frame.minY < bestTop else { return }
            best = candidate
            bestTop = frame.minY
        }
        func walk(_ node: UIView) {
            let name = String(describing: type(of: node))
            if node is UITabBar || (name.contains("TabBar") && !name.contains("Controller")) {
                consider(node)
                for subview in node.subviews { consider(subview) }
            }
            for subview in node.subviews { walk(subview) }
        }
        walk(view)
        return best
    }
}
