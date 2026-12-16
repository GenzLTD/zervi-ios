// MARK: - ProfileView.swift
// 我的：邮箱登录外壳 + 与小程序相同的静态人民币档。本版本不开放付费。
import SwiftUI
import WebKit

struct ProfileView: View {
    @EnvironmentObject var auth: AuthStore
    @State private var resumeCount: Int?
    private let api = APIClient()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let user = auth.user {
                        AccountHero(user: user)
                        if let resumeCount {
                            Text("简历 \(resumeCount)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(PxToken.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 20)
                        }
                        VStack(spacing: 0) {
                            NavigationLink {
                                MembershipView()
                            } label: {
                                menuRow(icon: "⭐", title: "升级会员", badge: planetxTierName(user.tier))
                            }
                            .buttonStyle(.plain)
                            Divider().background(PxToken.borderSubtle)
                            NavigationLink {
                                CircleVenueView()
                            } label: {
                                menuRow(icon: "🪑", title: "围坐会场")
                            }
                            .buttonStyle(.plain)
                            Divider().background(PxToken.borderSubtle)
                            menuRow(icon: "✉️", title: "登录方式", badge: "邮箱")
                        }
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal)
                        Text("合伙人")
                            .font(.caption)
                            .foregroundStyle(PxToken.textTertiary)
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
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal)
                        LogoutButton { auth.logout() }
                    } else {
                        LoginCard()
                    }
                    VStack(spacing: 0) {
                        NavigationLink {
                            LegalView()
                        } label: {
                            menuRow(icon: "🛡️", title: "隐私与协议")
                        }
                        .buttonStyle(.plain)
                        Divider().background(PxToken.borderSubtle)
                        NavigationLink {
                            SettingsView()
                        } label: {
                            menuRow(icon: "⚙️", title: "设置")
                        }
                        .buttonStyle(.plain)
                    }
                    .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)
                    OperatorFooter()
                }
                .padding(.vertical, 16)
            }
            .clearsFloatingTabBar()
            .background(PxToken.bgCanvas)
            .navigationTitle("我的")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .task(id: auth.user?.email) { await loadResumeCount() }
        }
    }

    private func loadResumeCount() async {
        guard auth.isLoggedIn else {
            resumeCount = nil
            return
        }
        resumeCount = try? await api.myResumeTotal()
    }

    private func menuRow(icon: String, title: String, badge: String? = nil) -> some View {
        HStack {
            Text(icon)
            Text(title).foregroundStyle(PxToken.textPrimary)
            Spacer()
            if let badge {
                Text(badge).font(.caption).foregroundStyle(PxToken.signal)
            }
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(PxToken.textTertiary)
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
        case failed(PxLoadFailure)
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
                    .foregroundStyle(PxToken.textPrimary)
                content
            }
            .padding()
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle("合伙人")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await reload() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            StateSkeleton(variant: .list, rows: 3)
        case .needSupporter:
            StateView(type: .notOpen, variant: .pay, size: .section)
        case .failed(let failure):
            StateView(failure: failure, size: .section) {
                Task { await reload() }
            }
        case .ready:
            Text(verbatim: summary)
                .font(.caption)
                .foregroundStyle(PxToken.textSecondary)
            if posts.isEmpty {
                StateView(
                    type: .empty,
                    variant: .first,
                    size: .section,
                    titleOverride: "这里还空着",
                    descOverride: "还没有你发布的职位。这一版也不能发布。"
                )
            } else {
                ForEach(posts) { post in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: post.title)
                            .font(.headline)
                            .foregroundStyle(PxToken.textPrimary)
                        if !post.company.isEmpty {
                            Text(verbatim: post.company)
                                .font(.caption)
                                .foregroundStyle(PxToken.textSecondary)
                        }
                        if !post.statusLabel.isEmpty {
                            Text(post.statusLabel)
                                .font(.caption2)
                                .foregroundStyle(PxToken.signal)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
                }
                StateView(type: .notOpen, variant: .module, size: .inline)
            }
        }
    }

    private func reload() async {
        if posts.isEmpty { phase = .loading }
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
            phase = .failed(.classify(error))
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
                    .font(.headline).foregroundStyle(PxToken.textPrimary)
                Text(planetxTierName(user.tier))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(PxToken.signalSubtle, in: Capsule())
                    .foregroundStyle(PxToken.signal)
                Text(user.email.isEmpty ? "邮箱未绑定" : user.email)
                    .font(.caption).foregroundStyle(PxToken.textSecondary)
            }
            Spacer()
        }
        .padding(18)
        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 16))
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
                .foregroundStyle(PxToken.statusDanger)
                .background(PxToken.statusDangerSubtle, in: RoundedRectangle(cornerRadius: 12))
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
                Text("PlanetX").font(.title2.weight(.bold)).foregroundStyle(PxToken.textPrimary)
                Text(isRegisterMode ? "创建账号" : "邮箱登录")
                    .font(.title3.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                Text("这一处是 App 的登录外壳。微信小程序用微信登录，进的是同一个 looma 账号。")
                    .font(.caption).foregroundStyle(PxToken.textSecondary)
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
            if let failure = auth.authFailure {
                StateView(failure: failure, size: .inline) {
                    Task {
                        if isRegisterMode {
                            await auth.register(email: email, password: password, name: name)
                        } else {
                            await auth.login(email: email, password: password)
                        }
                    }
                }
            } else if let err = auth.errorMessage {
                Text(err)
                    .font(.system(size: PxType.bodySm))
                    .foregroundStyle(PxToken.textSecondary)
                    .multilineTextAlignment(.center)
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
                    if auth.isBusy { ProgressView().tint(PxToken.accentOn) }
                    Text(isRegisterMode ? "注册并登录" : "邮箱登录").fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(PxToken.accent, in: RoundedRectangle(cornerRadius: PxRadius.md))
                .foregroundStyle(PxToken.accentOn)
            }
            .disabled(auth.isBusy)
        }
        .padding(20)
        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 16))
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
        .background(PxToken.borderSubtle, in: RoundedRectangle(cornerRadius: 10))
        .foregroundStyle(PxToken.textPrimary)
    }
}

struct MembershipView: View {
    @EnvironmentObject private var auth: AuthStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: "当前：\(planetxTierName(auth.user?.tier ?? "free"))")
                    .font(.subheadline).foregroundStyle(PxToken.textSecondary)
                StateView(type: .notOpen, variant: .pay, size: .page) {
                    dismiss()
                }
            }
            .padding()
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle("升级会员")
        .toolbarColorScheme(.dark, for: .navigationBar)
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
        .foregroundStyle(PxToken.textTertiary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }
}

/// 登录后换会场票，在网页里入场。票写入页面的 sessionStorage，不出现在网址里。
struct CircleVenueView: View {
    @State private var token: String?
    @State private var failure: String?
    private let api = APIClient()

    var body: some View {
        Group {
            if let token, let url = circlePageURL {
                CircleWebView(url: url, token: token)
            } else if let failure {
                ContentUnavailableView("还进不了会场", systemImage: "person.crop.circle.badge.exclamationmark", description: Text(failure))
            } else {
                ProgressView("正在换入场票…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PxToken.bgCanvas)
        .navigationTitle("围坐会场")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            guard token == nil, failure == nil else { return }
            do {
                token = try await api.circleEntryToken()
            } catch {
                failure = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private var circlePageURL: URL? {
        let root = APIConfig.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: root + "/circle/")
    }
}

private struct CircleWebView: UIViewRepresentable {
    let url: URL
    let token: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let source = "sessionStorage.setItem('gfcc_circle_token', '\(token)');"
        config.userContentController.addUserScript(
            WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        let web = WKWebView(frame: .zero, configuration: config)
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

