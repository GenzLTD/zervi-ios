// MARK: - WorkbenchView.swift
// 工作台：TalentOS 风格 —— 深蓝 Hero + 功能卡片网格 + 后端状态
import SwiftUI

struct WorkbenchView: View {
    @State private var status = ""
    @State private var probing = false
    private let api = APIClient()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    hero
                    featureGrid
                    backendCard
                }
                .padding(.bottom, 32)
            }
            .clearsFloatingTabBar()
            .background(Color(.systemGroupedBackground))
            .navigationTitle("")
            .navigationBarHidden(true)
        }
    }

    // ── Hero：深海军蓝头部，SaaS 叙事 ──
    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("用 AI Agent 求职")
                .font(.system(.title2, design: .rounded).weight(.bold))
                .foregroundStyle(.white)
            Text("从简历到 Offer")
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .foregroundStyle(LinearGradient(colors: [.white, .indigoSoft],
                                                startPoint: .leading, endPoint: .trailing))
            Text("上传简历、匹配岗位、模拟面试——\n把最耗心力的求职环节交给一个懂你的助理。")
                .font(.subheadline)
                .foregroundStyle(Color(red: 0xcb/255, green: 0xd5/255, blue: 0xe1/255))
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background(
            LinearGradient(colors: [.navyDark, .brandBlue.opacity(0.55)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        )
    }

    // ── 功能卡片：2×2 网格 ──
    private var featureGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("核心功能")
                .font(.headline)
                .foregroundStyle(.inkBlue)
                .padding(.horizontal)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                featureCard(icon: "doc.text.fill", title: "简历工坊",
                            desc: "AI 解析与优化", tint: .brandBlue)
                featureCard(icon: "target", title: "岗位匹配",
                            desc: "精准命中，不海投", tint: .brandCyan)
                featureCard(icon: "bubble.left.and.text.bubble.right.fill",
                            title: "模拟面试", desc: "JD 定制演练", tint: .indigo)
                featureCard(icon: "tray.full.fill", title: "投递管理",
                            desc: "进度一处掌握", tint: .teal)
            }
            .padding(.horizontal)
        }
    }

    private func featureCard(icon: String, title: String, desc: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(LinearGradient(colors: [tint, tint.opacity(0.75)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 10))
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.inkBlue)
            Text(desc)
                .font(.caption)
                .foregroundStyle(.bodyGray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.iceBlue, in: RoundedRectangle(cornerRadius: 14))
    }

    // ── 后端状态卡（原探测页瘦身而来）──
    private var backendCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("本地后端", systemImage: "server.rack")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.inkBlue)
                Spacer()
                Text(APIConfig.isLocal ? "DEV" : "PROD")
                    .font(.caption2.weight(.bold).monospaced())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(APIConfig.isLocal ? Color.orange.opacity(0.15) : Color.green.opacity(0.15),
                                in: Capsule())
                    .foregroundStyle(APIConfig.isLocal ? .orange : .green)
            }

            Text(APIConfig.baseURL.absoluteString)
                .font(.caption.monospaced())
                .foregroundStyle(.bodyGray)

            Button {
                probing = true
                Task { @MainActor in
                    status = await api.health()
                    probing = false
                }
            } label: {
                HStack {
                    if probing { ProgressView().tint(.white) }
                    Text(probing ? "探测中…" : "检查连通性")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(.white)
            }
            .background(LinearGradient(colors: [.brandBlue, .brandCyan],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 10))

            if !status.isEmpty {
                Text(status)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.bodyGray)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.white, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }
}

#Preview { WorkbenchView() }
