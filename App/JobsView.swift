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
    @State private var jobsError: String?

    @State private var resumeText = ""
    @State private var matches: [[String: Any]] = []
    @State private var matching = false
    @State private var matchError: String?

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
            .background(Color(.systemGroupedBackground))
            .navigationTitle("岗位匹配")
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
        }
    }

    // ── AI 匹配区 ──
    private var matchSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI 岗位匹配", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.inkBlue)

            TextEditor(text: $resumeText)
                .font(.callout)
                .frame(minHeight: 110)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(.iceBlue, in: RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topTrailing) {
                    Button("填入示例") { resumeText = demoResume }
                        .font(.caption2.weight(.semibold))
                        .padding(8)
                        .foregroundStyle(.brandBlue)
                }

            Button {
                runMatch()
            } label: {
                HStack {
                    if matching { ProgressView().tint(.white) }
                    Text(matching ? "AI 匹配中…（qwen2.5:7b，约 15-60 秒）" : "计算匹配")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(.white)
            }
            .background(LinearGradient(colors: [.brandBlue, .brandCyan],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 10))
            .disabled(matching || resumeText.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
            .opacity(matching ? 0.7 : 1)

            if let matchError { errorRow(matchError) }

            if !matches.isEmpty {
                ForEach(Array(matches.enumerated()), id: \.offset) { _, m in
                    matchCard(m)
                }
            }
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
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
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.inkBlue)
                Spacer()
                if let score {
                    Text(verbatim: "\(Int((score * (score <= 1 ? 100 : 1)).rounded())) 分")
                        .font(.caption.weight(.bold).monospaced())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.brandBlue.opacity(0.12), in: Capsule())
                        .foregroundStyle(.brandBlue)
                }
            }
            ForEach(rest.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                if let s = value as? String, !s.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Text(key).font(.caption2.weight(.semibold)).foregroundStyle(.bodyGray)
                            .frame(width: 64, alignment: .leading)
                        Text(s).font(.caption).foregroundStyle(.inkBlue)
                    }
                }
            }
        }
        .padding(12)
        .background(.iceBlue, in: RoundedRectangle(cornerRadius: 12))
    }

    // ── 职位库 ──
    private var jobsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("职位库", systemImage: "briefcase.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.inkBlue)
                Spacer()
                Button { Task { await loadJobs() } } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundStyle(.brandBlue)
                }
            }
            .padding(.horizontal)

            if loadingJobs {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if let jobsError {
                errorRow(jobsError).padding(.horizontal)
            } else if jobs.isEmpty {
                Text("职位库为空（本地开发可往 documents 表灌 doc_type='job' 种子数据）")
                    .font(.caption).foregroundStyle(.bodyGray)
                    .frame(maxWidth: .infinity).padding()
            } else {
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
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(.inkBlue)
                Spacer()
                if !salary.isEmpty {
                    Text(salary).font(.caption.weight(.semibold).monospaced())
                        .foregroundStyle(.brandBlue)
                }
            }
            HStack(spacing: 6) {
                if !company.isEmpty {
                    Label(company, systemImage: "building.2").font(.caption).foregroundStyle(.bodyGray)
                }
                if !location.isEmpty {
                    Label(location, systemImage: "mappin").font(.caption).foregroundStyle(.bodyGray)
                }
            }
            if !desc.isEmpty {
                Text(desc).font(.caption).foregroundStyle(.bodyGray).lineLimit(2)
            }
            if !tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Text(tag).font(.caption2)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.lavender, in: Capsule())
                            .foregroundStyle(.inkBlue)
                    }
                }
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    private func errorRow(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(.caption.monospaced()).foregroundStyle(.bodyGray)
        }
        .padding(10)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 动作

    private func loadJobs() async {
        loadingJobs = true; jobsError = nil
        do { jobs = try await api.listJobs() }
        catch { jobsError = error.localizedDescription }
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
            case .failed(let message):
                matchError = message
            }
        }
    }

    private func agreeConsent() async {
        do {
            try await api.grantConsent(APIClient.jobseekerConsentScope)
            await performMatch()
        } catch {
            matchError = error.localizedDescription
        }
    }

    private func performMatch() async {
        matching = true; matches = []; matchError = nil
        defer { matching = false }
        do {
            matches = try await api.matchJobs(resumeText: resumeText)
        } catch let e as APIClient.APIError where e.needsConsent {
            needConsent = true
        } catch {
            matchError = error.localizedDescription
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

#Preview { JobsView().environmentObject(AuthStore()) }
