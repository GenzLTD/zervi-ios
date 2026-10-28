// MARK: - AskView.swift
// 问答：POST /v1/ask，授权 ask_rag，与小程序星际问答同一条接口
import SwiftUI

struct AskView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var draft = ""
    @State private var lines: [String] = [
        "你好，探索者。我是 PlanetX 星际导航员。可以问职业、学习、生活、社交、健康或创意。"
    ]
    @State private var history: [[String: String]] = []
    @State private var busy = false
    @State private var needLogin = false
    @State private var needConsent = false

    private let api = APIClient()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            Text(line)
                                .font(.callout)
                                .foregroundStyle(index % 2 == 0 ? Color.white : Color(red: 0.78, green: 1, blue: 0.31))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding()
                }
                HStack {
                    TextField("问点什么", text: $draft)
                        .textFieldStyle(.roundedBorder)
                    Button(busy ? "…" : "发送") { send() }
                        .disabled(busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.04, blue: 0.10))
            .navigationTitle("问答")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .alert("请先登录", isPresented: $needLogin) {
                Button("好", role: .cancel) {}
            } message: {
                Text("问答要记在你的账号上。请先到「我的」登录。")
            }
            .alert(APIClient.askConsentTitle, isPresented: $needConsent) {
                Button("同意") { Task { await agree() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text(APIClient.askConsentBody)
            }
        }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task { @MainActor in
            switch await api.gateConsent(APIClient.askConsentScope, isLoggedIn: auth.isLoggedIn) {
            case .proceed:
                await perform(text)
            case .needLogin:
                needLogin = true
            case .needConsent:
                draft = text
                needConsent = true
            case .failed(let message):
                lines.append(message)
            }
        }
    }

    private func agree() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await api.grantConsent(APIClient.askConsentScope)
            await perform(text)
        } catch {
            lines.append(error.localizedDescription)
        }
    }

    private func perform(_ text: String) async {
        draft = ""
        lines.append(text)
        busy = true
        defer { busy = false }
        do {
            let resp = try await api.ask(query: text, history: history)
            let answer = (resp["answer"] as? String) ?? "没有回答"
            history.append(["role": "user", "content": text])
            history.append(["role": "assistant", "content": answer])
            lines.append(answer)
        } catch {
            lines.append(error.localizedDescription)
        }
    }
}

#Preview { AskView().environmentObject(AuthStore()) }
