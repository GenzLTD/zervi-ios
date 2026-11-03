// MARK: - JobsView.swift
// 岗位匹配：职位库浏览 + AI 简历-岗位匹配
// 后端：GET /v1/jobs/list · POST /v1/jobs/match
import SwiftUI

struct JobsView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var needLogin = false
    @State private var needConsent = false
    @State private var jobs: [[String: Any]] = []
    @State private var loadingJobs = false
    @State private var jobsFailure: PxLoadFailure?

    @State private var resumeText = ""
    @State private var matches: [[String: Any]] = []
    @State private var matching = false
    @State private var matchFailure: PxLoadFailure?
    @State private var creditCards: [String: CreditSnapshot] = [:]
    @State private var creditBusy = ""
    @State private var creditError = ""
    @State private var creditErrorCompany = ""
    @State private var needCreditConsent = false
    @State private var pendingCreditCompany = ""

    private let api = APIClient()
    /// 本地开发示例简历（可一键填入，方便快速试匹配）
    private let demoResume = """
    张三，28岁，浙江大学计算机本科。
    3年 Rust 后端经验，熟悉 Axum/Tokio/PostgreSQL，
    曾负责支付网关核心链路开发与性能优化。
    期望：高级后端工程师，base 杭州。
    """

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    matchSection
                    jobsSection
                }
                .padding(.vertical)
            }
            .background(PxToken.bgCanvas)
            .navigationTitle("岗位匹配")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .task { await loadJobs() }
            .alert("请先登录", isPresented: $needLogin) {
                Button("好", role: .cancel) {}
            } message: {
                Text("岗位匹配要记在你的账号上。请先到「我的」登录。")
            }
            .alert(APIClient.jobseekerConsentTitle, isPresented: $needConsent) {
                Button("同意") { Task { await agreeConsent() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text(APIClient.jobseekerConsentBody)
            }
            .alert(APIClient.creditConsentTitle, isPresented: $needCreditConsent) {
                Button("同意") { Task { await agreeCreditConsent() } }
                Button("取消", role: .cancel) { pendingCreditCompany = "" }
            } message: {
                Text(APIClient.creditConsentBody)
            }
        }
    }

    // ── AI 匹配区 ──
    private var matchSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI 岗位匹配", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PxToken.textPrimary)

            TextEditor(text: $resumeText)
                .font(.callout)
                .frame(minHeight: 110)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(PxToken.bgInset, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(PxToken.textPrimary)
                .overlay(alignment: .topTrailing) {
                    Button("填入示例") { resumeText = demoResume }
                        .font(.caption2.weight(.semibold))
                        .padding(8)
                        .foregroundStyle(PxToken.accent)
                }

            Button {
                runMatch()
            } label: {
                Text("计算匹配")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .foregroundStyle(PxToken.accentOn)
            }
            .background(PxToken.accent, in: RoundedRectangle(cornerRadius: PxRadius.md))
            .disabled(matching || resumeText.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
            .opacity(matching ? 0.7 : 1)

            if matching {
                StateSkeleton(variant: .card)
            }
            if let matchFailure {
                StateView(failure: matchFailure, size: .section) { runMatch() }
            }

            if !matches.isEmpty {
                ForEach(Array(matches.enumerated()), id: \.offset) { _, m in
                    matchCard(m)
                }
            }
        }
        .padding(16)
        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: PxRadius.lg))
        .padding(.horizontal)
    }

    /// 匹配结果来自库内职位（job_id / title / score）；其余键仍通用渲染
    private func matchCard(_ m: [String: Any]) -> some View {
        let title = (m["title"] as? String)
            ?? (m["job_title"] as? String)
            ?? (m["position"] as? String)
            ?? "匹配结果"
        let score = Self.displayScore(m)
        let rest = m.filter {
            !["title", "job_title", "position", "score", "match_score",
              "scores", "description", "jd_snapshot"].contains($0.key)
        }

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                Spacer()
                if let score {
                    Text(verbatim: "\(Int((score * (score <= 1 ? 100 : 1)).rounded())) 分")
                        .font(.caption.weight(.bold).monospaced())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(PxToken.signalSubtle, in: Capsule())
                        .foregroundStyle(PxToken.signal)
                }
            }
            ForEach(rest.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                if let s = value as? String, !s.isEmpty, key != "company" {
                    HStack(alignment: .top, spacing: 8) {
                        Text(key).font(.caption2.weight(.semibold)).foregroundStyle(PxToken.textTertiary)
                            .frame(width: 64, alignment: .leading)
                        Text(s).font(.caption).foregroundStyle(PxToken.textSecondary)
                    }
                }
            }
            if let company = m["company"] as? String, !company.isEmpty {
                creditBlock(company)
            }
        }
        .padding(12)
        .background(PxToken.bgElevated, in: RoundedRectangle(cornerRadius: 12))
    }

    // ── 职位库 ──
    private var jobsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("职位库", systemImage: "briefcase.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PxToken.textPrimary)
                Spacer()
                Button { Task { await loadJobs() } } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundStyle(PxToken.accent)
                }
            }
            .padding(.horizontal)

            if loadingJobs && jobs.isEmpty {
                StateSkeleton(variant: .list, rows: 4).padding(.horizontal)
            } else if let jobsFailure, jobs.isEmpty {
                StateView(failure: jobsFailure, size: .section) {
                    Task { await loadJobs() }
                }
                .padding(.horizontal)
            } else if jobs.isEmpty {
                StateView(
                    type: .empty,
                    variant: .first,
                    size: .section,
                    titleOverride: "职位库还空着",
                    descOverride: "还没有可浏览的职位。"
                )
                .padding(.horizontal)
            } else {
                if let jobsFailure {
                    StateView(failure: jobsFailure, size: .inline) {
                        Task { await loadJobs() }
                    }
                    .padding(.horizontal)
                }
                ForEach(Array(jobs.enumerated()), id: \.offset) { _, j in jobCard(j) }
            }
        }
    }

    private func jobCard(_ j: [String: Any]) -> some View {
        let title = j["title"] as? String ?? "未命名职位"
        let company = j["company"] as? String ?? ""
        let location = j["location"] as? String ?? ""
        let salary = (j["salary_range"] as? String) ?? (j["salary"] as? String) ?? ""
        let desc = (j["description"] as? String) ?? (j["desc"] as? String) ?? ""
        let tags = j["tags"] as? [String] ?? []

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(PxToken.textPrimary)
                Spacer()
                if !salary.isEmpty {
                    Text(salary).font(.caption.weight(.semibold).monospaced())
                        .foregroundStyle(PxToken.signal)
                }
            }
            HStack(spacing: 6) {
                if !company.isEmpty {
                    Label(company, systemImage: "building.2").font(.caption).foregroundStyle(PxToken.textSecondary)
                }
                if !location.isEmpty {
                    Label(location, systemImage: "mappin").font(.caption).foregroundStyle(PxToken.textSecondary)
                }
            }
            if !desc.isEmpty {
                Text(desc).font(.caption).foregroundStyle(PxToken.textSecondary).lineLimit(2)
            }
            if !tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Text(tag).font(.caption2)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(PxToken.accentSubtle, in: Capsule())
                            .foregroundStyle(PxToken.textPrimary)
                    }
                }
            }
            if !company.isEmpty {
                creditBlock(company)
            }
        }
        .padding(14)
        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal)
    }

    // MARK: - 动作

    private func loadJobs() async {
        if jobs.isEmpty { loadingJobs = true }
        jobsFailure = nil
        do { jobs = try await api.listJobs() }
        catch { jobsFailure = .classify(error) }
        loadingJobs = false
    }

    private func runMatch() {
        Task { @MainActor in
            switch await api.gateJobseeker(isLoggedIn: auth.isLoggedIn) {
            case .proceed:
                await performMatch()
            case .needLogin:
                needLogin = true
            case .needConsent:
                needConsent = true
            case .failed(let error):
                matchFailure = .classify(error)
            }
        }
    }

    @ViewBuilder
    private func creditBlock(_ company: String) -> some View {
        Button {
            Task { await checkCredit(company) }
        } label: {
            Text(creditBusy == company ? "查询中" : (creditCards[company] == nil ? "查企业信用" : "已查信用"))
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(creditCards[company] == nil ? PxToken.textSecondary : PxToken.accentOn)
                .background(
                    creditCards[company] == nil ? PxToken.bgInset : PxToken.accent,
                    in: Capsule()
                )
        }
        .disabled(creditBusy == company)
        if creditErrorCompany == company, !creditError.isEmpty {
            Text(creditError).font(.caption2).foregroundStyle(PxToken.textSecondary)
        }
        if let card = creditCards[company] {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(card.reportType.isEmpty ? "企业信用" : card.reportType)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(PxToken.textPrimary)
                    Text(card.sourceLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(PxToken.accent, in: Capsule())
                        .foregroundStyle(PxToken.accentOn)
                    if !card.riskLevel.isEmpty {
                        Text(card.riskLevel).font(.caption2.weight(.bold)).foregroundStyle(PxToken.signal)
                    }
                }
                creditLine("法定代表人", card.legalPerson)
                creditLine("注册资本", card.capital)
                creditLine("成立日期", card.established)
                creditLine("登记状态", card.status)
                creditLine("行业", card.industry)
                if !card.riskSummary.isEmpty {
                    Text(card.riskSummary).font(.caption).foregroundStyle(PxToken.textSecondary)
                }
                creditLine("高管", card.executives)
                if !card.summary.isEmpty {
                    Text(card.summary).font(.caption).foregroundStyle(PxToken.textSecondary)
                }
                if !card.warning.isEmpty {
                    Text(card.warning).font(.caption2).foregroundStyle(PxToken.textSecondary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PxToken.bgInset, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    @ViewBuilder
    private func creditLine(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            Text("\(label) \(value)").font(.caption).foregroundStyle(PxToken.textSecondary)
        }
    }

    private func checkCredit(_ company: String) async {
        let name = company.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, creditBusy.isEmpty else { return }
        switch await api.gateConsent(APIClient.creditConsentScope, isLoggedIn: auth.isLoggedIn) {
        case .proceed:
            await performCredit(name)
        case .needLogin:
            needLogin = true
        case .needConsent:
            pendingCreditCompany = name
            needCreditConsent = true
        case .failed(let error):
            creditErrorCompany = name
            creditError = error.localizedDescription
        }
    }

    private func agreeCreditConsent() async {
        let name = pendingCreditCompany
        pendingCreditCompany = ""
        guard !name.isEmpty else { return }
        do {
            try await api.grantConsent(APIClient.creditConsentScope)
            await performCredit(name)
        } catch {
            creditErrorCompany = name
            creditError = error.localizedDescription
        }
    }

    private func performCredit(_ company: String) async {
        creditBusy = company
        creditError = ""
        creditErrorCompany = ""
        defer { creditBusy = "" }
        do {
            let body = try await api.checkCompany(company)
            creditCards[company] = CreditSnapshot(fallbackName: company, body: body)
        } catch {
            creditErrorCompany = company
            creditError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func agreeConsent() async {
        do {
            try await api.grantConsent(APIClient.jobseekerConsentScope)
            await performMatch()
        } catch {
            matchFailure = .classify(error)
        }
    }

    private func performMatch() async {
        matching = true; matches = []; matchFailure = nil
        defer { matching = false }
        do {
            matches = try await api.matchJobs(resumeText: resumeText)
        } catch let e as APIClient.APIError where e.needsConsent {
            needConsent = true
        } catch {
            matchFailure = .classify(error)
        }
    }

    /// looma 把分数放在 `scores.overall`；旧字段 `score` / `match_score` 仍可读。
    private static func displayScore(_ m: [String: Any]) -> Double? {
        if let scores = m["scores"] as? [String: Any], let overall = number(scores["overall"]) {
            return overall
        }
        return number(m["score"]) ?? number(m["match_score"])
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let n as NSNumber: return n.doubleValue
        case let n as Double: return n
        case let n as Int: return Double(n)
        default: return nil
        }
    }
}

private struct CreditSnapshot {
    var reportType = ""
    var sourceLabel = ""
    var riskLevel = ""
    var legalPerson = ""
    var capital = ""
    var established = ""
    var status = ""
    var industry = ""
    var riskSummary = ""
    var executives = ""
    var summary = ""
    var warning = ""

    init(fallbackName: String, body: [String: Any]) {
        let extracted = body["extracted"] as? [String: Any] ?? [:]
        let extended = body["extended"] as? [String: Any]
        let company = extended?["company"] as? [String: Any]
        let risk = extended?["risk"] as? [String: Any]
        let people = extended?["executives"] as? [[String: Any]] ?? []
        let names = people.compactMap { row -> String? in
            let name = (row["name"] as? String) ?? (row["姓名"] as? String) ?? ""
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }.prefix(5)
        let source = body["source"] as? String ?? ""
        reportType = Self.text(extracted["report_type"])
        sourceLabel = (source == "qcc" || extended != nil) ? "企查查" : "AI 参考"
        riskLevel = Self.text(risk?["level"])
        legalPerson = Self.text(company?["legal_person"])
        capital = Self.text(company?["registered_capital"])
        established = Self.text(company?["established_date"])
        status = Self.text(company?["status"])
        industry = Self.text(company?["industry"])
        riskSummary = Self.text(risk?["summary"])
        executives = names.joined(separator: "、")
        summary = Self.text(extracted["summary"])
        warning = Self.text(body["warning"])
        if reportType.isEmpty, summary.isEmpty, legalPerson.isEmpty {
            summary = fallbackName
        }
    }

    private static func text(_ value: Any?) -> String {
        (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

#Preview { JobsView().environmentObject(AuthStore()) }
