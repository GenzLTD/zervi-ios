// MARK: - ProfileView.swift
// 我的：邮箱登录外壳 + 与小程序相同的静态人民币档。本版本不开放付费。
import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var auth: AuthStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let user = auth.user {
                        AccountHero(user: user)
                        VStack(spacing: 0) {
                            NavigationLink {
                                MembershipView()
                            } label: {
                                menuRow(icon: "⭐", title: "升级会员", badge: planetxTierName(user.tier))
                            }
                            .buttonStyle(.plain)
                            Divider().background(Color.white.opacity(0.08))
                            menuRow(icon: "✉️", title: "登录方式", badge: "邮箱")
                        }
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal)
                        Text("合伙人")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                        VStack(spacing: 0) {
                            NavigationLink {
                                PartnerDashboardView()
                            } label: {
                                menuRow(icon: "🤝", title: "我发布的职位")
                            }
                            .buttonStyle(.plain)
                        }
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal)
                        LogoutButton { auth.logout() }
                    } else {
                        LoginCard()
                    }
                    OperatorFooter()
                }
                .padding(.vertical, 16)
            }
            .background(Color.planetNight)
            .navigationTitle("我的")
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    private func menuRow(icon: String, title: String, badge: String? = nil) -> some View {
        HStack {
            Text(icon)
            Text(title).foregroundStyle(.white)
            Spacer()
            if let badge {
                Text(badge).font(.caption).foregroundStyle(Color.planetLime)
            }
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.white.opacity(0.4))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

/// 合伙人看板。GET /v1/job-posts；免费档 403 时沿用付费关闭说明。发布仍不开放。
struct PartnerDashboardView: View {
    private enum Phase {
        case loading
        case ready
        case needSupporter
        case failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var posts: [PartnerJobPost] = []
    @State private var summary = ""
    private let api = APIClient()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("我发布的职位")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                content
            }
            .padding()
        }
        .background(Color.planetNight)
        .navigationTitle("合伙人")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await reload() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            ProgressView().tint(Color.planetLime)
        case .needSupporter:
            Text("发布、修改和下架需要支持者版。本版本暂未开放付费。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 8) {
                Text("看板").font(.headline).foregroundStyle(.white)
                Text("开通支持者版之后，这里列出你发布的职位。候选人从某一条职位进入。")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            Button("暂未开放付费") {}
                .buttonStyle(.borderedProminent)
                .tint(Color.white.opacity(0.2))
                .foregroundStyle(Color.white.opacity(0.5))
                .disabled(true)
            NavigationLink {
                MembershipView()
            } label: {
                Text("会员说明")
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(Color.planetLime)
            }
        case .failed(let message):
            Text(verbatim: message)
                .font(.caption)
                .foregroundStyle(.orange)
        case .ready:
            Text(verbatim: summary)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
            if posts.isEmpty {
                Text("还没有发布的职位。")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(posts) { post in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: post.title)
                            .font(.headline)
                            .foregroundStyle(.white)
                        if !post.company.isEmpty {
                            Text(verbatim: post.company)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        if !post.statusLabel.isEmpty {
                            Text(post.statusLabel)
                                .font(.caption2)
                                .foregroundStyle(Color.planetLime)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            Text("发布、修改和下架这一版先不开放。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
        }
    }

    private func reload() async {
        phase = .loading
        do {
            let result = try await api.listMyJobPosts()
            posts = result.posts.compactMap(PartnerJobPost.init(raw:))
            if let limit = result.limit {
                summary = "已发布 \(result.count) 条，上限 \(limit)"
            } else {
                summary = "已发布 \(result.count) 条"
            }
            phase = .ready
        } catch let error as APIClient.APIError where error.status == 403 && error.code == "forbidden" {
            posts = []
            summary = ""
            phase = .needSupporter
        } catch {
            posts = []
            phase = .failed(error.localizedDescription)
        }
    }
}

private struct PartnerJobPost: Identifiable {
    let id: String
    let title: String
    let company: String
    let statusLabel: String

    init?(raw: [String: Any]) {
        guard let id = raw["id"] as? String, !id.isEmpty else { return nil }
        self.id = id
        let title = (raw["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.title = title.isEmpty ? "未命名职位" : title
        company = (raw["company"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch raw["status"] as? String {
        case "active": statusLabel = "展示中"
        case "closed": statusLabel = "已下架"
        case "draft": statusLabel = "草稿"
        default: statusLabel = ""
        }
    }
}

private struct AccountHero: View {
    let user: AuthUser

    var body: some View {
        HStack(spacing: 14) {
            Text("🧑‍🚀").font(.largeTitle)
            VStack(alignment: .leading, spacing: 4) {
                Text(user.name.isEmpty ? "探索者" : user.name)
                    .font(.headline).foregroundStyle(.white)
                Text(planetxTierName(user.tier))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.planetLime.opacity(0.18), in: Capsule())
                    .foregroundStyle(Color.planetLime)
                Text(user.email.isEmpty ? "邮箱未绑定" : user.email)
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            Spacer()
        }
        .padding(18)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

private struct LogoutButton: View {
    let action: () -> Void
    var body: some View {
        Button(role: .destructive, action: action) {
            Text("退出登录")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(.horizontal)
    }
}

private struct LoginCard: View {
    @EnvironmentObject var auth: AuthStore
    @State private var isRegisterMode = false
    @State private var email = ""
    @State private var password = ""
    @State private var name = ""

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("PlanetX").font(.title2.weight(.bold)).foregroundStyle(Color.planetLime)
                Text(isRegisterMode ? "创建账号" : "邮箱登录")
                    .font(.title3.weight(.semibold)).foregroundStyle(.white)
                Text("这一处是 App 的登录外壳。微信小程序用微信登录，进的是同一个 looma 账号。")
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            Picker("", selection: $isRegisterMode) {
                Text("登录").tag(false)
                Text("注册").tag(true)
            }
            .pickerStyle(.segmented)
            VStack(spacing: 12) {
                if isRegisterMode {
                    field("昵称（可留空）", text: $name)
                }
                field("邮箱", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                field("密码（注册时至少 8 位）", text: $password, secure: true)
            }
            if let err = auth.errorMessage {
                Text(err).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
            }
            Button {
                Task {
                    if isRegisterMode {
                        await auth.register(email: email, password: password, name: name)
                    } else {
                        await auth.login(email: email, password: password)
                    }
                }
            } label: {
                HStack {
                    if auth.isBusy { ProgressView().tint(Color.planetNight) }
                    Text(isRegisterMode ? "注册并登录" : "邮箱登录").fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color.planetLime, in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(Color.planetNight)
            }
            .disabled(auth.isBusy)
        }
        .padding(20)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private func field(_ placeholder: String, text: Binding<String>, secure: Bool = false) -> some View {
        Group {
            if secure { SecureField(placeholder, text: text) }
            else { TextField(placeholder, text: text) }
        }
        .font(.subheadline)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .foregroundStyle(.white)
    }
}

struct MembershipView: View {
    @EnvironmentObject private var auth: AuthStore

    private var plans: [MembershipPlan] {
        let current = tierRank(auth.user?.tier ?? "free")
        return APIClient.cnDisplayPlans.map { item in
            let rank = tierRank(item.tier)
            let isCurrent = item.tier == (auth.user?.tier ?? "free")
            let button: String
            if isCurrent {
                button = "当前版本"
            } else if rank <= current {
                button = "已拥有更高版本"
            } else {
                button = "暂未开放付费"
            }
            return MembershipPlan(
                tier: item.tier,
                name: item.name,
                priceText: item.price > 0 ? "¥\(item.price)/月" : "免费",
                features: item.features,
                buttonTitle: button
            )
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: "当前：\(planetxTierName(auth.user?.tier ?? "free"))")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                ForEach(plans) { plan in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(plan.name).font(.headline).foregroundStyle(.white)
                            if plan.tier == (auth.user?.tier ?? "free") {
                                Text("当前").font(.caption2).foregroundStyle(Color.planetNight)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.planetLime, in: Capsule())
                            }
                        }
                        Text(plan.priceText).font(.title3.weight(.semibold)).foregroundStyle(Color.planetLime)
                        ForEach(plan.features, id: \.self) { feature in
                            Text(verbatim: "✓ \(feature)").font(.caption).foregroundStyle(.white.opacity(0.75))
                        }
                        Button(plan.buttonTitle) {}
                            .buttonStyle(.borderedProminent)
                            .tint(Color.white.opacity(0.2))
                            .foregroundStyle(Color.white.opacity(0.5))
                            .disabled(true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                }
                Text("本版本不开放付费。名称和价格与小程序静态人民币档相同（¥0 / ¥29 / ¥99），不请求 /v1/payment/plans?region=CN。")
                    .font(.caption2).foregroundStyle(.white.opacity(0.55))
            }
            .padding()
        }
        .background(Color.planetNight)
        .navigationTitle("升级会员")
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private func tierRank(_ tier: String) -> Int {
        switch tier {
        case "supporter": return 1
        case "pro": return 2
        case "enterprise": return 3
        default: return 0
        }
    }
}

private struct OperatorFooter: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("深伯乐（深圳）科技有限公司")
            Text("privacy@szbolent.com.cn")
            Text("粤ICP备2026134984号-1")
            Text("深圳市南山区西丽街道松坪山社区松坪街2号三星科健公司办公楼厂房C2025")
        }
        .font(.caption2)
        .foregroundStyle(.white.opacity(0.45))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }
}

private struct MembershipPlan: Identifiable {
    let tier: String
    let name: String
    let priceText: String
    let features: [String]
    let buttonTitle: String
    var id: String { tier }
}
