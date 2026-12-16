// MARK: - HubView.swift
// 母舰：任务、舰队、人格档案。接口与小程序 pages/hub 相同。
import SwiftUI

struct HubView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var section = 0
    @State private var level = 1
    @State private var xp = 0
    @State private var xpToNext = 100
    @State private var identity = ""
    @State private var personalityName = ""
    @State private var personalityEmoji = ""
    @State private var personalityTagline = ""
    @State private var completed: Set<String> = []
    @State private var teamSize = 0
    @State private var spreadCount = 0
    @State private var fleetName = ""
    @State private var inviteCode = ""
    @State private var notice = ""
    @State private var profileLoading = false
    @State private var profileReady = false
    @State private var profileFailure: PxLoadFailure?
    @State private var actionFailure: PxLoadFailure?
    @State private var showQuiz = false
    @State private var pendingPersonality: PlanetPersonality?
    @State private var showJoin = false
    @State private var joinCode = ""
    @State private var busy = false

    private let api = APIClient()
    private let missions: [(id: String, icon: String, name: String, reward: String, xp: Int, requires: String)] = [
        ("personality", "🔮", "星际人格测试", "+50 XP · 解锁专属星球身份", 50, ""),
        ("team", "🤝", "组建3人舰队", "+80 XP · 解锁隐藏星图", 80, "personality"),
        ("match", "🎯", "首次星际匹配", "+40 XP · 获得匹配星图", 40, "team"),
        ("share", "📡", "发送星际信号", "+30 XP · 邀请好友获得额外能量", 30, "personality"),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    progress
                    hubEntries
                    Picker("母舰", selection: $section) {
                        Text("任务").tag(0)
                        Text("舰队").tag(1)
                        Text("档案").tag(2)
                    }
                    .pickerStyle(.segmented)
                    if let actionFailure {
                        StateView(failure: actionFailure, size: .inline) {
                            self.actionFailure = nil
                            Task { await load() }
                        }
                    }
                    if !notice.isEmpty {
                        Text(notice).font(.caption).foregroundStyle(PxToken.textSecondary)
                    }
                    if profileLoading && !profileReady {
                        StateSkeleton(variant: .list, rows: 4)
                    } else if let profileFailure, !profileReady {
                        StateView(failure: profileFailure, size: .section) {
                            Task { await load() }
                        }
                    } else {
                        if let profileFailure {
                            StateView(failure: profileFailure, size: .inline) {
                                Task { await load() }
                            }
                        }
                        if section == 0 { missionList }
                        if section == 1 { fleetPanel }
                        if section == 2 { archivePanel }
                    }
                }
                .padding()
            }
            .clearsFloatingTabBar()
            .background(PxToken.bgCanvas)
            .navigationTitle("母舰")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .task { await load() }
            .onChange(of: auth.isLoggedIn) { _, _ in Task { await load() } }
            .sheet(isPresented: $showQuiz, onDismiss: {
                let personality = pendingPersonality
                pendingPersonality = nil
                guard let personality else { return }
                Task { await finishPersonality(personality) }
            }) {
                PersonalityQuizSheet { personality in
                    pendingPersonality = personality
                }
            }
            .alert("加入舰队", isPresented: $showJoin) {
                TextField("邀请码", text: $joinCode)
                Button("加入") { Task { await join() } }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PlanetX").font(.title2.weight(.bold)).foregroundStyle(PxToken.textPrimary)
            Text(displayName).font(.headline).foregroundStyle(PxToken.textPrimary)
            Text(identityLabel).font(.caption).foregroundStyle(PxToken.textSecondary)
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Lv.\(level)  ·  \(xp) XP").font(.caption).foregroundStyle(PxToken.textPrimary)
            ProgressView(value: Double(min(xp, xpToNext)), total: Double(max(xpToNext, 1)))
                .tint(PxToken.signal)
        }
    }

    private var hubEntries: some View {
        VStack(spacing: 10) {
            NavigationLink {
                DomainGateView()
            } label: {
                hubEntry("🚪", "六域之门", "Navigator 带你穿过六域叙事，找寻你的 T 空间")
            }
            NavigationLink {
                ProfileArchiveView()
            } label: {
                hubEntry("🪪", "星际档案", "你的成长，第一观众是你自己")
            }
            NavigationLink {
                TrustArchiveView()
            } label: {
                hubEntry("🕸", "裂变网络", "你的树，每条边可核验")
            }
            Button { section = 1 } label: {
                hubEntry("🚀", "我的舰队", "创建或加入舰队，结识星际伙伴")
            }
            .buttonStyle(.plain)
            Button {
                if let match = missions.first(where: { $0.id == "match" }) {
                    Task { await tap(match) }
                }
            } label: {
                hubEntry("💫", "星域匹配", "按人格互补，1:1 匹配你的星际搭档")
            }
            .buttonStyle(.plain)
        }
    }

    private func hubEntry(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Text(icon).font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                Text(detail).font(.caption).foregroundStyle(PxToken.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(PxToken.textSecondary)
        }
        .padding(14)
        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
    }

    private var missionList: some View {
        VStack(spacing: 10) {
            ForEach(missions, id: \.id) { mission in
                Button { Task { await tap(mission) } } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Text(mission.icon).font(.title2)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(mission.name).font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                            Text(mission.reward).font(.caption).foregroundStyle(PxToken.textSecondary)
                        }
                        Spacer()
                        Text(status(mission)).font(.caption2).foregroundStyle(PxToken.signal)
                    }
                    .padding(14)
                    .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }
        }
    }

    private var fleetPanel: some View {
        Group {
            if auth.isLoggedIn {
                VStack(alignment: .leading, spacing: 12) {
                    Text(fleetName.isEmpty ? "尚未组建舰队" : fleetName)
                        .font(.headline).foregroundStyle(PxToken.textPrimary)
                    Text(fleetName.isEmpty ? "完成人格测试后可以创建舰队，或用邀请码加入。" : "成员 \(teamSize)/3")
                        .font(.caption).foregroundStyle(PxToken.textSecondary)
                    if profileLoading && inviteCode.isEmpty {
                        StateSkeleton(variant: .field)
                    } else if !inviteCode.isEmpty {
                        Text(verbatim: "邀请码 \(inviteCode)").font(.body.monospaced()).foregroundStyle(PxToken.signal)
                    }
                    HStack {
                        Button("创建舰队") { Task { await createFleet() } }
                        Button("加入舰队") { showJoin = true }
                    }
                    .buttonStyle(.bordered)
                    .tint(PxToken.accent)
                    .disabled(busy)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
            } else {
                StateView(type: .noPermission, variant: .unauth, size: .section)
            }
        }
    }

    private var archivePanel: some View {
        Group {
            if auth.isLoggedIn && personalityName.isEmpty && profileReady {
                StateView(type: .empty, variant: .first, size: .section) {
                    showQuiz = true
                }
            } else {
                archiveCard
            }
        }
    }

    private var archiveCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(personalityEmoji.isEmpty ? "🌌" : personalityEmoji).font(.largeTitle)
            Text(personalityName.isEmpty ? "未测试" : personalityName)
                .font(.headline).foregroundStyle(PxToken.textPrimary)
            Text(personalityTagline.isEmpty ? "完成人格测试获取你的星际身份" : personalityTagline)
                .font(.caption).foregroundStyle(PxToken.textSecondary)
            Text(verbatim: "完成任务 \(completed.count) · 舰队 \(teamSize) · 信号 \(spreadCount) · 能量 \(xp)")
                .font(.caption2).foregroundStyle(PxToken.textTertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
    }

    private var displayName: String {
        let name = auth.user?.name ?? ""
        return name.isEmpty ? "探索者" : name
    }

    private var identityLabel: String {
        switch identity {
        case "explorer": return "星际探索者 · 求职模式"
        case "captain": return "舰队舰长 · 组队模式"
        case "wanderer": return "星际漫游者 · 探索模式"
        default: return auth.isLoggedIn ? planetxTierName(auth.user?.tier ?? "free") : "登录后和微信小程序是同一个母舰档案"
        }
    }

    private func status(_ mission: (id: String, icon: String, name: String, reward: String, xp: Int, requires: String)) -> String {
        if completed.contains(mission.id) { return "已完成" }
        if !mission.requires.isEmpty && !completed.contains(mission.requires) { return "未解锁" }
        return "待完成"
    }

    private func load() async {
        guard auth.isLoggedIn else {
            level = 1; xp = 0; xpToNext = 100; identity = ""
            personalityName = ""; personalityEmoji = ""; personalityTagline = ""
            completed = []; teamSize = 0; spreadCount = 0; fleetName = ""; inviteCode = ""
            profileLoading = false
            profileReady = false
            profileFailure = nil
            return
        }
        if !profileReady { profileLoading = true }
        do {
            let profile = try await api.gameProfile()
            level = int(profile["level"]) ?? 1
            xp = int(profile["xp"]) ?? 0
            xpToNext = int(profile["xp_to_next"]) ?? 100
            identity = profile["identity"] as? String ?? ""
            personalityName = profile["personality_type"] as? String ?? ""
            // 按显示名查本地表。鸿蒙把 personality_detail 存成「标语 | 描述」，
            // iOS 旧档案存的是 JSON，两边格式不同，不能靠反解认人。
            if let known = PlanetQuiz.find(name: personalityName) {
                personalityEmoji = known.emoji
                personalityTagline = known.tagline
            }
            completed = Set((profile["missions_completed"] as? [Any])?.compactMap { $0 as? String } ?? [])
            teamSize = int(profile["team_size"]) ?? 0
            spreadCount = int(profile["spread_count"]) ?? 0
            if let fleet = profile["fleet"] as? [String: Any] {
                fleetName = fleet["name"] as? String ?? ""
                inviteCode = fleet["invite_code"] as? String ?? ""
            } else {
                fleetName = ""; inviteCode = ""
            }
            profileFailure = nil
            profileReady = true
        } catch {
            profileFailure = .classify(error)
        }
        profileLoading = false
    }

    private func tap(_ mission: (id: String, icon: String, name: String, reward: String, xp: Int, requires: String)) async {
        notice = ""
        actionFailure = nil
        guard auth.isLoggedIn else {
            NotificationCenter.default.post(name: .pxOpenLogin, object: nil)
            return
        }
        if completed.contains(mission.id) { notice = "已完成"; return }
        if !mission.requires.isEmpty && !completed.contains(mission.requires) {
            notice = "需先完成前置任务"
            return
        }
        switch mission.id {
        case "personality":
            showQuiz = true
        case "team":
            section = 1
        case "match":
            await runMatch(xp: mission.xp)
        case "share":
            await share(xp: mission.xp)
        default:
            break
        }
    }

    private func finishPersonality(_ personality: PlanetPersonality) async {
        busy = true
        defer { busy = false }
        let detail = (try? JSONSerialization.data(withJSONObject: [
            "name": personality.name, "emoji": personality.emoji, "tagline": personality.tagline,
        ])) .flatMap { String(data: $0, encoding: .utf8) } ?? ""
        do {
            _ = try await api.syncPersonality(name: personality.name, detail: detail)
            let result = try await api.completeMission(id: "personality", xp: 50)
            apply(result)
            personalityName = personality.name
            personalityEmoji = personality.emoji
            personalityTagline = personality.tagline
            completed.insert("personality")
            notice = "你被认证为「\(personality.name)」"
            section = 2
        } catch {
            actionFailure = .classify(error)
        }
    }

    private func createFleet() async {
        busy = true
        defer { busy = false }
        do {
            let fleet = try await api.createFleet(name: "星际舰队")
            fleetName = fleet["name"] as? String ?? "星际舰队"
            inviteCode = fleet["invite_code"] as? String ?? ""
            teamSize = int(fleet["team_size"]) ?? 1
            notice = "舰队创建成功"
            await load()
        } catch {
            actionFailure = .classify(error)
        }
    }

    private func join() async {
        let code = joinCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await api.joinFleet(code: code)
            notice = "已加入舰队"
            await load()
        } catch {
            actionFailure = .classify(error)
        }
    }

    private func runMatch(xp: Int) async {
        busy = true
        defer { busy = false }
        do {
            let match = try await api.fleetMatch()
            let partner = (match["match"] as? [String: Any])?["personality_type"] as? String
                ?? match["personality_type"] as? String
                ?? "船员"
            let result = try await api.completeMission(id: "match", xp: xp)
            apply(result)
            completed.insert("match")
            notice = "匹配到 \(partner)"
        } catch {
            actionFailure = .classify(error)
        }
    }

    private func share(xp: Int) async {
        guard !personalityName.isEmpty else { notice = "请先完成人格测试"; return }
        busy = true
        defer { busy = false }
        UIPasteboard.general.string = PlanetQuiz.shareText(name: personalityName, tagline: personalityTagline)
        do {
            let result = try await api.completeMission(id: "share", xp: xp)
            apply(result)
            completed.insert("share")
            notice = "信号文案已复制"
        } catch {
            actionFailure = .classify(error)
        }
    }

    private func apply(_ result: [String: Any]) {
        if let total = int(result["total_xp"]) { xp = total }
        if let next = int(result["level"]) { level = next }
    }

    private func int(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue ?? value as? Int
    }
}

private struct PersonalityQuizSheet: View {
    let onFinish: (PlanetPersonality) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var counts: [String: Int] = [:]
    @State private var result: PlanetPersonality?
    @State private var didFinish = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Group {
                if let result {
                    resultBody(result)
                } else {
                    questionBody
                }
            }
            .background(PxToken.bgCanvas)
            .navigationTitle(result == nil ? "星际人格测试" : "星际人格")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(result == nil ? "关闭" : "完成") { dismiss() }
                }
            }
        }
    }

    private var questionBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: "\(step + 1) / \(PlanetQuiz.questions.count)")
                .font(.caption).foregroundStyle(PxToken.textTertiary)
            Text(PlanetQuiz.questions[step].prompt)
                .font(.title3.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
            ForEach(PlanetQuiz.questions[step].options, id: \.text) { option in
                Button(option.text) { choose(option.trait) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(PxToken.bgElevated, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(PxToken.textPrimary)
            }
            Spacer()
        }
        .padding()
    }

    private func resultBody(_ personality: PlanetPersonality) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(personality.emoji).font(.system(size: 56))
                Text(personality.name)
                    .font(.title.weight(.bold)).foregroundStyle(PxToken.textPrimary)
                Text(personality.tagline)
                    .font(.body).foregroundStyle(PxToken.textSecondary)
                    .multilineTextAlignment(.center)
                ViewThatFits(in: .horizontal) {
                    traitRow(personality.traits, axis: .horizontal)
                    traitRow(personality.traits, axis: .vertical)
                }
                Text(personality.desc)
                    .font(.body).foregroundStyle(PxToken.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(copied ? "已复制分享文案" : "复制分享文案") {
                    UIPasteboard.general.string = PlanetQuiz.shareText(
                        name: personality.name, tagline: personality.tagline)
                    copied = true
                }
                .buttonStyle(.borderedProminent)
                .tint(PxToken.signal)
                .foregroundStyle(PxToken.signalOn)
                Button("完成") { dismiss() }
                    .foregroundStyle(PxToken.textSecondary)
            }
            .padding()
        }
    }

    private func traitRow(_ traits: [String], axis: Axis) -> some View {
        let row = ForEach(traits, id: \.self) { trait in
            Text(trait)
                .font(.caption)
                .foregroundStyle(PxToken.signal)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(PxToken.signalSubtle, in: Capsule())
        }
        return Group {
            if axis == .horizontal {
                HStack(spacing: 8) { row }
            } else {
                VStack(spacing: 8) { row }
            }
        }
    }

    private func choose(_ trait: String) {
        guard result == nil else { return }
        counts[trait, default: 0] += 1
        if step + 1 >= PlanetQuiz.questions.count {
            let personality = PlanetQuiz.compute(counts)
            result = personality
            guard !didFinish else { return }
            didFinish = true
            onFinish(personality)
        } else {
            step += 1
        }
    }
}

struct PlanetPersonality {
    let name: String
    let emoji: String
    let tagline: String
    let desc: String
    let traits: [String]
}

private enum PlanetQuiz {
    struct Option { let text: String; let trait: String }
    struct Question { let prompt: String; let options: [Option] }

    static let questions: [Question] = [
        Question(prompt: "周末的下午，你最想做什么？", options: [
            Option(text: "约朋友去新开的咖啡店打卡", trait: "social"),
            Option(text: "一个人在家看剧/打游戏", trait: "introvert"),
            Option(text: "去报名学一个新技能", trait: "growth"),
            Option(text: "随便逛逛，走到哪算哪", trait: "wanderer"),
        ]),
        Question(prompt: "面对一个全新的任务，你的第一反应是？", options: [
            Option(text: "先做个计划再开始", trait: "planner"),
            Option(text: "直接上手，边做边调整", trait: "action"),
            Option(text: "先问问做过的人的经验", trait: "social"),
            Option(text: "先想清楚这个任务值不值得做", trait: "thinker"),
        ]),
        Question(prompt: "工作中让你最不爽的是什么？", options: [
            Option(text: "重复无聊的任务", trait: "creative"),
            Option(text: "不被理解/不被认可", trait: "social"),
            Option(text: "没有成长空间", trait: "growth"),
            Option(text: "996没自己的生活", trait: "balance"),
        ]),
        Question(prompt: "如果加入一个团队项目，你希望扮演什么角色？", options: [
            Option(text: "出主意的那个人", trait: "creative"),
            Option(text: "把大家组织起来的人", trait: "leader"),
            Option(text: "把细节做完美的人", trait: "perfectionist"),
            Option(text: "谁需要帮忙就去帮谁", trait: "supporter"),
        ]),
        Question(prompt: "朋友心情不好找你倾诉，你通常会？", options: [
            Option(text: "认真听完，给具体建议", trait: "thinker"),
            Option(text: "一起吐槽，情绪共鸣最重要", trait: "social"),
            Option(text: "拉TA出去散心转换心情", trait: "action"),
            Option(text: "分享一首诗或一首歌", trait: "creative"),
        ]),
        Question(prompt: "看到朋友圈都在刷某个热点，你会？", options: [
            Option(text: "马上加入讨论", trait: "social"),
            Option(text: "先自己查资料搞清楚再发言", trait: "thinker"),
            Option(text: "有点烦，划过去不看", trait: "introvert"),
            Option(text: "做成一个梗图发出去", trait: "creative"),
        ]),
        Question(prompt: "最近一次让你感到我太牛了是因为？", options: [
            Option(text: "解决了一个棘手的技术问题", trait: "thinker"),
            Option(text: "帮一个朋友度过了难关", trait: "supporter"),
            Option(text: "完成了一件拖延很久的事", trait: "action"),
            Option(text: "创造了一个让自己满意的作品", trait: "creative"),
        ]),
        Question(prompt: "你对内卷的态度是？", options: [
            Option(text: "不卷不行，但想卷得聪明一点", trait: "planner"),
            Option(text: "找到自己的节奏，不跟别人比", trait: "balance"),
            Option(text: "换条赛道，不挤同一个独木桥", trait: "creative"),
            Option(text: "找到志同道合的人一起对抗", trait: "social"),
        ]),
    ]

    /// 与鸿蒙 personalityBank.buildShareText 同一句、同一 emoji。
    static func shareText(name: String, tagline: String) -> String {
        "🪐 我的星际人格是「\(name)」！\n\"\(tagline)\"\n\n👉 测测你的是什么星球身份？"
    }

    /// 后端 `personality_type` 存的是显示名，不是 creative_social 这种键。
    static func find(name: String) -> PlanetPersonality? {
        personalities.values.first { $0.name == name }
    }

    static func compute(_ counts: [String: Int]) -> PlanetPersonality {
        let top = counts.sorted { $0.value > $1.value }.prefix(2).map(\.key)
        let key = top.joined(separator: "_")
        if let hit = personalities[key] { return hit }
        if let first = top.first, let fallback = fallbacks[first] { return fallback }
        return personalities["creative_social"]!
    }

    private static let personalities: [String: PlanetPersonality] = [
        "creative_social": PlanetPersonality(
            name: "星云艺术家", emoji: "🎨", tagline: "创造力 + 感染力 = 你的超能力",
            desc: "你天生会讲故事。在团队里你是灵感的源头，你的想法总能点燃别人的热情。适合创意、内容、品牌向的工作。",
            traits: ["创造力爆表", "社交引力", "直觉驱动"]),
        "creative_thinker": PlanetPersonality(
            name: "黑洞程序员", emoji: "💻", tagline: "思维深度穿透事件视界",
            desc: "你对世界的理解超越表面。安静、深邃、逻辑严密。适合技术、研发、数据分析向的工作。",
            traits: ["深度思考", "逻辑严谨", "独立作战"]),
        "social_action": PlanetPersonality(
            name: "超新星领航员", emoji: "⭐", tagline: "你的能量可以点亮整个星系",
            desc: "你是人群中的太阳。行动力+社交力让你成为天然的Leader。适合管理、销售、创业向的工作。",
            traits: ["天然领袖", "行动力MAX", "感染力强"]),
        "social_supporter": PlanetPersonality(
            name: "双星星系守护者", emoji: "🌓", tagline: "你的存在就是别人的安全感",
            desc: "你是团队的粘合剂。善解人意、温暖可靠。适合HR、客服、教育、心理咨询向的工作。",
            traits: ["共情力强", "可靠后盾", "温暖磁场"]),
        "growth_balance": PlanetPersonality(
            name: "脉冲星修行者", emoji: "✨", tagline: "持续进化，但从不透支自己",
            desc: "你追求成长但不盲从。节奏感是你最强的武器。适合需要持续深耕的专业领域。",
            traits: ["长期主义", "自我节奏", "持续进化"]),
        "wanderer_balance": PlanetPersonality(
            name: "暗物质漫游者", emoji: "🌌", tagline: "你的自由就是你的引力",
            desc: "你不急着定义自己。在探索中你会找到属于自己的独特轨道。适合自由职业、跨界领域。",
            traits: ["自由灵魂", "跨界思维", "不被定义"]),
    ]

    private static let fallbacks: [String: PlanetPersonality] = [
        "creative": personalities["creative_social"]!,
        "social": personalities["social_action"]!,
        "thinker": personalities["creative_thinker"]!,
        "action": personalities["social_action"]!,
        "growth": personalities["growth_balance"]!,
        "wanderer": personalities["wanderer_balance"]!,
    ]
}

#Preview { HubView().environmentObject(AuthStore()) }
