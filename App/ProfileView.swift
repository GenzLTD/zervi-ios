// MARK: - ProfileView.swift
// 我的：邮箱登录外壳 + 同一套会员档位。付款弹窗是 App Store，不下单。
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
                        LogoutButton { auth.logout() }
                    } else {
                        LoginCard()
                    }
                }
                .padding(.vertical, 16)
            }
            .background(Color.planetNight)
            .navigationTitle("我的")
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    private func menuRow(icon: String, title: String, badge: String) -> some View {
        HStack {
            Text(icon)
            Text(title).foregroundStyle(.white)
            Spacer()
            Text(badge).font(.caption).foregroundStyle(Color.planetLime)
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.white.opacity(0.4))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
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
    @State private var plans: [MembershipPlan] = []
    @State private var loading = true
    @State private var errorText = ""
    @State private var storePlan: MembershipPlan?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("当前：\(planetxTierName(auth.user?.tier ?? "free"))")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                if loading {
                    ProgressView().tint(Color.planetLime)
                }
                if !errorText.isEmpty {
                    Text(errorText).font(.caption).foregroundStyle(.orange)
                }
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
                            Text("✓ \(feature)").font(.caption).foregroundStyle(.white.opacity(0.75))
                        }
                        Button(buttonTitle(plan)) { storePlan = plan }
                            .buttonStyle(.borderedProminent)
                            .tint(plan.canBuy ? Color.planetLime : Color.white.opacity(0.2))
                            .foregroundStyle(plan.canBuy ? Color.planetNight : Color.white.opacity(0.5))
                            .disabled(!plan.canBuy)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                }
                Text("付款弹窗是 App Store。套餐名单和小程序 GET /v1/payment/plans 是同一份。内购商品还没接通，这里不会扣款。")
                    .font(.caption2).foregroundStyle(.white.opacity(0.55))
            }
            .padding()
        }
        .background(Color.planetNight)
        .navigationTitle("升级会员")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
        .sheet(item: $storePlan) { plan in
            VStack(alignment: .leading, spacing: 16) {
                Text("App Store 购买").font(.title2.weight(.bold))
                Text("\(plan.name) · \(plan.priceText)")
                    .font(.headline).foregroundStyle(Color.planetLime)
                Text("这一单留给 App Store 内购。商品还没在 App Store Connect 建好，确认不会向苹果发起扣款，会员档位也不会在这里改掉。")
                    .font(.body)
                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.planetNight)
            .foregroundStyle(.white)
            .presentationDetents([.medium])
        }
    }

    private func buttonTitle(_ plan: MembershipPlan) -> String {
        if plan.tier == (auth.user?.tier ?? "free") { return "当前版本" }
        if !plan.canBuy { return "已拥有或不可购买" }
        return "App Store 购买"
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let payload = try await APIClient().paymentPlans()
            let raw = payload["plans"] as? [[String: Any]] ?? []
            let current = tierRank(auth.user?.tier ?? "free")
            plans = raw.map { item in
                let tier = item["tier"] as? String ?? ""
                let price = (item["price_monthly"] as? NSNumber)?.doubleValue ?? 0
                let features = (item["features"] as? [Any])?.compactMap { $0 as? String } ?? []
                let rank = tierRank(tier)
                return MembershipPlan(
                    tier: tier,
                    name: item["name"] as? String ?? planetxTierName(tier),
                    priceText: price > 0 ? "¥\(Int(price))/月" : "免费",
                    features: features,
                    canBuy: rank > current && tier != "free" && tier != "enterprise"
                )
            }
        } catch {
            errorText = error.localizedDescription
        }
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

private struct MembershipPlan: Identifiable {
    let tier: String
    let name: String
    let priceText: String
    let features: [String]
    let canBuy: Bool
    var id: String { tier }
}
