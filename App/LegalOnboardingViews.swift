// MARK: - LegalOnboardingViews.swift
// 首次隐私门、身份引导、法律页、网关设置。
// 运营主体与小程序 LEGAL 常量相同；登录方式按 iOS 邮箱账号表述。
import SwiftUI

@MainActor
final class AppGate: ObservableObject {
    static let privacyKey = "looma_privacy_accepted"
    static let ageKey = "looma_age_confirmed"
    static let identityKey = "planetx_identity"

    @Published var privacyAccepted: Bool
    @Published var ageConfirmed: Bool
    @Published var identity: String

    init() {
        let store = UserDefaults.standard
        privacyAccepted = store.bool(forKey: Self.privacyKey)
        ageConfirmed = store.bool(forKey: Self.ageKey)
        identity = store.string(forKey: Self.identityKey) ?? ""
    }

    func acceptPrivacy() {
        UserDefaults.standard.set(true, forKey: Self.privacyKey)
        UserDefaults.standard.set(true, forKey: Self.ageKey)
        privacyAccepted = true
        ageConfirmed = true
    }

    func chooseIdentity(_ value: String) {
        UserDefaults.standard.set(value, forKey: Self.identityKey)
        identity = value
    }

    func clearLocalSessionFlags() {
        let store = UserDefaults.standard
        store.removeObject(forKey: Self.privacyKey)
        store.removeObject(forKey: Self.ageKey)
        store.removeObject(forKey: Self.identityKey)
        privacyAccepted = false
        ageConfirmed = false
        identity = ""
    }
}

enum LegalCopy {
    static let operatorName = "深伯乐（深圳）科技有限公司"
    static let contact = "privacy@szbolent.com.cn"
    static let icp = "粤ICP备2026134984号-1"
    static let address = "深圳市南山区西丽街道松坪山社区松坪街2号三星科健公司办公楼厂房C2025"
    static let retention = "账号存续期间处理；注销后对邮箱、姓名等予以匿名化，审计日志按法规留存不少于6个月。"

    static let summary = """
    运营主体：\(operatorName)
    联系方式：\(contact)
    ICP 备案号：\(icp)
    注册地址：\(address)
    保存期限：\(retention)
    处理目的：账号登录、求职简历解析与库内职位匹配、会员说明展示、AI 问答、人格测评。
    第三方：大模型默认本机或租户内推理。若启用云端模型将单独征得同意并告知。
    """

    static let privacy = """
    一、运营者
    本应用由「\(operatorName)」运营。联系邮箱 \(contact)。ICP 备案号：\(icp)。注册地址：\(address)。

    二、我们处理的信息
    1. 账号信息：你注册或登录时提供的邮箱与显示名。
    2. 求职材料：你主动粘贴或上传的简历、解析结果、匹配到的职位。
    3. 授权记录：你对求职处理、AI 问答、对话记忆等范围的同意与撤回。
    4. 设备与日志：保障安全与排障所需的基础运行日志。

    三、处理目的
    为完成求职匹配、人格测评与 AI 问答。使用本服务须年满 14 周岁。

    四、第三方与模型
    大模型默认在本机或租户内处理未脱敏简历。云端模型仅在你另行同意且运营方开启后使用。

    五、保存
    \(retention)
    默认不向境外提供个人信息。

    六、你的权利
    你可以在本页阅读政策、撤回单项授权，或注销账号。撤回不影响撤回前已经完成的处理。
    """

    static let terms = """
    一、服务说明
    PlanetX 提供求职工具与 AI 辅助。匹配结果仅供参考，不构成录用承诺。

    二、账号
    本版本通过邮箱登录。请勿冒用他人身份。

    三、付费
    本版本展示套餐说明，不开放应用内支付。价格以产品契约为准：支持者 ¥29 / 专业版 ¥99。

    四、联系与备案
    意见与投诉：\(contact)
    ICP 备案号：\(icp)
    © \(operatorName)
    """

    static let scopes: [(id: String, label: String)] = [
        ("jobseeker_core", "求职核心处理"),
        ("credit_query", "企业风险查询"),
        ("report_share", "匹配报告对外分享"),
        ("ask_rag", "AI 知识库问答"),
        ("navigator_memory", "对话记忆持久化"),
        ("profile_share", "分享人格分析结果"),
        ("mbti_analyze", "MBTI 性格测评"),
    ]
}

struct PrivacyGateView: View {
    @EnvironmentObject private var gate: AppGate
    @State private var privacyChecked = false
    @State private var ageChecked = false
    @State private var notice = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("PlanetX")
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(PxToken.textPrimary)
                    Text(LegalCopy.summary)
                        .font(.callout)
                        .foregroundStyle(PxToken.textSecondary)
                    Toggle("我已阅读并同意隐私政策", isOn: $privacyChecked)
                        .tint(PxToken.accent)
                    Toggle("我已满 14 周岁", isOn: $ageChecked)
                        .tint(PxToken.accent)
                    NavigationLink("阅读完整隐私政策") {
                        LegalView()
                    }
                    Button("同意并继续") { agree() }
                        .buttonStyle(.borderedProminent)
                        .tint(PxToken.accent)
                    if !notice.isEmpty {
                        Text(notice).font(.caption).foregroundStyle(PxToken.signal)
                    }
                }
                .padding()
            }
            .background(PxToken.bgCanvas)
            .navigationTitle("开始之前")
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    private func agree() {
        if !privacyChecked {
            notice = "请先阅读并同意隐私政策"
            return
        }
        if !ageChecked {
            notice = "未满 14 周岁暂不提供服务"
            return
        }
        gate.acceptPrivacy()
    }
}

struct OnboardingView: View {
    @EnvironmentObject private var gate: AppGate
    @EnvironmentObject private var auth: AuthStore
    @State private var saving = false
    @State private var notice = ""

    private let cards: [(id: String, emoji: String, title: String, desc: String, tag: String)] = [
        ("explorer", "🚀", "星际探索者", "正在寻找新的职业星球 · 渴望找到属于自己的轨道", "最多人选择"),
        ("captain", "👨‍✈️", "舰队舰长", "组建你的 3 人舰队 · 带领船员探索未知星域", "组队模式"),
        ("wanderer", "🌌", "星际漫游者", "不着急着陆 · 先在各个星球间随意漂流看看", "佛系模式"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("你现在更接近哪一种？")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PxToken.textPrimary)
                ForEach(cards, id: \.id) { card in
                    Button { Task { await choose(card.id) } } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(card.emoji)  \(card.title)")
                                .font(.headline)
                                .foregroundStyle(PxToken.textPrimary)
                            Text(card.desc)
                                .font(.caption)
                                .foregroundStyle(PxToken.textSecondary)
                            Text(card.tag)
                                .font(.caption2)
                                .foregroundStyle(PxToken.signal)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)
                }
                if !notice.isEmpty {
                    Text(notice).font(.caption).foregroundStyle(PxToken.textSecondary)
                }
            }
            .padding()
        }
        .background(PxToken.bgCanvas)
    }

    private func choose(_ identity: String) async {
        saving = true
        defer { saving = false }
        if auth.isLoggedIn {
            do {
                _ = try await APIClient().syncIdentity(identity)
            } catch {
                notice = "身份已记在本机。同步到账号没有成功，进入母舰后仍可继续。"
            }
        }
        gate.chooseIdentity(identity)
    }
}

struct LegalView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var granted: [String: Bool] = [:]
    @State private var busyScope = ""
    @State private var notice = ""
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var localTerminal = APIConfig.usesLocalTerminal

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(LegalCopy.privacy)
                    .font(.callout)
                    .foregroundStyle(PxToken.textSecondary)
                Text("用户协议")
                    .font(.headline)
                    .foregroundStyle(PxToken.textPrimary)
                Text(LegalCopy.terms)
                    .font(.callout)
                    .foregroundStyle(PxToken.textSecondary)
                Text("数据去向")
                    .font(.headline)
                    .foregroundStyle(PxToken.textPrimary)
                Text(destinationNote)
                    .font(.caption)
                    .foregroundStyle(PxToken.textSecondary)
                Toggle(isOn: $localTerminal) {
                    Text("本机 Looma")
                        .foregroundStyle(PxToken.textPrimary)
                }
                .tint(PxToken.accent)
                if !APIConfig.usesLocalTerminal && !APIConfig.isCloudVenue {
                    Button("改到云端会场") {
                        notice = commitDataDestination(APIConfig.productionOrigin, auth: auth)
                        localTerminal = false
                    }
                }
                Text("授权")
                    .font(.headline)
                    .foregroundStyle(PxToken.textPrimary)
                if auth.isLoggedIn {
                    ForEach(LegalCopy.scopes, id: \.id) { scope in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(scope.label).foregroundStyle(PxToken.textPrimary)
                                Text(granted[scope.id] == true ? "已授权" : "未授权")
                                    .font(.caption2)
                                    .foregroundStyle(PxToken.textSecondary)
                            }
                            Spacer()
                            if granted[scope.id] == true {
                                Button(busyScope == scope.id ? "撤回中" : "撤回") {
                                    Task { await revoke(scope.id) }
                                }
                                .disabled(busyScope == scope.id)
                            }
                        }
                    }
                } else {
                    Text("登录后可以在这里撤回单项授权。")
                        .font(.caption)
                        .foregroundStyle(PxToken.textSecondary)
                }
                Button("复制运营邮箱") {
                    UIPasteboard.general.string = LegalCopy.contact
                    notice = "邮箱已复制"
                }
                Text("注销即刻生效且不可恢复：邮箱、账号标识等信息将被删除或匿名化，简历等数据无法找回；审计日志按法规留存不少于6个月。")
                    .font(.caption)
                    .foregroundStyle(PxToken.textSecondary)
                Button(deleting ? "注销中" : "注销账号", role: .destructive) {
                    confirmDelete = true
                }
                .disabled(!auth.isLoggedIn || deleting)
                if !notice.isEmpty {
                    Text(notice).font(.caption).foregroundStyle(PxToken.signal)
                }
            }
            .padding()
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle("隐私与协议")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await reload() }
        .onChange(of: localTerminal) { _, useLocal in
            let next = useLocal ? APIConfig.localParityOrigin : APIConfig.productionOrigin
            let note = commitDataDestination(next, auth: auth)
            if !note.isEmpty { notice = note }
        }
        .alert("注销账号", isPresented: $confirmDelete) {
            Button("确认注销", role: .destructive) { Task { await deleteAccount() } }
            Button("取消", role: .cancel) {}
        } message: {
            Text("注销即刻生效且不可恢复。邮箱、账号标识等信息将被删除或匿名化，简历等数据无法找回。确定要注销吗？")
        }
    }

    private var destinationNote: String {
        let url = APIConfig.baseURL.absoluteString
        if APIConfig.usesLocalTerminal {
            return "简历、职位和问答发往本机 Looma \(url)，与 106 同一套实现。这台机器没有围坐会场。"
        }
        if APIConfig.isCloudVenue {
            return "请求与围坐页面都走 \(url)。换票也打向这台主机。"
        }
        return "当前是临时地址 \(url)。它不是云端会场，授权记录也不在会场那台主机上。"
    }

    private func reload() async {
        guard auth.isLoggedIn else { return }
        granted = (try? await APIClient().consentStatus()) ?? [:]
    }

    private func revoke(_ scope: String) async {
        busyScope = scope
        defer { busyScope = "" }
        do {
            try await APIClient().revokeConsent(scope)
            notice = "已撤回"
            await reload()
        } catch {
            notice = error.localizedDescription
        }
    }

    private func deleteAccount() async {
        deleting = true
        defer { deleting = false }
        do {
            try await APIClient().deleteAccount()
            auth.logout()
            notice = "账号已在服务端完成注销，本机登录态已清除，相关标识信息已匿名化处理。"
        } catch let error as APIClient.APIError where error.status == 401 {
            auth.logout()
            notice = "登录已失效，本机登录已清除。"
        } catch {
            notice = "注销失败，请稍后重试"
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var gateway = APIConfig.gatewayOverride ?? ""
    @State private var notice = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("当前请求地址")
                    .font(.caption)
                    .foregroundStyle(PxToken.textSecondary)
                Text(APIConfig.baseURL.absoluteString)
                    .font(.callout)
                    .foregroundStyle(PxToken.textPrimary)
                    .textSelection(.enabled)
                Text("本机 Looma 和云端会场在「隐私与协议」里切换。终端机联调可在此填写 :3333。临时地址会退出当前登录，并在隐私页标明它不是云端会场。编译进包的地址是 \(APIConfig.rawURL)。")
                    .font(.caption)
                    .foregroundStyle(PxToken.textSecondary)
                TextField("http://127.0.0.1:5200", text: $gateway)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(PxToken.textPrimary)
                Button("保存网关") { save() }
                    .buttonStyle(.borderedProminent)
                    .tint(PxToken.accent)
                Button("恢复编译地址") {
                    gateway = ""
                    notice = commitDataDestination(nil, auth: auth)
                    if notice.isEmpty { notice = "地址没有变化" }
                }
                if !notice.isEmpty {
                    Text(notice).font(.caption).foregroundStyle(PxToken.signal)
                }
            }
            .padding()
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle("设置")
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private func save() {
        let trimmed = gateway.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            notice = commitDataDestination(nil, auth: auth)
            if notice.isEmpty { notice = "地址没有变化" }
            return
        }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            notice = "请填写带 http 或 https 的完整地址"
            return
        }
        notice = commitDataDestination(trimmed, auth: auth)
        if notice.isEmpty { notice = "地址没有变化" }
    }
}

/// 隐私页和设置页共用。主机变了就取消旧请求；已登录则清掉令牌，避免把这台主机的票送到下一台。
@MainActor
func commitDataDestination(_ origin: String?, auth: AuthStore) -> String {
    guard APIConfig.applyGateway(origin) else { return "" }
    if auth.isLoggedIn {
        auth.logout()
        return "已切换数据去向，并退出本机登录。请用这台主机的账号再登录。"
    }
    return "下一请求将使用 \(APIConfig.baseURL.absoluteString)"
}
