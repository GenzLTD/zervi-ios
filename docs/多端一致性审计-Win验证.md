# 多端一致性审计 · Mac 反馈（转 Win）

- 回填时间：2026-11-02 11:33（UTC+8）
- 对照：Win `多端一致性审计-Win验证(2).md`、`mac-multi-shell-coord.md`
- 账号：`347399@qq.com`（密码不入库）
- 用户：`5357e927-6085-4441-a15b-3560c62af114`，`free`
- 主机：`https://api.genz.ltd`
- 下文 §2–§4 是上午的过程记录。与本节冲突时，以本节为准。

## 0. 请 Win 收的当前结论

| 项 | 结论 |
|---|---|
| iOS 仓钉 | `GenzLTD/zervi-ios` `main` **`ac5bca4`**，`0.1.0`（build 1），`ltd.genz.zervi` |
| iOS 模拟器母舰 | **已勾。** 11:22，iPhone 18 Pro / iOS 27.0。显示名「探索者」（姓名为空的占位）、`舰队舰长 · 组队模式`、Lv.1 · 80 XP。人格测试、发送星际信号已完成；组建 3 人舰队待完成；首次星际匹配未解锁。底栏母舰 / 问答 / 求职 / 我的 |
| 鸿蒙仓钉 | Mac 本地、GitHub `origin/main`、Win 记录都是 **`c689a36`**。版本 `1.0.0`，versionCode `1000000`，包名 `com.szbolent.planetx`。远端没有比这更新的提交，无需再拉 |
| 鸿蒙真机登录 | **已勾。** 11:27，「我的」为 `347399@qq.com`、免费版、简历 0、积分 0、报告 0，底栏四字相同，有「合伙人 → 我发布的职位」。这张图没有打开「母舰」 |
| 微信 | 源码钉 `GenzLTD/planetx-miniprogram` **`341b457`**，AppID `wx842b6837e6898789`。开发者工具里的同一用户 **未点** |
| 11:02 登录态 | `GET /v1/game/profile` 200、4.3 秒：Lv.1、80 XP、`captain`、`星云艺术家`、`team_size=0`。职位库重试后 22 条。`GET /v1/job-posts` 403，需 supporter。`GET /health` 的 `git_commit` 为 `f3cde010c82d2b3438cbd170e8d41f9af63f9784`，与 Win 的 `f3cde01…` 相同 |
| Genzer-Terminal | 按 Win 验证(2)，不在本次 Mac 验收范围 |

仍开放：微信开发者工具里核对这个 user id；鸿蒙真机「母舰」是否仍是测评页（源码是，11:27 的画面停在「我的」）。

## 1. 三端版本（本次验收钉）

| 端 | 仓 | 钉 | 是否验收 | 版本 / 标识 |
|---|---|---|---|---|
| iOS | `GenzLTD/zervi-ios` `main` | **`ac5bca4`** | 必做 | `0.1.0`（build `1`），包名 `ltd.genz.zervi` |
| 鸿蒙 | `GenzLTD/PlanetX-harmony` `main` | **`c689a36`** | 必做 | `1.0.0`（versionCode `1000000`），包名 `com.szbolent.planetx` |
| 微信 | `GenzLTD/planetx-miniprogram` `main` | **`341b457`** | 按 Win 清单为可选；本次已做源码对齐 | `packages/miniprogram` `1.0.0`，AppID `wx842b6837e6898789` |
| 旧壳 | Gitee `planex-miniprogram` | — | **不验** | 归档。不再使用 `login-supabase` / Supabase |

本地已核对：

- `~/Projects/zervi-ios` HEAD = `ac5bca4`
- `~/Projects/PlanetX-harmony` HEAD = `c689a36`
- `~/Projects/planetx-miniprogram` 本次按 `origin/main` 克隆，HEAD = `341b457`

微信 tip：Win 本机见过 P0 `6ff1cc1` 与 `origin/main` `341b457`。`6ff1cc1` 是 `341b457` 的祖先（落后 7 个提交，经 PR #15 已进 main），不是分叉头。产品钉取 **`341b457`**（`feat: 合伙人看板读取当前账号的职位列表`），与 iOS `ac5bca4` 的只读合伙人看板同一口径。

## 2. 登录态 API（Mac 复测）

用户 `5357e927-6085-4441-a15b-3560c62af114`，档位 `free`。`POST /v1/auth/login` 200，约 2.8–5.1 秒。

| 请求 | 10:05 复测 | 对照今早 09:21 |
|---|---|---|
| `GET /v1/auth/profile` | 200，1.5 秒，同一 id / `free` / 姓名空 | 同 |
| `GET /v1/game/profile` | **超时**（客户端 25 秒，实测约 28 秒无正文） | 40 秒、91 秒均超时 |
| `GET /v1/game/fleet/mine` | 200，1.5 秒，`team_size=0`，`fleet=null`，`not in any fleet` | 同 |
| `GET /v1/compliance/consent/status` | 200。`ask_rag=true`。`jobseeker_core`、`resume_parse`、`resume_upload`、`job_match` 均为 false | 同 |
| `GET /v1/resume/list` | 200，0 条 | 同 |
| `GET /v1/jobs/list` | 10:05 在 25 秒超时；**10:07 重试 200，5.1 秒，22 条** | 200，22 条 |
| `GET /v1/job-posts` | 10:05 超时；10:07 TLS 握手 40 秒超时，没有新的 HTTP 状态 | 09:21 为 **403**，`Requires tier 'supporter' or above` |
| `GET /v1/quota` | 200，2.4 秒，`free`。`job_match` 5/0，`ask` 30/0，`resume_parse` 3/0，`rag` 10/0 | 200，`free` |

上表是 10:05 的读数。10:25 起 `GET /v1/game/profile` 已在 20 秒内返回，11:22 模拟器母舰已画出 Lv.1 · 80 XP。不要再用「母舰会加载失败」描述当前状态。

## 3. 三端壳对齐（源码，按第 1 节的钉）

| 能力 | iOS `ac5bca4` | 鸿蒙 `c689a36` | 微信 `341b457` |
|---|---|---|---|
| 生产源 | `https://api.genz.ltd` | 同 | 同。`USE_LOCAL_GATEWAY=false` |
| 登录 | 邮箱 `/v1/auth/login` | 邮箱，另加华为 `/v1/auth/huawei` | 冷启动 `wx.login` → `/v1/auth/wechat`。邮箱在授权页走 `/v1/auth/bind`，不是独立邮箱登录，也不是 `login-supabase` |
| 底栏 | 母舰 / 问答 / 求职 / 我的 | 同四字 | 同四字（自定义 tabBar） |
| 母舰 | 任务、舰队、档案。数据来自 `/v1/game/profile` | **测评页**，不是任务板 | 与 iOS 同构：任务 XP 50/80/40/30，舰队，`gameApi.getProfile()` |
| 问答 | `/v1/ask`，先要 `ask_rag` | `/v1/ask`，无授权门 | `/v1/ask`，先要 `ask_rag` |
| 求职 | 解析 + 匹配，先要 `jobseeker_core` | 职位列表；简历只拉列表 | 求职页先要 `jobseeker_core` |
| 简历列表 | 有，当前 0 条 | 有，当前 0 条 | 有列表页 |
| 合伙人 | 「我的」只读看板，不能发布 | 有发岗页 | 「我的」只读看板。403 显示付费关闭。发布、修改、下架不开放 |
| 付费 | 展示档位，不开放支付 | 积分等菜单无完整支付 | 定价页文案：「本版本不开放付费」 |

这个账号在 iOS 与鸿蒙用邮箱是同一个 Looma 用户。微信要进同一个用户，必须在开发者工具或真机里用微信登录后再绑定该邮箱。Mac 本机没有跑微信开发者工具，**没有**在小程序 UI 里核对到这个 user id。

## 4. 与 Win 清单的勾验

### A. iOS（11:22 模拟器已补勾，见 §0）

- [x] 提交 `ac5bca4`，版本 `0.1.0`（1），包名 `ltd.genz.zervi`
- [x] 邮箱登录 user id / `free` 与清单一致
- [x] 10:05 时 `/v1/game/profile` 超过 20 秒。10:25 起已恢复；11:22 模拟器母舰已显示 Lv.1 · 80 XP
- [x] `ask_rag` 已授；求职相关 scope 未授
- [x] 简历 0；职位库 22（10:07）
- [ ] 合伙人 403：09:21 见过；10:05 与 10:07 请求没有返回 HTTP，**这次不能再勾**

### B. 鸿蒙（11:27 真机登录已补勾，见 §0。母舰 Tab 未从画面确认）

- [x] 提交仍是 `c689a36`
- [x] 同一邮箱、同一 user id / `free`
- [x] 源码「母舰」是测评页，不是 iOS 任务板
- [x] 简历接口 0 条；职位列表 22 条
- [ ] 合伙人 403 本次未重新返回（见上）
- [x] 问答无授权门：源码如此。未发 `/v1/ask`

11:27 华为真机已用该邮箱登录并打开「我的」。母舰 Tab 尚未从真机画面确认。

### C. 微信 `planetx-miniprogram`（源码对齐，未跑开发者工具）

- [x] 仓 `GenzLTD/planetx-miniprogram`，AppID `wx842b6837e6898789`
- [x] tip 钉 `341b457`。`6ff1cc1` 只是旧祖先
- [x] 生产源 `https://api.genz.ltd`，本地网关开关为 false
- [x] 底栏是母舰 / 问答 / 求职 / 我的
- [x] 母舰与 iOS 同构，并读 `/v1/game/profile`（因此同样会受这条超时影响）
- [x] 结账文案为「本版本不开放付费」；合伙人只读
- [ ] 开发者工具 / 真机里的同一 user id：未跑。登录链是微信 code，邮箱是绑定
- [x] 不再验 `login-supabase` 与 Supabase DNS

## 5. 回填

| 项 | 与 Win 清单一致 | Mac 实际看到的 |
|---|---|---|
| iOS 版本 | 是 | `0.1.0`（1），`ac5bca4`，`ltd.genz.zervi` |
| 鸿蒙版本 | 是 | `1.0.0` / `1000000`，`c689a36`，`com.szbolent.planetx` |
| 小程序版本 | 仓与 AppID 一致；tip 取 main 而非 P0 分支头 | `341b457`，AppID `wx842b6837e6898789`，包版本 `1.0.0`。`6ff1cc1` 已包含在 main 历史中 |
| 用户 id | 是 | `5357e927-6085-4441-a15b-3560c62af114`，`free` |
| iOS 母舰 | 11:22 模拟器已画出 | Lv.1 · 80 XP，舰长，人格测试与星际信号已完成，舰队待完成 |
| 鸿蒙登录 | 11:27 真机「我的」已画出 | 同一邮箱、免费版、简历 0。母舰 Tab 未拍到 |
| 问答 / 授权 | 是 | `ask_rag` 已授；求职 scope 未授。未发问答 |
| 简历条数 | 是 | 0 |
| 职位条数 | 是 | 22（10:07）。10:05 那一次超时 |
| 合伙人 403 | 今早一致，本次不稳定 | 09:21 为 403。10:05 超时，10:07 TLS 握手超时 |
| 小程序登录 | 清单 C.3 未在工具内完成 | 源码不是邮箱直登。需微信登录后 `/v1/auth/bind` 才能绑到这个邮箱 |

回填人：Mac 复核

日期：2026-11-02

11:02 起 `GET /v1/job-posts` 再次 403。鸿蒙真机登录与 iOS 模拟器母舰已在 §0 勾上。仍缺微信开发者工具里的同一用户。

## 6. 绑定后复测（2026-11-02 10:25）

用户已在小程序端绑定该邮箱。Mac 仍用邮箱 `POST /v1/auth/login` 只读，没有再调 `/v1/auth/bind`。

| 请求 | 结果 |
|---|---|
| 登录 / `GET /v1/auth/profile` | 200。仍是 `5357e927-6085-4441-a15b-3560c62af114`，`347399@qq.com`，`free`，姓名空。档案 JSON 不含 openid |
| `GET /v1/auth/identities` | 200，`identities` 为空。这条列表不记录微信列；空列表不能当成没绑定 |
| `GET /v1/game/profile` | **200，1.4 秒**。Lv.1，80 XP，身份 `captain`，人格 `星云艺术家`，`team_size=0`。此前这条一直超时 |
| `GET /v1/game/fleet/mine` | 这次 TLS 握手超时。母舰档案里的 `team_size` 已是 0 |
| 授权 | 与上次相同：`ask_rag` 已授，求职相关 scope 未授 |
| 简历 | 0 |
| 职位库 | 这次 20 秒超时。10:07 的 22 条仍作上次成功读数 |
| `GET /v1/job-posts` | **403**，`Requires tier 'supporter' or above`（2.2 秒） |
| `GET /v1/quota` | 这次握手超时 |

三端会看到的差别：

- iOS `ac5bca4` 和微信 `341b457` 的母舰都读这份档案。接口已在 20 秒内返回，母舰应能显示 1 级、80 XP、舰长、星云艺术家，舰队仍空。
- 鸿蒙 `c689a36` 的母舰仍是测评页，打开时不读这份档案。同一账号的等级和 XP 不会出现在这个 Tab 上。
- 微信绑定是否写上 `wechat_openid`，现有只读接口不回传该字段。邮箱登录没有被换成另一个用户。

## 7. 按 Win 验证(2) 复测（2026-11-02 11:02）

对照桌面 `多端一致性审计-Win验证(2).md`。11:02 先做登录态 API。随后 11:22 iOS 模拟器、11:27 鸿蒙真机登录已由真人点按，结论见 §0。Genzer-Terminal 不在本次 Mac 验收范围。鸿蒙源码与 GitHub `origin/main`、Win 钉同为 `c689a36`。

本地钉未变：`zervi-ios` `ac5bca4`，`PlanetX-harmony` `c689a36`，`planetx-miniprogram` `341b457`。已构建的 iOS 包是 `0.1.0`（1），`ltd.genz.zervi`，`SERVER_BASE_URL=https://api.genz.ltd`。这是磁盘上的 Debug 包，不是本轮模拟器点按。

| 请求 | 11:02 |
|---|---|
| `POST /v1/auth/login` | 200，2.6 秒。用户仍是 `5357e927-6085-4441-a15b-3560c62af114`，`free`，姓名空 |
| `GET /v1/auth/profile` | 200，6.1 秒，同一 id |
| `GET /v1/auth/identities` | 200，1.3 秒，0 条。仍不能据此判断微信没绑上 |
| `GET /v1/game/profile` | **200，4.3 秒**。Lv.1，80 XP，`captain`，`星云艺术家`，`team_size=0`。低于 iOS 20 秒超时 |
| `GET /v1/game/fleet/mine` | 30 秒无正文。母舰档案里的舰队人数已是 0 |
| `GET /v1/compliance/consent/status` | 200。`ask_rag` 已授；`jobseeker_core`、`resume_parse`、`resume_upload`、`job_match` 未授 |
| `GET /v1/resume/list` | 200，11.7 秒，0 条 |
| `GET /v1/jobs/list` | 第一次 30 秒失败；紧接着重试 **200，22 条**。与 Win 无密码探测一致 |
| `GET /v1/job-posts` | **403**，3.7 秒，`Requires tier 'supporter' or above` |
| `GET /v1/quota` | 200，2.1 秒，`free`，4 条配额 |
| `GET /health` | 200。`looma-backend` `v1`，`git_commit=f3cde010c82d2b3438cbd170e8d41f9af63f9784`。与 Win 的 `f3cde01…` 相同 |

界面勾验：

- **iOS 模拟器已勾。** 2026-11-02 11:22，iPhone 18 Pro / iOS 27.0。母舰画出 PlanetX、显示名「探索者」（账号姓名为空时的占位）、`舰队舰长 · 组队模式`、Lv.1 · 80 XP。任务：人格测试已完成（+50）、发送星际信号已完成（+30）、组建 3 人舰队待完成、首次星际匹配未解锁。与 `GET /v1/game/profile` 的 80 XP、`captain`、`team_size=0` 一致。底栏为母舰 / 问答 / 求职 / 我的。
- **鸿蒙真机登录已勾。** 2026-11-02 11:27，「我的」显示 `347399@qq.com`、免费版、简历 0、积分 0、报告 0。底栏为母舰 / 问答 / 求职 / 我的，并有「合伙人 → 我发布的职位」。与线上同一邮箱、`free`、简历 0 条一致。这张图停在「我的」，母舰是否仍是测评页尚未从画面确认。
- 微信开发者工具里这个 user id 与绑定后的会话：未勾。

## 8. 支付接入缺口（2026-11-02，转 Win）

多端支付缺的接入点已单独写成联测清单，不并进上面的登录验收：

`looma-zervi/docs/PAYMENT_MULTIEND_GAPS.md`

Win 补后端时看那份。已接通的只有微信 NATIVE 动态码（Web 定价页）和华为 `notify`。小程序定价页关闭支付，鸿蒙页面没调用，iOS 只有 29/99 展示价，支付宝没有接口。补齐后再按该文 §4 一起测。

## 9. QCC MCP 多端落地（2026-11-02，转 Win）

企业信用查询的落地和联测清单：

`looma-zervi/docs/QCC_MULTIEND_LANDING.md`

客户端都不直连企查查。Web、小程序（求职页和职位详情）、iOS（匹配卡和职位卡）、鸿蒙（仅职位详情）都已调用 `POST /v1/credit/check-company`，授权范围是 `credit_query`。详情接口、批量查询、报告里的 `credit_snapshot` 还没有在小程序、iOS、鸿蒙页面接上。联测按该文 §4。

