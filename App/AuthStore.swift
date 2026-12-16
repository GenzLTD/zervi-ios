// MARK: - AuthStore.swift
// 登录态的唯一真源：token 存 Keychain，用户档案存内存。
// 隐私门通过后才用 /v1/auth/profile 校验钥匙串里的 token。401 才清掉。
import SwiftUI

@MainActor
final class AuthStore: ObservableObject {
    @Published var user: AuthUser?
    @Published private(set) var token: String?
    @Published var isBusy = false
    /// 本地输入校验。服务端和网络失败走 authFailure，不把状态码写进这句话。
    @Published var errorMessage: String?
    @Published var authFailure: PxLoadFailure?
    /// 登录后的一次性提示（如「已注册并登录」）
    @Published var notice: String?

    var isLoggedIn: Bool { user != nil && token != nil }
    private var sessionStarted = false

    /// 隐私门通过之后才恢复钥匙串并发起 `/v1/auth/profile`。未同意时不打生产请求。
    func startSession() {
        guard !sessionStarted else { return }
        sessionStarted = true
        restore()
    }

    // MARK: 冷启动恢复

    private func restore() {
        guard let saved = KeychainStore.loadToken(), !saved.isEmpty else { return }
        token = saved
        APIClient.authToken = saved
        Task { await validate() }
    }

    func validate() async {
        let api = APIClient()
        do {
            user = try await api.profile()
            authFailure = nil
        } catch let e as APIClient.APIError where e.status == 401 {
            logout()
        } catch {
            authFailure = .classify(error)
        }
    }

    // MARK: 登录 / 注册

    func login(email: String, password: String) async {
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "请输入邮箱和密码"
            authFailure = nil
            return
        }
        isBusy = true
        errorMessage = nil
        authFailure = nil
        defer { isBusy = false }
        do {
            let (u, t) = try await APIClient().login(email: email, password: password)
            apply(user: u, token: t)
            notice = nil
        } catch {
            authFailure = .classify(error)
        }
    }

    func register(email: String, password: String, name: String) async {
        guard email.contains("@") else {
            errorMessage = "邮箱格式不正确"
            authFailure = nil
            return
        }
        guard password.count >= 8 else {
            errorMessage = "密码至少 8 位"
            authFailure = nil
            return
        }
        isBusy = true
        errorMessage = nil
        authFailure = nil
        defer { isBusy = false }
        do {
            let (u, t) = try await APIClient().register(email: email, password: password, name: name)
            apply(user: u, token: t)
            notice = "账号已创建，已自动登录"
        } catch {
            authFailure = .classify(error)
        }
    }

    func logout() {
        KeychainStore.deleteToken()
        APIClient.authToken = nil
        token = nil
        user = nil
        notice = nil
        errorMessage = nil
        authFailure = nil
    }

    private func apply(user u: AuthUser, token t: String) {
        KeychainStore.saveToken(t)
        APIClient.authToken = t
        token = t
        user = u
    }
}
