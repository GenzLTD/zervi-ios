// MARK: - JdMatchView.swift
// 粘贴 JD → 解析确认 → 选一份简历对标 → 可选深度匹配。
// POST /v1/jobs/parse、/v1/jobs/jd-match、/v1/jobs/jd-deep-match。
import SwiftUI

struct JdMatchView: View {
    @EnvironmentObject private var auth: AuthStore
    var prefill: String = ""

    @State private var jdText = ""
    @State private var parsed: [String: Any] = [:]
    @State private var resumes: [(id: String, title: String)] = []
    @State private var resumeId = ""
    @State private var matchId = ""
    @State private var scoreText = ""
    @State private var reasons: [String] = []
    @State private var gaps: [String] = []
    @State private var suggestions: [String] = []
    @State private var company = ""
    @State private var city = ""
    @State private var district = ""
    @State private var deepLines: [String] = []
    @State private var busy = ""
    @State private var notice = ""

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
                    if resumes.isEmpty {
                        Text("还没有可选简历。先在求职页上传或解析一份。")
                            .font(.caption)
                            .foregroundStyle(PxToken.textSecondary)
                    } else {
                        Picker("对标简历", selection: $resumeId) {
                            Text("选择一份简历").tag("")
                            ForEach(resumes, id: \.id) { row in
                                Text(row.title).tag(row.id)
                            }
                        }
                    }
                    Button(busy == "match" ? "对标中…" : "对标此岗") { Task { await match() } }
                        .buttonStyle(.bordered)
                        .tint(PxToken.accent)
                        .disabled(busy != "" || resumeId.isEmpty)
                    if !scoreText.isEmpty {
                        Text(scoreText)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(PxToken.signal)
                        bulletBlock("匹配原因", reasons)
                        bulletBlock("差距", gaps)
                        bulletBlock("建议", suggestions)
                    }
                    if !matchId.isEmpty {
                        Text("深度匹配")
                            .font(.headline)
                            .foregroundStyle(PxToken.textPrimary)
                        TextField("公司名称", text: $company)
                            .textFieldStyle(.roundedBorder)
                        TextField("常驻城市", text: $city)
                            .textFieldStyle(.roundedBorder)
                        TextField("区", text: $district)
                            .textFieldStyle(.roundedBorder)
                        Button(busy == "deep" ? "计算中…" : "钱多事少离家近") { Task { await deepMatch() } }
                            .buttonStyle(.bordered)
                            .tint(PxToken.accent)
                            .disabled(busy != "" || company.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        ForEach(deepLines, id: \.self) { line in
                            Text(line).font(.caption).foregroundStyle(PxToken.textSecondary)
                        }
                    }
                    if !notice.isEmpty {
                        Text(notice).font(.caption).foregroundStyle(PxToken.textSecondary)
                    }
                }
            }
            .padding()
        }
        .background(PxToken.bgCanvas)
        .navigationTitle("对标此岗")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            if jdText.isEmpty { jdText = prefill }
            await loadResumes()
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
        if resumeId.isEmpty { resumeId = resumes.first?.id ?? "" }
    }

    private func parse() async {
        busy = "parse"
        notice = ""
        defer { busy = "" }
        do {
            parsed = try await api.parseJobDescription(jdText)
            if company.isEmpty { company = string(parsed["company"]) ?? "" }
        } catch {
            notice = error.localizedDescription
        }
    }

    private func match() async {
        busy = "match"
        notice = ""
        defer { busy = "" }
        do {
            let obj = try await api.jdMatch(jdText: jdText, resumeId: resumeId)
            matchId = obj["match_id"] as? String ?? ""
            let result = obj["result"] as? [String: Any] ?? obj
            scoreText = percentLabel(result["score"]) ?? ""
            reasons = strings(result["reasons"])
            gaps = strings(result["gaps"])
            suggestions = strings(result["suggestions"])
            if company.isEmpty { company = string(parsed["company"]) ?? "" }
        } catch {
            notice = error.localizedDescription
        }
    }

    private func deepMatch() async {
        busy = "deep"
        notice = ""
        defer { busy = "" }
        do {
            let obj = try await api.jdDeepMatch(
                matchId: matchId,
                company: company.trimmingCharacters(in: .whitespacesAndNewlines),
                city: city.trimmingCharacters(in: .whitespacesAndNewlines),
                district: district.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            let record = obj["deep_match"] as? [String: Any] ?? [:]
            let result = record["result"] as? [String: Any] ?? [:]
            var lines: [String] = []
            if let money = percentLabel(result["money"]) { lines.append("钱多 \(money)") }
            if let ease = percentLabel(result["ease"]) { lines.append("事少 \(ease)") }
            if let distance = percentLabel(result["distance"]) { lines.append("离家近 \(distance)") }
            if let overall = percentLabel(result["overall"]) { lines.append("综合 \(overall)") }
            if let analysis = string(result["analysis"]), !analysis.isEmpty { lines.append(analysis) }
            lines.append(contentsOf: strings(result["suggestions"]))
            deepLines = lines
        } catch {
            notice = error.localizedDescription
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
