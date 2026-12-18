// MARK: - JdMatchView.swift
// 粘贴 JD → 解析确认 → 选一份简历对标。
// POST /v1/jobs/parse、POST /v1/jobs/match {resume_id, job_description}。
// 106（looma）没有 /v1/jobs/jd-match 与 /v1/jobs/jd-deep-match，深度匹配入口不放出来。
import SwiftUI

struct JdMatchView: View {
    @EnvironmentObject private var auth: AuthStore
    var prefill: String = ""

    @State private var seekingWindows: [APIClient.SeekingWindow] = [
        APIClient.SeekingWindow(id: "personal", name: "个人求职期", eventId: nil)
    ]
    @State private var seekingWindow: String?
    @State private var jdText = ""
    @State private var parsed: [String: Any] = [:]
    @State private var resumes: [(id: String, title: String)] = []
    @State private var resumeId = ""
    @State private var scoreText = ""
    @State private var reasons: [String] = []
    @State private var gaps: [String] = []
    @State private var suggestions: [String] = []
    @State private var busy = ""
    @State private var notice = ""
    @State private var needConsent = false

    private let api = APIClient()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !auth.isLoggedIn {
                    Text("对标结果要记在你的账号上。请先到「我的」登录。")
                        .foregroundStyle(PxToken.textSecondary)
                    Button("去登录") {
                        NotificationCenter.default.post(name: .pxOpenLogin, object: nil)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PxToken.accent)
                } else {
                    Text("先选择求职窗口。打开这一页不会开始读简历。")
                        .font(.caption)
                        .foregroundStyle(PxToken.textSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(seekingWindows) { window in
                                Button(window.name) { seekingWindow = window.id }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(seekingWindow == window.id ? PxToken.accent : PxToken.bgSurface, in: Capsule())
                                    .foregroundStyle(seekingWindow == window.id ? PxToken.accentOn : PxToken.textPrimary)
                            }
                        }
                    }
                    Text("把目标岗位的招聘说明贴进来。")
                        .font(.caption)
                        .foregroundStyle(PxToken.textSecondary)
                    TextEditor(text: $jdText)
                        .frame(minHeight: 140)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(PxToken.textPrimary)
                    Button(busy == "parse" ? "解析中…" : "解析职位") { Task { await parse() } }
                        .buttonStyle(.borderedProminent)
                        .tint(PxToken.accent)
                        .disabled(busy != "" || jdText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !parsed.isEmpty {
                        parsedCard
                    }
                    Text("第二步 · 选择要匹配的简历")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PxToken.textPrimary)
                    if resumes.isEmpty {
                        Text("还没有可选简历。先在星途页上传或解析一份。")
                            .font(.caption)
                            .foregroundStyle(PxToken.textSecondary)
                    } else {
                        ForEach(resumes, id: \.id) { row in
                            Button {
                                resumeId = row.id
                            } label: {
                                HStack(spacing: 12) {
                                    Text(row.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(PxToken.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    Image(systemName: resumeId == row.id ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(resumeId == row.id ? PxToken.accent : PxToken.textTertiary)
                                        .accessibilityLabel(resumeId == row.id ? "已勾选" : "未勾选")
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(resumeId == row.id ? PxToken.accent : Color.clear, lineWidth: 1.5)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(resumeId == row.id ? .isSelected : AccessibilityTraits())
                        }
                    }
                    Button(busy == "match" ? "匹配中…" : "开始匹配") { Task { await match() } }
                        .buttonStyle(.borderedProminent)
                        .tint(PxToken.accent)
                        .disabled(busy != "" || resumeId.isEmpty)
                    if !scoreText.isEmpty {
                        Text(scoreText)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(PxToken.signal)
                        bulletBlock("匹配要点", reasons)
                        bulletBlock("差距", gaps)
                        bulletBlock("建议", suggestions)
                    }
                    if !notice.isEmpty {
                        Text(notice).font(.caption).foregroundStyle(PxToken.textSecondary)
                    }
                }
            }
            .padding()
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
        .navigationTitle("对标此岗")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            if jdText.isEmpty { jdText = prefill }
            await loadResumes()
            if auth.isLoggedIn { seekingWindows = await api.seekingWindows() }
        }
        .onDisappear { Task { await api.stopSeekingSession() } }
        .alert(APIClient.jobseekerConsentTitle, isPresented: $needConsent) {
            Button("同意") { Task { await agreeAndMatch() } }
            Button("取消", role: .cancel) {}
        } message: {
            Text(APIClient.jobseekerConsentBody)
        }
    }

    private var parsedCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(string(parsed["position"]) ?? string(parsed["title"]) ?? "已解析职位")
                .font(.headline)
                .foregroundStyle(PxToken.textPrimary)
            let meta = [string(parsed["company"]), string(parsed["location"]), string(parsed["salary_range"])]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            if !meta.isEmpty {
                Text(meta).font(.caption).foregroundStyle(PxToken.textSecondary)
            }
            ForEach(strings(parsed["requirements"]), id: \.self) { item in
                Text("· \(item)").font(.caption).foregroundStyle(PxToken.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func bulletBlock(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !lines.isEmpty {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                ForEach(lines, id: \.self) { line in
                    Text(line).font(.caption).foregroundStyle(PxToken.textSecondary)
                }
            }
        }
    }

    private func loadResumes() async {
        guard auth.isLoggedIn else { return }
        let rows = (try? await api.listMyResumes()) ?? []
        resumes = rows.compactMap { row in
            let id = row["id"] as? String ?? ""
            guard !id.isEmpty else { return nil }
            let title = (row["title"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (row["filename"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? "未命名简历"
            return (id, title)
        }
    }

    private func parse() async {
        busy = "parse"
        notice = ""
        defer { busy = "" }
        do {
            parsed = try await api.parseJobDescription(jdText)
        } catch {
            notice = error.localizedDescription
        }
    }

    private func match() async {
        switch await api.gateJobseeker(isLoggedIn: auth.isLoggedIn) {
        case .proceed:
            await performMatch()
        case .needLogin:
            notice = "请先到「我的」登录。"
        case .needConsent:
            needConsent = true
        case .failed(let error):
            notice = error.localizedDescription
        }
    }

    private func agreeAndMatch() async {
        do {
            try await api.grantConsent(APIClient.jobseekerConsentScope)
            await performMatch()
        } catch {
            notice = error.localizedDescription
        }
    }

    /// 106 单岗契约：POST /v1/jobs/match，读 matches[0].scores。
    private func performMatch() async {
        busy = "match"
        notice = ""
        defer { busy = "" }
        do {
            guard let seekingWindow else {
                notice = "请先选择个人求职期或一场招聘会"
                return
            }
            let eventId = seekingWindows.first { $0.id == seekingWindow }?.eventId
            await api.startSeekingSession(eventId: eventId)
            let obj = try await api.matchResumeToJob(
                resumeId: resumeId,
                jobDescription: jdText,
                jobTitle: string(parsed["position"]) ?? string(parsed["title"]) ?? "",
                jobCompany: string(parsed["company"]) ?? "",
                jobLocation: string(parsed["location"]) ?? "",
                jobSalaryRange: string(parsed["salary_range"]) ?? ""
            )
            applyMatch(obj)
        } catch let error as APIClient.APIError where error.needsConsent {
            needConsent = true
        } catch {
            notice = error.localizedDescription
        }
    }

    private func applyMatch(_ obj: [String: Any]) {
        let matches = obj["matches"] as? [[String: Any]] ?? []
        guard let match = matches.first else {
            scoreText = ""
            reasons = []
            gaps = []
            suggestions = []
            notice = (obj["message"] as? String) ?? "没有匹配结果"
            return
        }
        let scores = match["scores"] as? [String: Any] ?? [:]
        scoreText = percentLabel(scores["overall"] ?? match["score"] ?? match["match_score"]) ?? ""
        let fromScores = strings(scores["fit_bullets"])
        let bullets = fromScores.isEmpty ? strings(match["fit_bullets"]) : fromScores
        if bullets.isEmpty {
            let summary = ((scores["summary"] as? String) ?? (match["reason"] as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            reasons = summary.isEmpty ? [] : [summary]
        } else {
            reasons = bullets
        }
        gaps = gapLines(scores["gap_analysis"] ?? match["gap_analysis"])
        suggestions = planLines((scores["improvement_plan"] as? String) ?? (match["improvement_plan"] as? String) ?? "")
    }

    private func gapLines(_ raw: Any?) -> [String] {
        let items = raw as? [Any] ?? []
        return items.compactMap { item -> String? in
            if let text = item as? String {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            guard let row = item as? [String: Any] else { return nil }
            let skill = (row["skill"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !skill.isEmpty else { return nil }
            let gap = (row["gap"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let tip = (row["suggestion"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var line = skill
            if !gap.isEmpty { line += "：\(gap)" }
            if !tip.isEmpty { line += "（建议：\(tip)）" }
            return line
        }
    }

    private func planLines(_ plan: String) -> [String] {
        plan.split(whereSeparator: \.isNewline).compactMap { raw in
            var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { return nil }
            for prefix in ["- ", "* ", "• "] where line.hasPrefix(prefix) {
                line = String(line.dropFirst(prefix.count))
            }
            return line.replacingOccurrences(of: "**", with: "").isEmpty
                ? nil
                : line.replacingOccurrences(of: "**", with: "")
        }
    }

    private func string(_ raw: Any?) -> String? {
        raw as? String
    }

    private func strings(_ raw: Any?) -> [String] {
        if let values = raw as? [String] { return values.filter { !$0.isEmpty } }
        if let values = raw as? [Any] {
            return values.compactMap { $0 as? String }.filter { !$0.isEmpty }
        }
        return []
    }

    private func percentLabel(_ raw: Any?) -> String? {
        let number: Double?
        if let value = raw as? Double { number = value }
        else if let value = raw as? NSNumber { number = value.doubleValue }
        else { number = nil }
        guard let number, number >= 0 else { return nil }
        let percent = number <= 1 ? number * 100 : number
        return "\(Int(percent.rounded()))%"
    }
}
