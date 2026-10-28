// MARK: - AuthStore.swift
// 登录态的唯一真源：token 存 Keychain，用户档案存内存。
// 冷启动时用 /v1/auth/profile 校验 token（与小程序 authApi.profile 相同）。401 才清掉。
import SwiftUI

@MainActor
final class AuthStore: ObservableObject {
    @Published var user: AuthUser?
    @Published private(set) var token: String?
    @Published var isBusy = false
    @Published var errorMessage: String?
    /// 登录后的一次性提示（如「已注册并登录」）
    @Published var notice: String?

    var isLoggedIn: Bool { user != nil && token != nil }

    init() {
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
        } catch let e as APIClient.APIError where e.status == 401 {
            logout()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: 登录 / 注册

    func login(email: String, password: String) async {
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "请输入邮箱和密码"
            return
        }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let (u, t) = try await APIClient().login(email: email, password: password)
            apply(user: u, token: t)
            notice = nil
        } catch let e as APIClient.APIError {
            errorMessage = e.errorDescription ?? e.message
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func register(email: String, password: String, name: String) async {
        guard email.contains("@") else {
            errorMessage = "邮箱格式不正确"
            return
        }
        guard password.count >= 8 else {
            errorMessage = "密码至少 8 位"
            return
        }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let (u, t) = try await APIClient().register(email: email, password: password, name: name)
            apply(user: u, token: t)
            notice = "账号已创建，已自动登录"
        } catch let e as APIClient.APIError {
            errorMessage = e.errorDescription ?? e.message
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func logout() {
        KeychainStore.deleteToken()
        APIClient.authToken = nil
        token = nil
        user = nil
        notice = nil
    }

    private func apply(user u: AuthUser, token t: String) {
        KeychainStore.saveToken(t)
        APIClient.authToken = t
        token = t
        user = u
    }
}
