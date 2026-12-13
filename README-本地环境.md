# Zervi iOS 本地开发环境指南

> Xcode 27.1 · iOS 17+ · SwiftUI · 对接本地 zervi-rust 后端（api-gateway :3333）
> 工程位置：`~/Projects/zervi-ios`

---

## 〇、机器现状（2026-10-21 实测）

| 组件 | 状态 |
|---|---|
| Xcode 27.1 (27A9275) | ✅ 已安装 |
| Swift 6.4 / iPhone 17 系列模拟器 | ✅ 可用 |
| Rust 1.99.1 + Cargo | ✅ 可用（编译 zervi-rust 用） |
| Docker 29.4.1 | ✅ 可用（跑 MySQL/Redis/Consul） |
| Zervi iOS 工程 | ✅ 本次新建于 `~/Projects/zervi-ios` |

---

## 一、工程结构

```
~/Projects/zervi-ios/
├── project.yml          # xcodegen 工程定义（改它，再重新生成 .xcodeproj）
├── Zervi.xcodeproj      # 生成的工程（可随时删除重建，不要手改）
├── App/
│   ├── ZerviApp.swift   # 入口（注入 AuthStore 到环境）
│   ├── WorkbenchView.swift  # 工作台（Hero + 功能卡 + 后端状态）
│   ├── ResumeView.swift     # 简历工坊：上传/粘贴文本 + AI 解析
│   ├── JobsView.swift       # 岗位匹配 + 职位库
│   ├── ProfileView.swift    # 我的：登录/注册 + 账号 + 我的简历
│   ├── AuthStore.swift      # 登录态（token 存 Keychain，冷启动 /v1/auth/me 校验）
│   ├── Keychain.swift       # 钥匙串读写（token 不住 UserDefaults）
│   ├── APIClient.swift      # BaseURL 从 Info.plist 读取（xcconfig 注入）
│   ├── DocumentExtractor.swift # PDF(PDFKit)/DOCX(ZIPFoundation) 本机抽取纯文本
│   ├── Theme.swift          # 色板（取自 talent-ai.com.cn 实测）
│   └── Info.plist           # ATS 本地联网豁免 + 本地网络权限声明
├── Vendor/
│   └── ZIPFoundation/   # 本地 vendored 包（.docx 解压用），构建期不联网
├── scripts/
│   └── run-backend.sh   # 一键起网关 + 简历 + 岗位三个服务
└── README-本地环境.md    # 本文档
```

**简历上传对齐 looma。** App 把 PDF / DOCX / 文本原文件交给 `POST /v1/resume/upload`（带登录 Bearer），
由 looma 的 MarkItDown 解析。粘贴文本走 `POST /v1/resume/parse`。两条路径在调用前都会先确认
「求职核心处理」授权（`jobseeker_core`），与小程序 `ensureConsent` 相同。

**为什么 ZIPFoundation 放在 `Vendor/` 而不是 SwiftPM 在线依赖？** 本机 git 到 github.com 被代理
挡住（`git ls-remote` 超时），但 `codeload.github.com` 通——所以源码用 codeload 下载后落盘，
`project.yml` 里以 `packages: ZIPFoundation: path: Vendor/ZIPFoundation` 本地路径引用。

**设计要点：后端地址不写死在代码里。** 由 `project.yml` → xcconfig → Info.plist 的 `SERVER_BASE_URL` 注入：
- Debug 和 Release 默认都是线上 looma：`https://api.szbolent.com`（与小程序 `PRODUCTION_ORIGIN` 相同）
- 登录后在「我的」打开「围坐会场」。页面地址是同一主机的 `/circle/`，入场票由 `POST /v1/auth/bridge`（`target=circle`）换取，不放进网址。
- 本机网关：在 scheme 里勾上 `SERVER_BASE_URL=http://127.0.0.1:3333`（默认关闭）。环境变量优先于 Info.plist

---

## 二、日常开发流程（三步）

```bash
# 1. 起后端（Docker Desktop 需先启动）
~/Projects/zervi-ios/scripts/run-backend.sh

# 2. 编译并装进模拟器（实测通过的命令）
xcodebuild -project ~/Projects/zervi-ios/Zervi.xcodeproj \
  -scheme Zervi -destination 'generic/platform=iOS Simulator' \
  -configuration Debug -derivedDataPath .build build

xcrun simctl boot "iPhone 17 Pro"          # 若未启动
xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/Zervi.app
xcrun simctl launch booted ltd.genz.zervi  # 输出进程号即启动成功

# 3. 在模拟器里点「探测本地后端」，看到 ✅ 即链路打通
# 注意：xcodegen 生成的工程不要手改 .xcodeproj，改 project.yml 后重新 generate
```

**关键知识：模拟器与 Mac 共享网络栈**，模拟器里的 `127.0.0.1` 就是 Mac 本机，所以 Debug 配置直连 `127.0.0.1:3333` 就能打通本地网关，不需要任何额外配置。

---

## 三、真机调试（可选，比模拟器多两步）

模拟器 `127.0.0.1` 直达；**真机的 127.0.0.1 是手机自己**，必须改用 Mac 的局域网 IP：

1. 查 Mac IP：`ipconfig getifaddr en0`（如 `192.168.1.5`）
2. 临时改地址：Xcode 顶部 **Product → Scheme → Edit Scheme → Run → Arguments → Environment Variables**，加 `SERVER_BASE_URL = http://192.168.1.5:3333`（scheme 里已预留该变量，勾选启用即可）
3. 手机与 Mac 连同一 Wi-Fi；iOS 14+ 首次访问会弹「本地网络」权限弹窗，允许即可（Info.plist 已带说明文案）
4. zsh 用户注意：本机防火墙若拦 3333 端口，在「系统设置 → 网络 → 防火墙」放行

---

## 四、后端本地启动对照

| 依赖 | 端口 | 启动方式 | 是否必需 |
|---|---|---|---|
| PostgreSQL（genzltd） | 5432 | ServBay / Docker，灌 `shared/genzltd_schema_v0.3.sql` | ✅ 登录与简历/岗位数据都要 |
| Redis | 6379 | Docker | 仅配额/缓存 |
| Consul | 8500 | Docker | 仅服务发现（本地可无） |
| api-gateway | **3333** | `scripts/run-backend.sh` | ✅ |
| resume-service | 3003 | 同上 | ✅ 简历工坊 |
| job-service | 3004 | 同上 | ✅ 岗位匹配 |

> ⚠️ 关键修正：`zervi-rust` 的业务服务连的是 **PostgreSQL**，不是 MySQL。
> 本机 ServBay 的 PG 在 **5432**（默认 5433 上并没有实例），密码 `postgres`。
> `zervi-rust/.env` 的 `DATABASE_URL` 已指向 `postgres://postgres:postgres@127.0.0.1:5432/genzltd`。

---

## 四·五、本地登录是怎么工作的（重要）

`auth-service`（:3001）是**手机号 + 短信验证码**体系，依赖 MySQL `adirp_auth`，且它自签的 token
与各业务服务的校验口径不一致 —— 所以 App 的登录不走它。

App 走 looma 的邮箱密码登录（与小程序 `createAuthApi` 同一组路径）。网关本地开发账号如果仍返回 `token`，客户端也会收下：

```
POST /v1/auth/register  {email, password, name} → {access_token, user}
POST /v1/auth/login     {email, password}       → {access_token, user}
GET  /v1/auth/profile   Bearer <access_token>   → 用户档案
POST /v1/compliance/consent/grant  {scope:"jobseeker_core"}
```

- 账号落在 **PostgreSQL `users` 表**（`email` + bcrypt `password_hash`），
  与 resume/job 服务校验身份时读的是同一张表 ⇒ token 天然被认可
- 签发的 JWT 是 **HS256 + `iss=looma`**，与 `shared/common/src/looma/auth.rs` 的
  `decode_looma` 同源同钥匙（`JWT_SECRET`），因此 `AuthMode::Required` 接口（如
  `/v1/resume/list`）能直接放行
- 开关：`zervi-rust/.env` 里的 `ZERVI_DEV_AUTH=1`
  —— **只在本机设置，生产环境必须删掉这一行**，届时切 Supabase Auth（App 侧代码零改动：
  Supabase 的 JWT 由 `SUPABASE_JWKS_URL` / `SUPABASE_JWT_SECRET` 两轨校验，客户端同样是塞 Bearer）

实测样例（绕过本机代理）：

```bash
curl --noproxy '*' -X POST http://127.0.0.1:3333/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"jason@genz.ltd","password":"zervi2026"}'
# → {"token":"eyJ...","user":{"id":"...","email":"jason@genz.ltd","name":"Jason","tier":"free","role":"user"}}

curl --noproxy '*' http://127.0.0.1:3333/v1/resume/list -H "Authorization: Bearer <token>"
# → {"resumes":[{"id":"5","title":"resume_test.txt","extracted":{...}}],"total":1}
```

登录后，App 的每个请求都会自动带上 Bearer ⇒ **在「简历」Tab 上传的简历会出现在「我的」Tab 列表里**（数据按 `owner_filter(user_id)` 隔离）。

验证后端（**必须绕过代理**，本机有 HTTP_PROXY=127.0.0.1:49445 时 curl 会被代理接管返回假错误）：

```bash
curl --noproxy '*' http://127.0.0.1:3333/health
# 期望输出: OK - API Gateway is running
```

> 已知坑：网关可独立启动（自带 /health，未注册微服务时 fallback 到 looma :5200）；
> Redis/Consul/MySQL 只有各业务微服务（3001-3007）才需要。模拟器不受本机代理变量影响。

---

## 五、签名与开发者账号（上 TestFlight/App Store 才需要）

1. Xcode → Settings → Accounts 登录 Apple ID（GenzLTD 开发者账号）
2. `project.yml` 里 `DEVELOPMENT_TEAM` 填 Team ID，重新 `xcodegen generate`
3. 真机首次调试：手机插 Mac → Xcode 信任设备 → 自动管理签名即可
4. Archive 用 Release scheme。`SERVER_BASE_URL` 已经指向 `https://api.szbolent.com`

⚠️ 注意：本地 Debug 用 `http://` + `NSAllowsLocalNetworking` **仅限开发期**。上架版本若仍走 HTTP 会被 App Store 审核关注，Release 必须全链路 HTTPS。

---

## 六、常见问题

| 症状 | 原因/解法 |
|---|---|
| App 里显示 ❌ 无法连接 | 后端没起：先跑 `scripts/run-backend.sh`，再 `curl` 验证 |
| 真机连不上，模拟器可以 | 用的是 127.0.0.1；改 scheme 环境变量为 Mac 局域网 IP |
| 改了 Info.plist 被还原 | 工程是 xcodegen 生成的，改 `project.yml` 后重新 generate |
| 启动即崩 `APIClient.swift Unexpectedly found nil` | `$(SERVER_BASE_URL)` 未展开：确认 `project.yml` 的 `configFiles` 已接入 Config.xcconfig，然后重新 generate（代码侧已加兜底，只会降级不会崩） |
| 注入的 URL 变成 `http:`（被截断） | xcconfig 里 `//` 是注释符，URL 必须写成 `http:/$()/127.0.0.1:3333` |
| xcodegen 报 `File exists` 写不进 .xcodeproj | Xcode 正开着旧工程锁住了；关闭 Xcode 里的 Zervi 或 `rm -rf Zervi.xcodeproj` 后重新 generate |
| xcodegen 未安装 | `brew install xcodegen` |
| ATS 报错（App Transport Security） | Info.plist 已含 `NSAllowsLocalNetworking`；若连远程 HTTP 需另加例外（不建议） |
| 端口 3333 被占用 | `lsof -i :3333` 找到进程 kill，或改网关配置 |
| 注册/登录返回 503 `dev_auth_disabled` | `.env` 缺 `ZERVI_DEV_AUTH=1`；或网关是在加这行**之前**启动的，重启网关 |
| 登录返回 503 `db_unavailable` | `DATABASE_URL` 没配 / PG 没起（ServBay 的 PG 在 5432） |
| 登录后 `/v1/resume/list` 仍 401 | token 与服务端 `JWT_SECRET` 不匹配；确认网关与 resume-service 读的是同一份 `.env` |
| `AuthUser is ambiguous` / 类型重复定义 | `App/` 下有编辑器临时副本（`.!12345!APIClient.swift`）被一起编译了：`rm -f App/.!*.swift`；`project.yml` 已加 `excludes` 兜底 |
| `cargo build` 报 `failed to remove file .../proc-macro2-...` | 沙箱给该文件加了 `com.apple.provenance`：`xattr -d com.apple.provenance <path>` 后再删 |
| Swift 6 报 `static property ... is not concurrency-safe` | 全局状态需显式标注：本项目用 `nonisolated(unsafe) static var authToken` |
| 选文件时 PDF/DOCX 是灰色选不中 | 早期版本 `allowedContentTypes` 只列了纯文本。现由 `DocumentExtractor.allowedContentTypes` 提供（含 `.pdf` 与 `org.openxmlformats.wordprocessingml.document`） |
| 上传 PDF 返回 422 `convert_failed` | 说明**直接把原始 PDF 字节**发了后端。正解是先在 App 侧抽文本（`DocumentExtractor.extract`），后端只收纯文本 |
| PDF 上传后提示"没有可提取的文字层" | 扫描件/图片型 PDF（PDFKit 抽不到文字层）。需要 OCR 后再传，或改用文本版简历 |
| 模拟器里 Cmd+V 粘不进 TextEditor，日志刷 `PBErrorDomain Code=13 Operation not authorized` | 模拟器剪贴板同步被系统拒绝。三个绕法：① 剪贴板有内容时点「从剪贴板读取」；② 直接点「填入示例」跑通流程；③ 模拟器菜单 I/O → Keyboard → 勾选连接硬件键盘后再 Cmd+V |
| 模拟器日志刷 `TUIPredictionViewCell ... width == 0`、`cannot add handler to 0 from 0`、`UIKBDynamicRenderFactory`、`com.apple.PointerUI` | **全是模拟器系统噪音**（键盘预测栏 / 指针 UI 服务的内部日志），与本 App 无关，不用管。判断 App 是否正常只看屏幕画面与带 `Zervi`/`Fatal` 字样的日志 |
| 大文档上传后 `status: partial`、`extracted: null` | 本机 Ollama 的 qwen 模型上下文有限，1 万字以上文档容易解析失败。链路本身是通的（文件已入库）；换 DeepSeek key 或换短文档即可 |

---

## 七、后续演进建议

1. **接 Supabase Auth**：`SUPABASE_JWKS_URL` 或 `SUPABASE_JWT_SECRET` 配到 `.env`，删掉 `ZERVI_DEV_AUTH`，App 侧无需改动（都是塞 Bearer）
2. **环境分层**：`Config-Dev.xcconfig` / `Config-Staging.xcconfig` / `Config-Prod.xcconfig`，xcodegen 多 target
3. **CI**：GitHub Actions 上 `xcodebuild test` + 后端 docker compose 联调
4. **上架**：按《Zervi-AppStore-上架文案.md》填写 App Store Connect
