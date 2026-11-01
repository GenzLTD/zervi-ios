// MARK: - CareerView.swift
// 求职：解析、匹配、职位库、我的简历。
// 简历详情 / 模板 / 屏蔽企业与小程序一样保持关闭，不进入空页。
import SwiftUI

struct CareerView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var mode = 0
    @State private var text = ""
    @State private var result = ""
    @State private var errorText = ""
    @State private var busy = false
    @State private var jobs: [[String: Any]] = []
    @State private var resumes: [ResumeRow] = []
    @State private var resumeError = ""
    @State private var closedNotice = ""
    @State private var showClosedNotice = false
    @State private var needLogin = false
    @State private var needConsent = false
    private let api = APIClient()
    /// 与小程序 `RESUME_GAP_PAGES_ENABLED` 相同。looma 还没有 detail / templates / blacklist，保持关闭。
    private let resumeGapPagesEnabled = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("求职", selection: $mode) {
                        Text("解析").tag(0)
                        Text("匹配").tag(1)
                    }
                    .pickerStyle(.segmented)
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                    Button(busy ? "处理中" : (mode == 0 ? "解析简历" : "匹配岗位")) { submit() }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.planetLime)
                        .foregroundStyle(Color.planetNight)
                        .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !errorText.isEmpty {
                        Text(errorText).font(.caption).foregroundStyle(.orange)
                    }
                    if !result.isEmpty {
                        Text(result)
                            .font(.caption.monospaced())
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    resumeSection
                    Text("职位库").font(.headline).foregroundStyle(.white)
                    if jobs.isEmpty {
                        Text("职位库暂时是空的").font(.caption).foregroundStyle(.white.opacity(0.6))
                    } else {
                        ForEach(Array(jobs.prefix(20).enumerated()), id: \.offset) { _, job in
                            let title = job["title"] as? String ?? "未命名职位"
                            let jobID = (job["id"] as? String) ?? (job["job_id"] as? String) ?? ""
                            let meta = [job["company"] as? String, job["salary_range"] as? String ?? job["salary"] as? String]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            let card = HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(title)
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                    if !meta.isEmpty {
                                        Text(meta).font(.caption).foregroundStyle(.white.opacity(0.65))
                                    }
                                }
                                Spacer()
                                if !jobID.isEmpty {
                                    Image(systemName: "chevron.right")
                                        .font(.caption2).foregroundStyle(.white.opacity(0.4))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                            if jobID.isEmpty {
                                card
                            } else {
                                NavigationLink {
                                    JobDetailView(jobID: jobID, fallbackTitle: title)
                                } label: {
                                    card
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color.planetNight)
            .navigationTitle("求职")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .task {
                await loadJobs()
                await loadResumes()
            }
            .onChange(of: auth.isLoggedIn) { _, _ in
                Task { await loadResumes() }
            }
            .alert(closedNotice, isPresented: $showClosedNotice) {
                Button("好", role: .cancel) {}
            }
            .alert("请先登录", isPresented: $needLogin) {
                Button("好", role: .cancel) {}
            } message: {
                Text("求职结果要记在你的账号上。请先到「我的」登录。")
            }
            .alert(APIClient.jobseekerConsentTitle, isPresented: $needConsent) {
                Button("同意") { Task { await agree() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text(APIClient.jobseekerConsentBody)
            }
        }
    }

    @ViewBuilder
    private var resumeSection: some View {
        Text("我的简历").font(.headline).foregroundStyle(.white)
        if resumeGapPagesEnabled {
            EmptyView()
        } else {
            HStack(spacing: 8) {
                closedChip("模板", notice: "本版本暂未开放简历模板")
                closedChip("屏蔽企业", notice: "本版本暂未开放屏蔽企业")
            }
            Text("简历详情 / 模板 / 屏蔽企业本版本暂未开放（后端端点待补）。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
        }
        if !resumeError.isEmpty {
            Text(verbatim: "简历列表加载失败：\(resumeError)")
                .font(.caption).foregroundStyle(.orange)
        } else if resumes.isEmpty {
            Text(auth.isLoggedIn ? "暂无入库简历。" : "登录后展示已入库简历。")
                .font(.caption).foregroundStyle(.white.opacity(0.6))
        } else {
            ForEach(resumes) { resume in
                Button {
                    guard resumeGapPagesEnabled else {
                        presentClosed("本版本暂未开放简历详情")
                        return
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(resume.title)
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                if resume.parsed {
                                    Text("已解析")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Color.planetLime.opacity(0.18), in: Capsule())
                                        .foregroundStyle(Color.planetLime)
                                }
                            }
                            if !resume.dateLabel.isEmpty {
                                Text(resume.dateLabel)
                                    .font(.caption).foregroundStyle(.white.opacity(0.65))
                            }
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func closedChip(_ title: String, notice: String) -> some View {
        Button(title) { presentClosed(notice) }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.08), in: Capsule())
            .foregroundStyle(.white.opacity(0.85))
    }

    private func presentClosed(_ notice: String) {
        closedNotice = notice
        showClosedNotice = true
    }

    private func loadJobs() async {
        jobs = (try? await api.listJobs()) ?? []
    }

    private func loadResumes() async {
        guard auth.isLoggedIn else {
            resumes = []
            resumeError = ""
            return
        }
        do {
            resumes = try await api.listMyResumes().compactMap(ResumeRow.init(raw:))
            resumeError = ""
        } catch {
            resumes = []
            resumeError = error.localizedDescription
        }
    }

    private func submit() {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        Task { @MainActor in
            switch await api.gateJobseeker(isLoggedIn: auth.isLoggedIn) {
            case .proceed:
                await run(body)
            case .needLogin:
                needLogin = true
            case .needConsent:
                needConsent = true
            case .failed(let message):
                errorText = message
            }
        }
    }

    private func agree() async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await api.grantConsent(APIClient.jobseekerConsentScope)
            await run(body)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func run(_ body: String) async {
        busy = true
        errorText = ""
        result = ""
        defer { busy = false }
        do {
            if mode == 0 {
                result = try await api.parseResume(text: body)
            } else {
                let matches = try await api.matchJobs(resumeText: body)
                let data = try JSONSerialization.data(withJSONObject: matches, options: [.prettyPrinted, .sortedKeys])
                result = String(data: data, encoding: .utf8) ?? ""
            }
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct ResumeRow: Identifiable {
    let id: String
    let title: String
    let dateLabel: String
    let parsed: Bool

    init?(raw: [String: Any]) {
        let id = (raw["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !id.isEmpty else { return nil }
        let title = (raw["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let filename = (raw["filename"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.id = id
        self.title = title.isEmpty ? (filename.isEmpty ? "未命名简历" : filename) : title
        let uploaded = raw["uploaded_at"] as? String ?? ""
        let day = String(uploaded.prefix(10))
        dateLabel = day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil ? "" : day
        parsed = Self.hasKeys(raw["extracted"])
    }

    private static func hasKeys(_ value: Any?) -> Bool {
        guard let object = value as? [String: Any] else { return false }
        return !object.isEmpty
    }
}

struct JobDetailView: View {
    let jobID: String
    let fallbackTitle: String
    @State private var job: [String: Any] = [:]
    @State private var loading = true
    @State private var errorText = ""
    private let api = APIClient()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loading {
                    ProgressView().tint(Color.planetLime)
                }
                if !errorText.isEmpty {
                    Text(errorText).font(.caption).foregroundStyle(.orange)
                }
                Text((job["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackTitle)
                    .font(.title3.weight(.bold)).foregroundStyle(.white)
                let meta = [job["company"] as? String, job["location"] as? String, salary]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                }
                if !jdText.isEmpty {
                    Text(jdText)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.planetNight)
        .navigationTitle("职位详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
    }

    private var salary: String? {
        (job["salary_range"] as? String) ?? (job["salary"] as? String)
    }

    private var jdText: String {
        if let jd = job["jd"] as? String, !jd.isEmpty { return jd }
        let description = (job["description"] as? String) ?? (job["desc"] as? String)
        return [description, job["requirements"] as? String]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            var payload = try await api.jobDetail(id: jobID)
            if let nested = payload["job"] as? [String: Any] {
                payload = nested
            }
            job = payload
            errorText = ""
        } catch {
            errorText = error.localizedDescription
        }
    }
}

#Preview { CareerView().environmentObject(AuthStore()) }
