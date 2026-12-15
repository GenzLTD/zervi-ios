// MARK: - ZerviApp.swift
import SwiftUI

@main
struct ZerviApp: App {
    /// 全 App 共用的登录态（token 从钥匙串恢复，冷启动用 /v1/auth/profile 校验）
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
                            .tabItem { Label("母舰", systemImage: "airplane") }
                            .tag(0)
                        AskView()
                            .tabItem { Label("问答", systemImage: "bubble.left.and.bubble.right") }
                            .tag(1)
                        CareerView()
                            .tabItem { Label("星途", systemImage: "briefcase") }
                            .tag(2)
                        ProfileView()
                            .tabItem { Label("我的", systemImage: "person.crop.circle") }
                            .tag(3)
                    }
                }
            }
            .tint(PxToken.accent)
            .environmentObject(auth)
            .environmentObject(gate)
            .onReceive(NotificationCenter.default.publisher(for: .pxOpenLogin)) { _ in
                selectedTab = 3
            }
        }
    }
}
