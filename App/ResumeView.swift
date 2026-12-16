// MARK: - ResumeView.swift
// 简历工坊：上传简历（PDF/DOCX 本机抽取文字）或直接粘贴文本 → AI 解析
// 后端：POST /v1/resume/upload（multipart）/ POST /v1/resume/parse（JSON）
import SwiftUI
import UniformTypeIdentifiers

struct ResumeView: View {
    enum InputMode: String, CaseIterable {
        case upload = "上传文件"
        case paste = "粘贴文本"
    }

    private enum Pending {
        case upload(Data, String)
        case parse(String)
    }

    @EnvironmentObject private var auth: AuthStore
    @State private var mode: InputMode = .upload
    @State private var showImporter = false
    @State private var pastedText = ""
    @State private var busy = false
    @State private var result: String?
    @State private var errorText: String?
    @State private var convertNote: String?
    @State private var clipboardHint: String?
    @State private var needLogin = false
    @State private var needConsent = false
    @State private var pending: Pending?

    private let api = APIClient()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    modePicker
                    inputSection
                    if let convertNote { noteCard(convertNote) }
                    actionButton
                    if let errorText { errorCard(errorText) }
                    if let result { resultCard(result) }
                }
                .padding(.vertical)
            }
            .clearsFloatingTabBar()
            .background(Color(.systemGroupedBackground))
            .navigationTitle("简历工坊")
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: DocumentExtractor.allowedContentTypes) { outcome in
                handleImport(outcome)
            }
            .onChange(of: mode) { clipboardHint = nil }
            .alert("请先登录", isPresented: $needLogin) {
                Button("好", role: .cancel) {}
            } message: {
                Text("简历要记在你的账号上。请先到「我的」登录，再回来上传或解析。")
            }
            .alert(APIClient.jobseekerConsentTitle, isPresented: $needConsent) {
                Button("同意") { Task { await agreeConsent() } }
                Button("取消", role: .cancel) { pending = nil }
            } message: {
                Text(APIClient.jobseekerConsentBody)
            }
        }
    }

    private var modePicker: some View {
        Picker("方式", selection: $mode) {
            ForEach(InputMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
    }

    // MARK: 输入区

    @ViewBuilder
    private var inputSection: some View {
        switch mode {
        case .upload:
            Button { showImporter = true } label: {
                VStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.up.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(LinearGradient(colors: [.brandBlue, .brandCyan],
                                                        startPoint: .top, endPoint: .bottom))
                    Text("选择简历文件")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.inkBlue)
                    Text("支持 .txt / .md / .pdf / .docx")
                        .font(.caption)
                        .foregroundStyle(.bodyGray)
                        .multilineTextAlignment(.center)
                    Text("按原文件上传，由 looma 解析 PDF / DOCX / 文本")
                        .font(.caption2)
                        .foregroundStyle(.bodyGray.opacity(0.85))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
            }
            .padding(.horizontal)
            .shadow(color: .black.opacity(0.04), radius: 8, y: 2)

        case .paste:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("简历内容")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.inkBlue)
                    Spacer()
                    Button("填入示例") { pastedText = Self.sampleResume }
                        .font(.caption.weight(.semibold))
                    Button {
                        readClipboard()
                    } label: {
                        Label("从剪贴板读取", systemImage: "doc.on.clipboard")
                            .font(.caption.weight(.semibold))
                    }
                }

                TextEditor(text: $pastedText)
                    .font(.callout)
                    .frame(minHeight: 200)
                    .padding(8)
                    .scrollContentBackground(.hidden)
                    .background(.iceBlue, in: RoundedRectangle(cornerRadius: 10))

                if let clipboardHint {
                    Text(clipboardHint)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    Text("模拟器里若 Cmd+V 无效，可在 Mac 上复制后点上方「从剪贴板读取」；或直接「填入示例」先跑通流程")
                        .font(.caption2)
                        .foregroundStyle(.bodyGray)
                }
            }
            .padding(16)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal)
            .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
        }
    }

    private var actionButton: some View {
        Button { submit() } label: {
            HStack {
                if busy { ProgressView().tint(.white) }
                Text(busy ? "AI 解析中…（qwen2.5:7b，约 15-60 秒）" : (mode == .upload ? "选择文件并解析" : "开始 AI 解析"))
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
        }
        .background(LinearGradient(colors: [.brandBlue, .brandCyan],
                                   startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 12))
        .disabled(busy || (mode == .paste && pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        .opacity(busy ? 0.7 : 1)
        .padding(.horizontal)
    }

    // MARK: 卡片

    private func noteCard(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.brandBlue)
            Text(text)
                .font(.caption)
                .foregroundStyle(.inkBlue)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.brandBlue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message)
                .font(.caption.monospaced())
                .foregroundStyle(.bodyGray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }

    private func resultCard(_ json: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI 提取结果", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.inkBlue)
            Text(prettyJSON(json))
                .font(.caption.monospaced())
                .foregroundStyle(.inkBlue)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.iceBlue, in: RoundedRectangle(cornerRadius: 10))
                .textSelection(.enabled)
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    // MARK: 动作

    private func readClipboard() {
        // UIPasteboard 读取在 iOS 16+ 可能弹「允许粘贴」提示；被拒时给明确指引而不是静默失败
        let pb = UIPasteboard.general
        if let s = pb.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pastedText = s
            clipboardHint = nil
        } else {
            clipboardHint = "未读到剪贴板文本。系统可能拒绝了粘贴权限（PBErrorDomain 13）。请在 Mac 上复制后重试，或先点「填入示例」。"
        }
    }

    private func handleImport(_ outcome: Result<URL, Error>) {
        switch outcome {
        case .failure(let err):
            errorText = "选择文件失败：\(err.localizedDescription)"
        case .success(let url):
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let filename = url.lastPathComponent
                convertNote = "\(filename) — 原文件上传"
                submitUpload(data: data, filename: filename)
            } catch {
                convertNote = nil
                errorText = "\(error.localizedDescription)"
            }
        }
    }

    private func submit() {
        switch mode {
        case .upload: showImporter = true
        case .paste: submitParse(text: pastedText)
        }
    }

    private func submitUpload(data: Data, filename: String) {
        runGuarded(.upload(data, filename))
    }

    private func submitParse(text: String) {
        runGuarded(.parse(text))
    }

    private func runGuarded(_ action: Pending) {
        Task { @MainActor in
            switch await api.gateJobseeker(isLoggedIn: auth.isLoggedIn) {
            case .proceed:
                await perform(action)
            case .needLogin:
                needLogin = true
            case .needConsent:
                pending = action
                needConsent = true
            case .failed(let error):
                errorText = error.localizedDescription
            }
        }
    }

    private func agreeConsent() async {
        guard let action = pending else { return }
        pending = nil
        do {
            try await api.grantConsent(APIClient.jobseekerConsentScope)
            await perform(action)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func perform(_ action: Pending) async {
        busy = true; result = nil; errorText = nil
        defer { busy = false }
        do {
            switch action {
            case .upload(let data, let filename):
                result = try await api.uploadResume(fileData: data, filename: filename)
            case .parse(let text):
                result = try await api.parseResume(text: text)
            }
        } catch let e as APIClient.APIError where e.needsConsent {
            pending = action
            needConsent = true
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func prettyJSON(_ raw: String) -> String {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let s = String(data: pretty, encoding: .utf8) else { return raw }
        return s
    }

    // MARK: 示例简历（一键填，避免模拟器剪贴板不通导致流程走不下去）

    static let sampleResume = """
    张三
    男 / 28 岁 / 杭州
    手机：138-0000-0000    邮箱：zhangsan@example.com

    【教育背景】
    2016.09 - 2020.06    浙江大学    计算机科学与技术    本科

    【工作经历】
    2020.07 - 至今    蚂蚁集团    高级后端工程师
    · 负责支付网关核心链路的 Rust 微服务重构，QPS 从 8k 提升至 32k，P99 延迟下降 46%
    · 主导网关灰度发布与熔断降级方案，线上重大故障归零
    · 技术栈：Rust / Axum / Tokio / gRPC / Kubernetes / PostgreSQL

    2019.06 - 2020.06    字节跳动    后端实习生
    · 参与推荐系统特征平台建设，Python / Redis / Kafka

    【技能】
    Rust（精通）、Go、Python、分布式系统、高并发、性能优化、Docker、K8s、MySQL、PostgreSQL

    【期望】
    目标职位：高级 Rust 后端工程师 / 技术专家
    期望城市：杭州
    期望薪资：45-60K·16薪
    """
}

#Preview { ResumeView().environmentObject(AuthStore()) }
