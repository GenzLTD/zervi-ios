// MARK: - CareerView.swift
// 星途：解析、匹配、职位库、我的简历。
// 简历详情 / 模板 / 屏蔽企业与小程序一样保持关闭，不进入空页。
import SwiftUI

struct CareerView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var seekingWindows: [APIClient.SeekingWindow] = [
        APIClient.SeekingWindow(id: "personal", name: "个人求职期", eventId: nil)
    ]
    @State private var seekingWindow: String?
    @State private var mode = 0
    @State private var text = ""
    @State private var result = ""
    @State private var submitFailure: PxLoadFailure?
    @State private var busy = false
    @State private var jobs: [[String: Any]] = []
    @State private var jobsPhase: LoadPhase = .loading
    @State private var resumes: [ResumeRow] = []
    @State private var resumesPhase: LoadPhase = .idle
    @State private var showModuleClosed = false
    @State private var needLogin = false
    @State private var needConsent = false
    private let api = APIClient()
    /// 与小程序 `RESUME_GAP_PAGES_ENABLED` 相同。looma 还没有 detail / templates / blacklist，保持关闭。
    private let resumeGapPagesEnabled = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("星途", selection: $mode) {
                        Text("解析").tag(0)
                        Text("匹配").tag(1)
                    }
                    .pickerStyle(.segmented)
                    if mode == 1 {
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
                    }
                    NavigationLink {
                        JdMatchView(prefill: mode == 1 ? text : "")
                    } label: {
                        HStack {
                            Text("对标此岗")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(PxToken.textPrimary)
                            Spacer()
                            Text("粘贴 JD，对照一份简历")
                                .font(.caption2)
                                .foregroundStyle(PxToken.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(PxToken.textTertiary)
                        }
                        .padding(12)
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(PxToken.textPrimary)
                    Button(mode == 0 ? "解析简历" : "匹配岗位") { submit() }
                        .buttonStyle(.borderedProminent)
                        .tint(PxToken.accent)
                        .foregroundStyle(PxToken.accentOn)
                        .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if busy {
                        StateSkeleton(variant: .card)
                    }
                    if let submitFailure {
                        StateView(failure: submitFailure, size: .section) { submit() }
                    }
                    if !result.isEmpty {
                        Text(result)
                            .font(.caption.monospaced())
                            .foregroundStyle(PxToken.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    resumeSection
                    Text("职位库").font(.headline).foregroundStyle(PxToken.textPrimary)
                    jobsBody
                    if jobsPhase == .ready || !jobs.isEmpty {
                        ForEach(Array(jobs.prefix(20).enumerated()), id: \.offset) { _, job in
                            let title = job["title"] as? String ?? "未命名职位"
                            let jobID = (job["id"] as? String) ?? (job["job_id"] as? String) ?? ""
                            let meta = [job["company"] as? String, job["salary_range"] as? String ?? job["salary"] as? String]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            let card = HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(title)
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                                    if !meta.isEmpty {
                                        Text(meta).font(.caption).foregroundStyle(PxToken.textSecondary)
                                    }
                                }
                                Spacer()
                                if !jobID.isEmpty {
                                    Image(systemName: "chevron.right")
                                        .font(.caption2).foregroundStyle(PxToken.textTertiary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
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
            .clearsFloatingTabBar()
            .background(PxToken.bgCanvas)
            .navigationTitle("星途")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .task {
                await loadJobs()
                await loadResumes()
                if auth.isLoggedIn { seekingWindows = await api.seekingWindows() }
            }
            .onChange(of: auth.isLoggedIn) { _, _ in
                Task { await loadResumes() }
            }
            .onChange(of: mode) { _, newMode in
                if newMode == 0 { Task { await api.stopSeekingSession() } }
            }
            .onDisappear { Task { await api.stopSeekingSession() } }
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
    private var jobsBody: some View {
        switch jobsPhase {
        case .loading where jobs.isEmpty:
            StateSkeleton(variant: .list, rows: 4)
        case .failed(let failure) where jobs.isEmpty:
            StateView(failure: failure, size: .section) {
                Task { await loadJobs() }
            }
        case .ready where jobs.isEmpty:
            StateView(
                type: .empty,
                variant: .first,
                size: .section,
                titleOverride: "职位库还空着",
                descOverride: "还没有可浏览的职位。"
            )
        case .failed(let failure):
            StateView(failure: failure, size: .inline) {
                Task { await loadJobs() }
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var resumeSection: some View {
        Text("我的简历").font(.headline).foregroundStyle(PxToken.textPrimary)
        if !resumeGapPagesEnabled {
            HStack(spacing: 8) {
                closedChip("模板")
                closedChip("屏蔽企业")
            }
            if showModuleClosed {
                StateView(type: .notOpen, variant: .module, size: .section) {
                    showModuleClosed = false
                }
            }
        }
        switch resumesPhase {
        case .idle where !auth.isLoggedIn:
            StateView(type: .noPermission, variant: .unauth, size: .section)
        case .loading where resumes.isEmpty && !auth.isLoggedIn:
            StateView(type: .noPermission, variant: .unauth, size: .section)
        case .idle:
            StateSkeleton(variant: .list, rows: 3)
        case .loading where resumes.isEmpty:
            StateSkeleton(variant: .list, rows: 3)
        case .failed(let failure) where resumes.isEmpty:
            StateView(failure: failure, size: .section) {
                Task { await loadResumes() }
            }
        case .ready where resumes.isEmpty:
            StateView(
                type: .empty,
                variant: .first,
                size: .section,
                titleOverride: "这里还没有简历",
                descOverride: "在上方解析一份，列表里就会出现。"
            )
        default:
            if case .failed(let failure) = resumesPhase {
                StateView(failure: failure, size: .inline) {
                    Task { await loadResumes() }
                }
            }
            ForEach(resumes) { resume in
                Button {
                    guard resumeGapPagesEnabled else {
                        showModuleClosed = true
                        return
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(resume.title)
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(PxToken.textPrimary)
                                if resume.parsed {
                                    Text("已解析")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(PxToken.signalSubtle, in: Capsule())
                                        .foregroundStyle(PxToken.signal)
                                }
                            }
                            if !resume.dateLabel.isEmpty {
                                Text(resume.dateLabel)
                                    .font(.caption).foregroundStyle(PxToken.textSecondary)
                            }
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(PxToken.bgSurface, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func closedChip(_ title: String) -> some View {
        Button(title) { showModuleClosed = true }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(PxToken.bgElevated, in: Capsule())
            .foregroundStyle(PxToken.textSecondary)
    }

    private func loadJobs() async {
        if jobs.isEmpty { jobsPhase = .loading }
        do {
            jobs = try await api.listJobs(page: 1, pageSize: 20).jobs
            jobsPhase = .ready
        } catch {
            jobsPhase = .failed(.classify(error))
        }
    }

    private func loadResumes() async {
        guard auth.isLoggedIn else {
            resumes = []
            resumesPhase = .idle
            return
        }
        if resumes.isEmpty { resumesPhase = .loading }
        do {
            resumes = try await api.listMyResumes().compactMap(ResumeRow.init(raw:))
            resumesPhase = .ready
        } catch {
            resumesPhase = .failed(.classify(error))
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
            case .failed(let error):
                submitFailure = .classify(error)
            }
        }
    }

    private func agree() async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await api.grantConsent(APIClient.jobseekerConsentScope)
            await run(body)
        } catch {
            submitFailure = .classify(error)
        }
    }

    private func run(_ body: String) async {
        busy = true
        submitFailure = nil
        result = ""
        defer { busy = false }
        do {
            if mode == 0 {
                result = try await api.parseResume(text: body)
            } else {
                guard let seekingWindow else {
                    result = "请先选择个人求职期或一场招聘会"
                    return
                }
                let eventId = seekingWindows.first { $0.id == seekingWindow }?.eventId
                await api.startSeekingSession(eventId: eventId)
                let matched = try await api.matchJobs(resumeText: body)
                var payload: [String: Any] = [
                    "matches": matched.matches,
                    "total_evaluated": matched.totalEvaluated,
                ]
                if !matched.reportId.isEmpty { payload["report_id"] = matched.reportId }
                if !matched.funnelSummary.isEmpty { payload["funnel_summary"] = matched.funnelSummary }
                let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
                result = String(data: data, encoding: .utf8) ?? ""
            }
        } catch {
            submitFailure = .classify(error)
        }
    }
}

private enum LoadPhase: Equatable {
    case idle
    case loading
    case ready
    case failed(PxLoadFailure)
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
    @State private var failure: PxLoadFailure?
    private let api = APIClient()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loading && job.isEmpty {
                    StateSkeleton(variant: .detail, rows: 5)
                } else if let failure, job.isEmpty {
                    StateView(failure: failure, size: .page) {
                        Task { await load() }
                    }
                } else {
                    if let failure {
                        StateView(failure: failure, size: .inline) {
                            Task { await load() }
                        }
                    }
                    Text((job["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackTitle)
                        .font(.title3.weight(.bold)).foregroundStyle(PxToken.textPrimary)
                    let meta = [job["company"] as? String, job["location"] as? String, salary]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty {
                        Text(meta).font(.subheadline).foregroundStyle(PxToken.textSecondary)
                    }
                    if jdText.isEmpty {
                        StateView(
                            type: .empty,
                            variant: .first,
                            size: .inline,
                            titleOverride: "还没有职位说明",
                            descOverride: "这条职位暂时没有正文。"
                        )
                    } else {
                        Text(jdText)
                            .font(.body)
                            .foregroundStyle(PxToken.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    NavigationLink {
                        JdMatchView(prefill: benchmarkText)
                    } label: {
                        Text("对标此岗")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PxToken.accent)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clearsFloatingTabBar()
        .background(PxToken.bgCanvas)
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

    private var benchmarkText: String {
        let title = (job["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackTitle
        if jdText.isEmpty { return title }
        return "\(title)\n\(jdText)"
    }

    private func load() async {
        if job.isEmpty { loading = true }
        defer { loading = false }
        do {
            var payload = try await api.jobDetail(id: jobID)
            if let nested = payload["job"] as? [String: Any] {
                payload = nested
            }
            job = payload
            failure = nil
        } catch {
            failure = .classify(error)
        }
    }
}

#Preview { CareerView().environmentObject(AuthStore()) }
