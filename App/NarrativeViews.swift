// MARK: - NarrativeViews.swift
// 六域之门、Act1 走读、星际档案、信任档案、定价。
// 接口与小程序 domain-gate / narrative-domain / portrait / trust / pricing 相同。
import SwiftUI

struct NarrativeGate: Identifiable, Hashable {
    let key: String
    let icon: String
    let emotion: String
    var id: String { key }

    static let all: [NarrativeGate] = [
        .init(key: "职业域", icon: "💼", emotion: "焦虑 → 希望"),
        .init(key: "身份域", icon: "🪪", emotion: "回顾 → 重构"),
        .init(key: "诗域", icon: "📜", emotion: "孤独 → 共鸣"),
        .init(key: "信任域", icon: "⚖️", emotion: "怀疑 → 确认"),
        .init(key: "自我域", icon: "🪞", emotion: "困惑 → 认知"),
        .init(key: "迷雾域", icon: "🌫️", emotion: "迷失 → 探索"),
    ]
}

struct DomainGateView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("六扇门，六段叙事")
                    .font(.subheadline)
                    .foregroundStyle(PxToken.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(NarrativeGate.all) { gate in
                    NavigationLink {
                        NarrativeDomainView(gate: gate)
                    } label: {
                        HStack(spacing: 12) {
                            Text(gate.icon).font(.title2)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(gate.key).font(.headline).foregroundStyle(PxToken.textPrimary)
                                Text(gate.emotion).font(.caption).foregroundStyle(PxToken.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(PxToken.textSecondary)
                        }
                        .padding(14)
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle("六域之门")
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

struct NarrativeDomainView: View {
    @EnvironmentObject private var auth: AuthStore
    let gate: NarrativeGate

    @State private var phase = "loading"
    @State private var sessionId = ""
    @State private var stepLabel = ""
    @State private var bodyText = ""
    @State private var navigatorLine = ""
    @State private var choices: [(index: Int, label: String)] = []
    @State private var canContinue = false
    @State private var choiceLabel = ""
    @State private var imprintName = ""
    @State private var campaign = ""
    @State private var advancing = false
    @State private var startedAt = Date()
    @State private var failure: String?

    private let api = APIClient()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(gate.icon)  \(gate.key)")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PxToken.textPrimary)
                content
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle(gate.key)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await enter() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case "need_login":
            Text("这段叙事要记在你的账号上。请先到「我的」登录。")
                .foregroundStyle(PxToken.textSecondary)
            Button("去登录") {
                NotificationCenter.default.post(name: .pxOpenLogin, object: nil)
            }
            .buttonStyle(.borderedProminent)
            .tint(PxToken.accent)
        case "error":
            Text(failure ?? "叙事没有走通，再试一次。")
                .foregroundStyle(PxToken.textSecondary)
            Button("重试") { Task { await enter() } }
                .buttonStyle(.borderedProminent)
                .tint(PxToken.accent)
        case "walk":
            if !stepLabel.isEmpty {
                Text(stepLabel).font(.caption).foregroundStyle(PxToken.signal)
            }
            Text(bodyText).foregroundStyle(PxToken.textPrimary)
            if !navigatorLine.isEmpty {
                Text(navigatorLine).font(.callout).foregroundStyle(PxToken.textSecondary)
            }
            ForEach(choices, id: \.index) { choice in
                Button(choice.label) { Task { await choose(choice.index) } }
                    .buttonStyle(.bordered)
                    .tint(PxToken.accent)
                    .disabled(advancing)
            }
            if canContinue {
                Button(advancing ? "继续中…" : "继续") { Task { await advance() } }
                    .buttonStyle(.borderedProminent)
                    .tint(PxToken.accent)
                    .disabled(advancing)
            }
        case "done":
            Text(bodyText).foregroundStyle(PxToken.textPrimary)
            if gate.key == "诗域" {
                Text(shareText)
                    .font(.callout)
                    .foregroundStyle(PxToken.textSecondary)
                    .textSelection(.enabled)
                ShareLink(item: shareText) {
                    Label("分享诗签", systemImage: "square.and.arrow.up")
                }
            }
            if let exit = exitDestination {
                NavigationLink(exit.label) { exit.destination }
                    .buttonStyle(.borderedProminent)
                    .tint(PxToken.accent)
            } else if gate.key == "迷雾域" {
                Text("但迷雾没有出口").font(.caption).foregroundStyle(PxToken.textSecondary)
            }
            Button("再走一次") { Task { await enter() } }
                .buttonStyle(.bordered)
                .tint(PxToken.accent)
        default:
            ProgressView("正在进入\(gate.key)")
                .tint(PxToken.signal)
        }
    }

    private var shareText: String {
        var lines = ["📜 诗签 · PlanetX", "", "「\(choiceLabel)」", ""]
        if !imprintName.isEmpty { lines.append("印记 · \(imprintName)"); lines.append("") }
        lines.append("—— 找寻你的 T 空间")
        if !campaign.isEmpty { lines.append("邀请码 \(campaign)") }
        return lines.joined(separator: "\n")
    }

    private var exitDestination: (label: String, destination: AnyView)? {
        switch gate.key {
        case "身份域", "自我域":
            return ("前往画像档案", AnyView(ProfileArchiveView()))
        case "信任域":
            return ("前往信任档案", AnyView(TrustArchiveView()))
        case "职业域":
            return ("查看升级会员", AnyView(PricingView()))
        default:
            return nil
        }
    }

    private func enter() async {
        guard auth.isLoggedIn else {
            phase = "need_login"
            return
        }
        phase = "loading"
        failure = nil
        startedAt = Date()
        choiceLabel = ""
        imprintName = ""
        campaign = ""
        do {
            let id = try await api.narrativeStart(domain: gate.key)
            guard !id.isEmpty else { throw APIClient.APIError(status: 0, code: "empty", message: "没有会话", requiredScope: nil) }
            sessionId = id
            let state = try await api.act1Init(sessionId: id, domain: gate.key)
            _ = state["has_cross_domain"] as? Bool
            await advance()
        } catch {
            failure = error.localizedDescription
            phase = "error"
        }
    }

    private func advance() async {
        guard !advancing else { return }
        advancing = true
        defer { advancing = false }
        do {
            let result = try await api.act1Advance(sessionId: sessionId)
            if (result["completed"] as? Bool) == true {
                await finish(result["narrative"] as? String ?? result["desc"] as? String ?? "")
                return
            }
            applyWalk(result)
            phase = "walk"
        } catch {
            failure = error.localizedDescription
            phase = "error"
        }
    }

    private func choose(_ index: Int) async {
        guard !advancing else { return }
        advancing = true
        if let chosen = choices.first(where: { $0.index == index }) {
            choiceLabel = chosen.label
        }
        Task {
            try? await api.narrativeEvent(sessionId: sessionId, type: "choice_made", domain: gate.key, choice: String(index))
        }
        do {
            let result = try await api.act1Choice(sessionId: sessionId, index: index)
            if let consequence = result["consequence"] as? String, !consequence.isEmpty {
                bodyText = consequence
                choices = []
                canContinue = true
                imprintName = result["imprint_name"] as? String ?? imprintName
                advancing = false
                phase = "walk"
                return
            }
            advancing = false
            await advance()
        } catch {
            advancing = false
            failure = error.localizedDescription
            phase = "error"
        }
    }

    private func finish(_ last: String) async {
        let seconds = Int(Date().timeIntervalSince(startedAt))
        try? await api.narrativeEnd(sessionId: sessionId, durationSeconds: max(seconds, 0))
        bodyText = last
        if gate.key == "诗域" {
            campaign = (try? await api.referralCampaignCode()) ?? ""
        }
        phase = "done"
        advancing = false
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let value = raw as? Int { return value }
        if let value = raw as? NSNumber { return value.intValue }
        if let value = raw as? String { return Int(value) }
        return nil
    }

    private func applyWalk(_ result: [String: Any]) {
        stepLabel = result["label"] as? String ?? ""
        bodyText = (result["narrative"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? result["desc"] as? String
            ?? ""
        navigatorLine = result["navigator_line"] as? String ?? ""
        imprintName = result["imprint_name"] as? String ?? imprintName
        let raw = result["choices"] as? [[String: Any]] ?? []
        choices = raw.compactMap { item in
            let index = Self.intValue(item["index"])
            let label = item["label"] as? String ?? ""
            guard let index, !label.isEmpty else { return nil }
            return (index, label)
        }
        canContinue = choices.isEmpty
    }
}

struct ProfileArchiveView: View {
    @State private var rows: [(id: String, title: String, summary: String, when: String)] = []
    @State private var manifesto = ""
    @State private var valueTags: Set<String> = []
    @State private var interestTags: Set<String> = []
    @State private var recordKind = "project_record"
    @State private var recordTitle = ""
    @State private var recordSummary = ""
    @State private var loading = true
    @State private var saving = false
    @State private var failure: String?
    @State private var notice = ""

    private let api = APIClient()
    private let kindLabel = [
        "identity_snapshot": "人格快照",
        "project_record": "项目经历",
        "check_in": "本周记录",
        "career_decision": "职业决策",
        "resume_ingest": "简历沉淀",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("个人宣言")
                    .font(.headline)
                    .foregroundStyle(PxToken.textPrimary)
                TextEditor(text: $manifesto)
                    .frame(minHeight: 90)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(PxToken.textPrimary)
                tagBlock("价值观", TagLibrary.values, selected: $valueTags)
                tagBlock("兴趣", TagLibrary.interests, selected: $interestTags)
                Button(saving ? "保存中…" : "保存这一版的我") { Task { await saveSnapshot() } }
                    .buttonStyle(.borderedProminent)
                    .tint(PxToken.accent)
                    .disabled(saving)
                Text("记一笔")
                    .font(.headline)
                    .foregroundStyle(PxToken.textPrimary)
                Picker("类型", selection: $recordKind) {
                    Text("项目经历").tag("project_record")
                    Text("本周记录").tag("check_in")
                    Text("职业决策").tag("career_decision")
                }
                TextField("标题", text: $recordTitle)
                    .textFieldStyle(.roundedBorder)
                TextField("摘要", text: $recordSummary)
                    .textFieldStyle(.roundedBorder)
                Button("记入档案") { Task { await saveRecord() } }
                    .buttonStyle(.bordered)
                    .tint(PxToken.accent)
                    .disabled(saving)
                Text("成长记录")
                    .font(.headline)
                    .foregroundStyle(PxToken.textPrimary)
                if loading {
                    ProgressView("读取成长记录")
                } else if let failure {
                    Text(failure).foregroundStyle(PxToken.textSecondary)
                } else if rows.isEmpty {
                    Text("还没有成长记录。").foregroundStyle(PxToken.textSecondary)
                } else {
                    ForEach(rows, id: \.id) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.title).font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                            if !row.summary.isEmpty {
                                Text(row.summary).font(.caption).foregroundStyle(PxToken.textSecondary)
                            }
                            if !row.when.isEmpty {
                                Text(row.when).font(.caption2).foregroundStyle(PxToken.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                if !notice.isEmpty {
                    Text(notice).font(.caption).foregroundStyle(PxToken.signal)
                }
            }
            .padding()
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle("星际档案")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
    }

    private func tagBlock(_ title: String, _ tags: [PortraitTag], selected: Binding<Set<String>>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(tags) { tag in
                    let on = selected.wrappedValue.contains(tag.id)
                    Button(tag.label) {
                        if on { selected.wrappedValue.remove(tag.id) }
                        else { selected.wrappedValue.insert(tag.id) }
                    }
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(on ? PxToken.accent : PxToken.bgInset, in: Capsule())
                    .foregroundStyle(on ? PxToken.accentOn : PxToken.textSecondary)
                }
            }
        }
    }

    private func load() async {
        loading = true
        do {
            let items = try await api.timelineEvents()
            rows = items.enumerated().map { offset, event in
                let kind = event["event_kind"] as? String ?? ""
                let title = event["title"] as? String ?? kindLabel[kind] ?? kind
                let summary = event["summary"] as? String ?? ""
                let when = String((event["occurred_at"] as? String ?? "").prefix(10))
                let id = event["id"] as? String ?? "\(offset)"
                return (id, title, summary, when)
            }
            if let snap = try await api.timelineEvents(limit: 1, kind: "identity_snapshot").first,
               let payload = snap["payload"] as? [String: Any] {
                manifesto = payload["manifesto"] as? String ?? manifesto
                valueTags = selectedIds(payload["value_tags"], catalog: TagLibrary.values)
                interestTags = selectedIds(payload["interest_tags"], catalog: TagLibrary.interests)
            }
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
        loading = false
    }

    private func selectedIds(_ raw: Any?, catalog: [PortraitTag]) -> Set<String> {
        let values = (raw as? [Any])?.compactMap { $0 as? String } ?? []
        var selected = Set<String>()
        for value in values {
            if let tag = catalog.first(where: { $0.id == value || $0.label == value }) {
                selected.insert(tag.id)
            }
        }
        return selected
    }

    private func saveSnapshot() async {
        let text = manifesto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            notice = "先写一句个人宣言"
            return
        }
        saving = true
        defer { saving = false }
        do {
            try await api.createTimelineEvent(
                kind: "identity_snapshot",
                title: "人格快照",
                summary: String(text.prefix(80)),
                payload: [
                    "manifesto": text,
                    "value_tags": Array(valueTags),
                    "interest_tags": Array(interestTags),
                ]
            )
            notice = "快照已保存"
            await load()
        } catch {
            notice = error.localizedDescription
        }
    }

    private func saveRecord() async {
        let title = recordTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            notice = "先写个标题"
            return
        }
        saving = true
        defer { saving = false }
        do {
            try await api.createTimelineEvent(
                kind: recordKind,
                title: title,
                summary: recordSummary.trimmingCharacters(in: .whitespacesAndNewlines),
                payload: ["source": "portrait"]
            )
            recordTitle = ""
            recordSummary = ""
            notice = "已记入档案"
            await load()
        } catch {
            notice = error.localizedDescription
        }
    }
}

struct TrustArchiveView: View {
    @State private var rows: [(id: String, claim: String, statement: String, status: String)] = []
    @State private var loading = true
    @State private var failure: String?

    private let api = APIClient()

    var body: some View {
        Group {
            if loading {
                ProgressView("读取信任档案")
            } else if let failure {
                Text(failure).foregroundStyle(PxToken.textSecondary)
            } else if rows.isEmpty {
                Text("还没有可核验的声明。").foregroundStyle(PxToken.textSecondary)
            } else {
                List(rows, id: \.id) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.claim).font(.headline)
                        Text(row.statement).font(.caption).foregroundStyle(PxToken.textSecondary)
                        Text(row.status).font(.caption2).foregroundStyle(PxToken.signal)
                    }
                }
            }
        }
        .background(PxToken.bgCanvas)
        .navigationTitle("裂变网络")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
    }

    private func load() async {
        loading = true
        do {
            let items = try await api.trustAttestations()
            rows = items.enumerated().map { offset, item in
                let id = item["attestation_id"] as? String ?? "\(offset)"
                let claim = item["claim_type"] as? String ?? "声明"
                let statement = item["claim_statement"] as? String ?? "—"
                let status = item["verification_status"] as? String ?? "未验证"
                return (id, claim, statement, status)
            }
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
        loading = false
    }
}

struct PricingView: View {
    var body: some View {
        List(APIClient.cnDisplayPlans, id: \.tier) { plan in
            VStack(alignment: .leading, spacing: 6) {
                Text(plan.name).font(.headline)
                Text(plan.price == 0 ? "免费" : "¥\(plan.price)/月")
                    .font(.subheadline)
                    .foregroundStyle(PxToken.signal)
                ForEach(plan.features, id: \.self) { feature in
                    Text(feature).font(.caption).foregroundStyle(PxToken.textSecondary)
                }
            }
            .padding(.vertical, 4)
        }
        .navigationTitle("升级会员")
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
