// MARK: - CareerView.swift
// 求职：解析、匹配、职位库。与小程序 pages/career 同一组接口。
import SwiftUI

struct CareerView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var mode = 0
    @State private var text = ""
    @State private var result = ""
    @State private var errorText = ""
    @State private var busy = false
    @State private var jobs: [[String: Any]] = []
    @State private var needLogin = false
    @State private var needConsent = false
    private let api = APIClient()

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
                    Text("职位库").font(.headline).foregroundStyle(.white)
                    if jobs.isEmpty {
                        Text("职位库暂时是空的").font(.caption).foregroundStyle(.white.opacity(0.6))
                    } else {
                        ForEach(Array(jobs.prefix(20).enumerated()), id: \.offset) { _, job in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(job["title"] as? String ?? "未命名职位")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                Text([job["company"] as? String, job["salary_range"] as? String ?? job["salary"] as? String]
                                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.white.opacity(0.65))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding()
            }
            .background(Color.planetNight)
            .navigationTitle("求职")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .task { await loadJobs() }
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

    private func loadJobs() async {
        jobs = (try? await api.listJobs()) ?? []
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

#Preview { CareerView().environmentObject(AuthStore()) }
