// MARK: - APIClient.swift
// BaseURL 来自 Info.plist 的 SERVER_BASE_URL（由 xcconfig 构建设置注入）
// 注入失败（变量未展开/格式非法）时回退本地网关，绝不崩溃
import Foundation

enum APIConfig {
    /// 与小程序 `PRODUCTION_ORIGIN`、鸿蒙 `CLOUD_BASE` 相同。plist 没注入、scheme 也没覆盖时用它。
    static let productionOrigin = "https://api.szbolent.com"

    /// 编译进包的地址。scheme 环境变量优先，其次 plist，最后生产源。
    static let rawURL: String = {
        if let env = ProcessInfo.processInfo.environment["SERVER_BASE_URL"],
           !env.isEmpty, !env.contains("$("), URL(string: env)?.scheme != nil {
            return env
        }
        if let plist = Bundle.main.object(forInfoDictionaryKey: "SERVER_BASE_URL") as? String,
           !plist.isEmpty, !plist.contains("$(") {
            return plist
        }
        return productionOrigin
    }()

    /// 与鸿蒙 `local_gateway_origin` 同一含义。设置页写入后，下一请求即用这个地址。
    static let gatewayOverrideKey = "local_gateway_origin"
    /// 本机 looma，与 106 同一套实现。围坐页面不在这台机器上；云端会场用编译进包的地址。
    static let localParityOrigin = "http://127.0.0.1:5200"
    /// 终端机联调网关。只在设置页显式写入时使用。
    static let localTerminalOrigin = "http://127.0.0.1:3333"

    /// 开关打开才是本机 looma。没有覆盖时，看编译进包的地址是不是本机。
    static var usesLocalTerminal: Bool {
        if let override = gatewayOverride {
            return override == localParityOrigin
        }
        return isLocal
    }

    static var gatewayOverride: String? {
        get {
            let value = UserDefaults.standard.string(forKey: gatewayOverrideKey) ?? ""
            return value.isEmpty ? nil : value
        }
        set {
            let value = newValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if value.isEmpty {
                UserDefaults.standard.removeObject(forKey: gatewayOverrideKey)
            } else {
                UserDefaults.standard.set(value, forKey: gatewayOverrideKey)
            }
        }
    }

    static var baseURL: URL {
        if let override = gatewayOverride, let url = URL(string: override), url.scheme != nil, url.host != nil {
            return url
        }
        return URL(string: rawURL).flatMap { $0.scheme == nil ? nil : $0 }
            ?? URL(string: productionOrigin)!
    }

    static var isLocal: Bool {
        ["127.0.0.1", "localhost"].contains(baseURL.host ?? "")
    }

    /// 当前请求是不是云端会场。临时地址（例如旧隧道）不算。
    static var isCloudVenue: Bool {
        guard let cloud = URL(string: productionOrigin) else { return false }
        return sameOrigin(baseURL, cloud)
    }

    /// 写入下一台主机。主机没变时返回 false，不取消进行中的请求。
    @discardableResult
    static func applyGateway(_ origin: String?) -> Bool {
        let before = baseURL
        let trimmed = origin?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            gatewayOverride = nil
        } else {
            guard let url = URL(string: trimmed), url.scheme != nil, url.host != nil else { return false }
            gatewayOverride = trimmed
        }
        let after = baseURL
        guard !sameOrigin(before, after) else { return false }
        cancelTasks(aimedAt: before)
        return true
    }

    static func sameOrigin(_ lhs: URL, _ rhs: URL) -> Bool {
        func port(_ url: URL) -> Int {
            if let value = url.port { return value }
            switch url.scheme?.lowercased() {
            case "https": return 443
            case "http": return 80
            default: return -1
            }
        }
        return lhs.scheme?.lowercased() == rhs.scheme?.lowercased()
            && lhs.host?.lowercased() == rhs.host?.lowercased()
            && port(lhs) == port(rhs)
    }

    /// 切走之后，还打在旧主机上的请求作废，避免旧令牌继续送出去。
    private static func cancelTasks(aimedAt previous: URL) {
        URLSession.shared.getAllTasks { tasks in
            for task in tasks {
                guard let url = task.originalRequest?.url, sameOrigin(url, previous) else { continue }
                task.cancel()
            }
        }
    }
}

/// 登录凭证。字段对齐 looma `233e2ca` 的 user / `/v1/auth/profile`
/// （与小程序 `authApi.profile()` 同一份档案；邮箱可空，微信账号经常没有邮箱）。
struct AuthUser: Codable, Identifiable {
    let id: String
    let email: String
    let name: String
    let tier: String
    let role: String

    enum CodingKeys: String, CodingKey {
        case id, email, name, tier, role
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        tier = try c.decodeIfPresent(String.self, forKey: .tier) ?? "free"
        role = try c.decodeIfPresent(String.self, forKey: .role) ?? "user"
    }
}

struct APIClient {
    /// 当前登录态 token；登录后由 AuthStore 写入，所有请求自动携带。
    ///
    /// 这是全局单例式的：因为 token 是**整个 App 一份**的会话凭证，
    /// 逐层传参会污染每个 View 的构造签名，得不偿失。
    ///
    /// `nonisolated(unsafe)` 是 Swift 6 下对「受控单写点全局状态」的显式声明：
    /// 唯一写入方是 @MainActor 的 AuthStore（登录/登出/恢复），
    /// 读取方只在构造 URLRequest 时取值，不存在跨线程读写竞争。
    nonisolated(unsafe) static var authToken: String?

    /// 通用错误：带服务端 error code、message，以及合规门禁要求的 scope
    struct APIError: LocalizedError {
        let status: Int
        let code: String
        let message: String
        let requiredScope: String?
        var errorDescription: String? { "[\(status)] \(message)" }
        var needsConsent: Bool { status == 403 && code == "consent_required" }
    }

    private struct ErrBody: Decodable {
        let error: String?
        let message: String?
        let required_scope: String?
    }

    /// 与小程序 `CONSENT_SCOPE_LABELS.jobseeker_core` 同一条授权。
    static let jobseekerConsentScope = "jobseeker_core"
    static let jobseekerConsentTitle = "需要授权：求职核心处理"
    static let jobseekerConsentBody =
        "允许为完成求职匹配而处理您的简历：上传与解析、结构化提取、与职位匹配评分，以及将匹配结果保存为报告供您本人查看。数据会按业务必要范围存储，可随时撤回。"
    /// 与 Web SaaS `ensureConsent("credit_query")` 同一条授权。
    static let creditConsentScope = "credit_query"
    static let creditConsentTitle = "需要授权：企业风险查询"
    static let creditConsentBody = "允许基于企业名称查询工商与风险信息（优先企查查；不可用时可能降级为 AI 参考评估），用于岗位旁的企业风险参考，非正式个人征信报告。"
    static let askConsentScope = "ask_rag"
    static let askConsentTitle = "需要授权：AI 知识库问答"
    static let askConsentBody = "允许将您的问题发送至 AI 知识库助手，可能结合检索片段生成回答。"

    /// POST /v1/resume/upload —— multipart，字段名 `file`。
    /// looma 接受 pdf/docx/txt，并按登录用户归档；请求必须带 Bearer。
    func uploadResume(fileData: Data, filename: String) async throws -> String {
        let boundary = "zervi-\(UUID().uuidString)"
        var req = URLRequest(url: APIConfig.baseURL.appendingPathComponent("/v1/resume/upload"))
        req.httpMethod = "POST"
        req.timeoutInterval = 300
        attachAuth(&req)
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(Self.mimeType(for: filename))\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        req.httpBody = body

        return try await send(req)
    }

    private static func mimeType(for filename: String) -> String {
        switch (filename as NSString).pathExtension.lowercased() {
        case "pdf": return "application/pdf"
        case "docx": return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        case "doc": return "application/msword"
        case "md": return "text/markdown"
        default: return "text/plain"
        }
    }

    /// POST /v1/resume/parse —— 文本直接解析
    func parseResume(text: String) async throws -> String {
        var req = URLRequest(url: APIConfig.baseURL.appendingPathComponent("/v1/resume/parse"))
        req.httpMethod = "POST"
        req.timeoutInterval = 300
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        attachAuth(&req)
        req.httpBody = try JSONSerialization.data(withJSONObject: ["text": text])

        return try await send(req)
    }

    /// GET /v1/jobs/:id —— 与小程序 careerApi.jobDetail 相同。
    func jobDetail(id: String) async throws -> [String: Any] {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        var req = URLRequest(url: APIConfig.baseURL.appendingPathComponent("/v1/jobs/\(encoded)"))
        req.timeoutInterval = 20
        attachAuth(&req)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    /// GET /v1/jobs/list 的一页。106（looma，2026-12-12）默认 page=1、page_size=50、上限 100，
    /// `total` 是全库计数，`has_more` 表示后面还有页。没有 `page` 字段的响应（本机 job-service）视为整表。
    struct JobListPage {
        var jobs: [[String: Any]]
        var total: Int
        var page: Int
        var hasMore: Bool
    }

    /// 全库撮合（fair_match.v1）或本机库内检索的响应。106 在无 job_id / job_description 时走漏斗，
    /// 并带回 report_id 与 funnel；本机网关只回 matches。
    struct LibraryMatchResult {
        var matches: [[String: Any]]
        var totalEvaluated: Int
        var reportId: String
        var funnelSummary: String
    }

    /// GET /v1/jobs/list —— 职位库，按 106 的 page/page_size 取一页。
    func listJobs(page: Int = 1, pageSize: Int = 50) async throws -> JobListPage {
        let safePage = max(1, page)
        let safeSize = min(100, max(1, pageSize))
        guard var components = URLComponents(
            url: APIConfig.baseURL.appendingPathComponent("/v1/jobs/list"),
            resolvingAgainstBaseURL: false
        ) else {
            throw APIError(status: -1, code: "bad_url", message: "职位列表地址无效", requiredScope: nil)
        }
        components.queryItems = [
            URLQueryItem(name: "page", value: String(safePage)),
            URLQueryItem(name: "page_size", value: String(safeSize)),
        ]
        guard let url = components.url else {
            throw APIError(status: -1, code: "bad_url", message: "职位列表地址无效", requiredScope: nil)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        attachAuth(&req)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw apiError(code: code, data: data)
        }
        let obj = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let jobs = obj["jobs"] as? [[String: Any]] ?? []
        let total = Self.jsonInt(obj["total"]) ?? jobs.count
        let pageNum = Self.jsonInt(obj["page"]) ?? safePage
        let hasMore: Bool
        if obj["page"] == nil && obj["has_more"] == nil {
            hasMore = false
        } else if let flag = Self.jsonBool(obj["has_more"]) {
            hasMore = flag
        } else {
            hasMore = pageNum * safeSize < total
        }
        return JobListPage(jobs: jobs, total: total, page: pageNum, hasMore: hasMore)
    }

    struct SeekingWindow: Identifiable, Equatable {
        var id: String
        var name: String
        var eventId: String?
    }

    /// 个人求职期不带 eventId。招聘会场次把 eventId 交给服务端校验。
    func startSeekingSession(eventId: String? = nil) async {
        var body: [String: Any] = [:]
        if let eventId, !eventId.isEmpty { body["event_id"] = eventId }
        _ = try? await object(path: "/v1/jobs/seeking/start", method: "POST", body: body)
    }

    func seekingWindows() async -> [SeekingWindow] {
        var windows = [SeekingWindow(id: "personal", name: "个人求职期", eventId: nil)]
        guard let obj = try? await object(path: "/v1/jobs/seeking/windows", method: "GET", body: nil),
              let rows = obj["windows"] as? [[String: Any]] else {
            return windows
        }
        windows = rows.compactMap { row in
            let name = row["name"] as? String ?? ""
            guard !name.isEmpty else { return nil }
            let eventId = row["event_id"] as? String
            let id = (eventId?.isEmpty == false) ? eventId! : "personal"
            return SeekingWindow(id: id, name: name, eventId: eventId)
        }
        if windows.isEmpty {
            windows = [SeekingWindow(id: "personal", name: "个人求职期", eventId: nil)]
        }
        return windows
    }

    /// 离开匹配页就结束会话。
    func stopSeekingSession() async {
        _ = try? await object(path: "/v1/jobs/seeking/stop", method: "POST", body: [:])
    }

    /// POST /v1/jobs/match —— 只传简历正文时，106 进入 fair_match.v1（登录 + 漏斗），本机网关仍做库内检索。
    func matchJobs(resumeText: String) async throws -> LibraryMatchResult {
        var req = URLRequest(url: APIConfig.baseURL.appendingPathComponent("/v1/jobs/match"))
        req.httpMethod = "POST"
        req.timeoutInterval = 300
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        attachAuth(&req)
        req.httpBody = try JSONSerialization.data(withJSONObject: ["resume_text": resumeText])

        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw apiError(code: code, data: data)
        }
        let obj = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        return Self.libraryMatchResult(obj)
    }

    /// POST /v1/jobs/match —— 单岗对标。106 用 resume_id 取简历全文，有 job_description 时不进 fair 撮合。
    /// 云端 looma 没有 /v1/jobs/jd-match 与 /v1/jobs/jd-deep-match。
    func matchResumeToJob(
        resumeId: String,
        jobDescription: String,
        jobTitle: String = "",
        jobCompany: String = "",
        jobLocation: String = "",
        jobSalaryRange: String = ""
    ) async throws -> [String: Any] {
        var body: [String: Any] = [
            "resume_id": resumeId,
            "job_description": jobDescription,
        ]
        if !jobTitle.isEmpty { body["job_title"] = jobTitle }
        if !jobCompany.isEmpty { body["job_company"] = jobCompany }
        if !jobLocation.isEmpty { body["job_location"] = jobLocation }
        if !jobSalaryRange.isEmpty { body["job_salary_range"] = jobSalaryRange }
        return try await object(path: "/v1/jobs/match", method: "POST", body: body, timeout: 300)
    }

    private static func libraryMatchResult(_ obj: [String: Any]) -> LibraryMatchResult {
        let matches = obj["matches"] as? [[String: Any]] ?? []
        let total = jsonInt(obj["total_evaluated"]) ?? matches.count
        let reportId = (obj["report_id"] as? String) ?? ""
        var funnelSummary = ""
        if let funnel = obj["funnel"] as? [String: Any] {
            let hard = jsonInt(funnel["hard_filtered"]) ?? total
            let pre = jsonInt(funnel["pre_ranked"]) ?? 0
            let scored = jsonInt(funnel["llm_scored"]) ?? total
            funnelSummary = "筛选 \(hard) · 预排 \(pre) · 精评 \(scored)"
        }
        return LibraryMatchResult(
            matches: matches,
            totalEvaluated: total,
            reportId: reportId,
            funnelSummary: funnelSummary
        )
    }

    private static func jsonInt(_ value: Any?) -> Int? {
        switch value {
        case let n as Int: return n
        case let n as NSNumber: return n.intValue
        default: return nil
        }
    }

    private static func jsonBool(_ value: Any?) -> Bool? {
        switch value {
        case let b as Bool: return b
        case let n as NSNumber: return n.boolValue
        default: return nil
        }
    }

    private func send(_ req: URLRequest) async throws -> String {
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private func apiError(code: Int, data: Data) -> APIError {
        let body = try? JSONDecoder().decode(ErrBody.self, from: data)
        let msg = body?.message ?? Self.plainError(code: code, data: data)
        return APIError(status: code, code: body?.error ?? "", message: msg, requiredScope: body?.required_scope)
    }

    /// nginx 超时回的是 HTML。不要把网页源码贴进对话。
    private static func plainError(code: Int, data: Data) -> String {
        let text = String(data: data.prefix(200), encoding: .utf8) ?? ""
        let head = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if code == 504 || code == 502 || head.hasPrefix("<") || head.contains("<html") {
            return "服务暂时没有回应，请稍后再试"
        }
        return text.isEmpty ? "未知错误" : text
    }

    // MARK: - 登录态

    /// 给请求挂上 Bearer token（未登录时保持匿名，服务端按 Optional auth 处理）
    private func attachAuth(_ req: inout URLRequest) {
        if let token = APIClient.authToken, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    // MARK: - 账号（本地开发账号体系 /v1/auth/*）

    private func authRequest(_ path: String,
                             method: String = "GET",
                             body: [String: Any]? = nil) throws -> URLRequest {
        var req = URLRequest(url: APIConfig.baseURL.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = 20
        attachAuth(&req)
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    /// looma 登录体是 `access_token`（小程序同样只认这个字段）。
    /// 网关本地开发账号仍回 `token`，两边都收下。
    private func decodeAuth(_ data: Data) throws -> (AuthUser, String) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = (obj["access_token"] as? String) ?? (obj["token"] as? String),
              !token.isEmpty,
              let userDict = obj["user"] as? [String: Any],
              let userData = try? JSONSerialization.data(withJSONObject: userDict)
        else {
            throw APIError(status: -1, code: "bad_auth_body", message: "登录响应格式异常", requiredScope: nil)
        }
        return (try JSONDecoder().decode(AuthUser.self, from: userData), token)
    }

    /// POST /v1/auth/login
    func login(email: String, password: String) async throws -> (AuthUser, String) {
        var req = try authRequest("/v1/auth/login", method: "POST",
                                  body: ["email": email, "password": password])
        req.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        return try decodeAuth(data)
    }

    /// POST /v1/auth/register —— 注册成功即返回 token
    func register(email: String, password: String, name: String) async throws -> (AuthUser, String) {
        var req = try authRequest("/v1/auth/register", method: "POST",
                                  body: ["email": email, "password": password, "name": name])
        req.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        return try decodeAuth(data)
    }

    /// GET /v1/auth/profile —— 冷启动校验，与小程序 `authApi.profile()` 同一路径。
    func profile() async throws -> AuthUser {
        let req = try authRequest("/v1/auth/profile")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        return try JSONDecoder().decode(AuthUser.self, from: data)
    }

    /// GET /v1/compliance/consent/status — 看某个 scope 是否已授予。
    /// 这台主机没有授权接口（404）时不能当成已允许，否则本机和云端的门禁会对不上。
    func consentGranted(_ scope: String) async throws -> Bool {
        let req = try authRequest("/v1/compliance/consent/status")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 {
            throw APIError(status: 404, code: "consent_unavailable",
                           message: "这台主机没有授权接口，不能把未查询到的授权当成已允许。",
                           requiredScope: scope)
        }
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = obj["status"] as? [String: Any] else {
            return false
        }
        if let flag = status[scope] as? Bool { return flag }
        if let flag = status[scope] as? NSNumber { return flag.boolValue }
        return false
    }

    enum ConsentGate {
        case proceed
        case needLogin
        case needConsent
        case failed(Error)
    }

    /// 敏感动作前的门禁，对齐小程序 `ensureConsent`。
    func gateConsent(_ scope: String, isLoggedIn: Bool) async -> ConsentGate {
        guard isLoggedIn else { return .needLogin }
        do {
            if try await consentGranted(scope) { return .proceed }
            return .needConsent
        } catch {
            return .failed(error)
        }
    }

    /// 简历解析、上传、岗位匹配前的门禁。
    func gateJobseeker(isLoggedIn: Bool) async -> ConsentGate {
        await gateConsent(Self.jobseekerConsentScope, isLoggedIn: isLoggedIn)
    }

    /// GET /v1/game/profile — 母舰等级与任务，与小程序 gameApi.getProfile 相同。
    func gameProfile() async throws -> [String: Any] {
        let req = try authRequest("/v1/game/profile")
        let raw = try await send(req)
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    /// POST /v1/ask — 与小程序 askApi.ask 相同。
    func ask(query: String, history: [[String: String]]) async throws -> [String: Any] {
        var req = try authRequest("/v1/ask", method: "POST", body: [
            "query": query,
            "session_history": history,
        ])
        req.timeoutInterval = 120
        let raw = try await send(req)
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    /// POST /v1/credit/check-company — 与 Web SaaS `creditApi.checkCompany` 相同。
    func checkCompany(_ name: String) async throws -> [String: Any] {
        let req = try authRequest("/v1/credit/check-company", method: "POST",
                                  body: ["company_name": name])
        let raw = try await send(req)
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    /// GET /v1/compliance/consent/status
    func consentStatus() async throws -> [String: Bool] {
        let obj = try await object(path: "/v1/compliance/consent/status")
        let status = obj["status"] as? [String: Any] ?? [:]
        var map: [String: Bool] = [:]
        for (key, value) in status {
            if let flag = value as? Bool {
                map[key] = flag
            } else if let number = value as? NSNumber {
                map[key] = number.boolValue
            }
        }
        return map
    }

    /// POST /v1/account/delete — 服务端匿名化当前账号。成功体为 `{"ok":true,"deleted":true}`。
    func deleteAccount() async throws {
        let req = try authRequest("/v1/account/delete", method: "POST")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
    }

    /// POST /v1/compliance/consent/revoke { scope }
    func revokeConsent(_ scope: String) async throws {
        _ = try await object(path: "/v1/compliance/consent/revoke", method: "POST", body: ["scope": scope])
    }

    /// POST /v1/compliance/consent/grant { scope } — 与小程序 `complianceApi.grant` 相同。
    func grantConsent(_ scope: String) async throws {
        let req = try authRequest("/v1/compliance/consent/grant", method: "POST",
                                  body: ["scope": scope])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
    }

    // MARK: - 我的简历（Required auth）

    /// GET /v1/resume/list —— 只返回当前登录用户的简历
    func listMyResumes() async throws -> [[String: Any]] {
        let req = try authRequest("/v1/resume/list")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let resumes = obj["resumes"] as? [[String: Any]]
        else { return [] }
        return resumes
    }

    /// GET /v1/resume/list 的 total。我的页用它显示「简历 N」。
    func myResumeTotal() async throws -> Int {
        let obj = try await object(path: "/v1/resume/list")
        if let total = obj["total"] as? NSNumber { return total.intValue }
        if let total = obj["total"] as? Int { return total }
        return (obj["resumes"] as? [Any])?.count ?? 0
    }

    /// GET /v1/job-posts — 当前账号自己发布的职位。免费档 403。
    func listMyJobPosts() async throws -> (posts: [[String: Any]], count: Int, limit: Int?) {
        let req = try authRequest("/v1/job-posts")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw apiError(code: code, data: data) }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ([], 0, nil)
        }
        let posts = obj["job_posts"] as? [[String: Any]] ?? []
        let count = (obj["count"] as? NSNumber)?.intValue ?? posts.count
        let limit = (obj["limit"] as? NSNumber)?.intValue
        return (posts, count, limit)
    }

    func object(path: String, method: String = "GET", body: [String: Any]? = nil, timeout: TimeInterval = 20) async throws -> [String: Any] {
        let url = URL(string: path, relativeTo: APIConfig.baseURL)?.absoluteURL
            ?? APIConfig.baseURL.appendingPathComponent(path)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        attachAuth(&req)
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let raw = try await send(req)
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    /// 用当前登录 JWT 换一张会场票。内核只认这张 HS256，不认 looma 登录票。
    func circleEntryToken() async throws -> String {
        let obj = try await object(path: "/v1/auth/bridge", method: "POST", body: ["target": "circle"])
        guard let token = obj["circle_token"] as? String,
              token.range(of: #"^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$"#,
                          options: .regularExpression) != nil
        else {
            throw APIError(status: 0, code: "bridge", message: "会场入场票没有签发", requiredScope: nil)
        }
        return token
    }

    /// 展示用人民币档，与小程序 `STATIC_CN_PLANS` 同一份名字和价格。
    /// 不请求 `/v1/payment/plans?region=CN`：CN 主机对该查询返回 403 region_not_supported。
    static let cnDisplayPlans: [(tier: String, name: String, price: Int, features: [String], upgradable: Bool)] = [
        ("free", "免费版", 0, ["人格测评（基础）", "基础职位匹配", "每日 3 次简历解析"], false),
        ("supporter", "支持者版", 29, ["进阶职位匹配", "无限简历解析", "每日 100 次 AI 对话", "PlanetX 支持者徽章"], true),
        ("pro", "专业版", 99, ["支持者全部功能", "完整职位匹配", "无限 AI 对话", "进阶数据分析", "优先客服支持"], true),
    ]

    func createFleet(name: String) async throws -> [String: Any] {
        try await object(path: "/v1/game/fleet/create", method: "POST", body: ["name": name])
    }

    func joinFleet(code: String) async throws -> [String: Any] {
        try await object(path: "/v1/game/fleet/join", method: "POST", body: ["invite_code": code])
    }

    func completeMission(id: String, xp: Int) async throws -> [String: Any] {
        try await object(path: "/v1/game/mission-complete", method: "POST", body: [
            "mission_id": id,
            "xp_reward": xp,
        ])
    }

    func syncIdentity(_ identity: String) async throws -> [String: Any] {
        try await object(path: "/v1/game/profile-sync", method: "POST", body: ["identity": identity])
    }

    func syncPersonality(name: String, detail: String) async throws -> [String: Any] {
        try await object(path: "/v1/game/profile-sync", method: "POST", body: [
            "personality_type": name,
            "personality_detail": detail,
        ])
    }

    func fleetMatch() async throws -> [String: Any] {
        try await object(path: "/v1/game/match", method: "POST", body: ["personalize": false])
    }

    /// POST /v1/narrative/start — 与小程序 narrativeApi.start 相同。
    func narrativeStart(domain: String) async throws -> String {
        let obj = try await object(path: "/v1/narrative/start", method: "POST", body: ["domain": domain], timeout: 60)
        return obj["session_id"] as? String ?? ""
    }

    func narrativeEvent(sessionId: String, type: String, domain: String, choice: String?) async throws {
        var body: [String: Any] = [
            "session_id": sessionId,
            "event_type": type,
            "domain": domain,
        ]
        if let choice { body["choice"] = choice }
        _ = try await object(path: "/v1/narrative/event", method: "POST", body: body)
    }

    func narrativeEnd(sessionId: String, durationSeconds: Int) async throws {
        _ = try await object(path: "/v1/narrative/end", method: "POST", body: [
            "session_id": sessionId,
            "completed": true,
            "duration_seconds": durationSeconds,
        ])
    }

    /// POST /v1/narrative/engine/act1/init
    func act1Init(sessionId: String, domain: String) async throws -> [String: Any] {
        try await object(path: "/v1/narrative/engine/act1/init", method: "POST", body: [
            "session_id": sessionId,
            "domain": domain,
        ], timeout: 60)
    }

    /// POST /v1/narrative/engine/act1/advance
    func act1Advance(sessionId: String) async throws -> [String: Any] {
        try await object(path: "/v1/narrative/engine/act1/advance", method: "POST", body: [
            "session_id": sessionId,
        ], timeout: 60)
    }

    /// POST /v1/narrative/engine/act1/choice
    func act1Choice(sessionId: String, index: Int) async throws -> [String: Any] {
        try await object(path: "/v1/narrative/engine/act1/choice", method: "POST", body: [
            "session_id": sessionId,
            "choice_index": index,
        ], timeout: 60)
    }

    /// GET /v1/referral/my-codes。没有码时 POST /v1/referral/create。
    func referralCampaignCode() async throws -> String {
        let mine = try await object(path: "/v1/referral/my-codes")
        let codes = mine["codes"] as? [[String: Any]] ?? []
        if let code = codes.first?["code"] as? String, !code.isEmpty { return code }
        let created = try await object(path: "/v1/referral/create", method: "POST", body: ["purpose": "referral"])
        return created["code"] as? String ?? ""
    }

    /// GET /v1/timeline/events
    func timelineEvents(limit: Int = 50, kind: String? = nil) async throws -> [[String: Any]] {
        var path = "/v1/timeline/events?limit=\(limit)"
        if let kind, !kind.isEmpty {
            path += "&kind=\(kind.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? kind)"
        }
        let obj = try await object(path: path)
        return obj["items"] as? [[String: Any]] ?? obj["events"] as? [[String: Any]] ?? []
    }

    /// POST /v1/timeline/events
    func createTimelineEvent(kind: String, title: String, summary: String, payload: [String: Any]) async throws {
        _ = try await object(path: "/v1/timeline/events", method: "POST", body: [
            "event_kind": kind,
            "title": title,
            "summary": summary,
            "payload": payload,
        ])
    }

    /// POST /v1/jobs/parse
    func parseJobDescription(_ text: String) async throws -> [String: Any] {
        let obj = try await object(path: "/v1/jobs/parse", method: "POST", body: ["text": text], timeout: 60)
        return obj["parsed"] as? [String: Any] ?? obj
    }

    /// GET /v1/trust/attestations
    func trustAttestations() async throws -> [[String: Any]] {
        let obj = try await object(path: "/v1/trust/attestations")
        return obj["attestations"] as? [[String: Any]] ?? []
    }

    func health() async -> String {
        // 依次探测网关常见健康检查路径
        let paths = ["/health", "/api/v1/health", "/"]
        for p in paths {
            var req = URLRequest(url: APIConfig.baseURL.appendingPathComponent(p))
            req.timeoutInterval = 3
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode < 500 {
                let body = String(data: data.prefix(200), encoding: .utf8) ?? ""
                return "✅ \(APIConfig.baseURL)\(p) → HTTP \(http.statusCode)\n\(body)"
            }
        }
        return "❌ 无法连接 \(APIConfig.baseURL)\n请确认本地后端已启动：scripts/run-backend.sh"
    }
}
