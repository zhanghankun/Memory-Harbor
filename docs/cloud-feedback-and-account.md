# 反馈看板 · 手机号云同步 · 隐私守则（服务端 v11，12-22）

这一页给运维 / 自己看：v11 在原来的共建服务里多加了什么、口令怎么分、客户端什么时候会发请求。

## 1. 口令分两把

| 口令 | 文件 | 用途 |
| --- | --- | --- |
| 访问口令（玩家用） | `deploy/harbor-cloud/token.txt`（或 `HARBOR_TOKEN`） | 所有 `/api/...`、`/feedback`、`/acct/*`、`/pull`、`/push` 等；游戏里已经内置默认值，新玩家不用填 |
| 管理口令（只有你用） | `deploy/harbor-cloud/admin_key.txt`（或 `HARBOR_ADMIN_KEY`、`--admin-key`） | 只看**看板** `/?k=<管理口令>&sharecode=ZCCPFRYAIM` 与 `/stats.json` |

- 看板、`/stats.json` 属于 `HIDDEN_PATHS`：只认管理口令。玩家口令打不开看板（返回 200 的「需要访问口令」说明页，不含任何城的数据）。
- 没设管理口令时退回访问口令（老行为），只为兼容本地试跑；线上两份文件都在。
- 云端这个域名前面还有一层平台网关，链接必须带 `sharecode`（缺了会看到「链接不完整」），所以看板链接是 `/?k=管理口令&sharecode=ZCCPFRYAIM`。

## 2. 接口一览（v11 新增）

### `POST /feedback`（玩家口令）
请求：`{kind, text, contact, name, harbor, code, platform, version}`
- `text` 去掉空白后为空 → `400 {"error":"empty_feedback"}`；超过 500 字在客户端就截断了。
- 成功：`200 {"ok":true,"id":N,"ts":...}`，写进 `feedback` 表（`id, ts, kind, name, harbor, code, text, contact, platform, version, ip`）。
- 看板首页多一块「用户反馈（N）」，倒序最多列 300 条；每条显示时间、名字、港湾名/代号、平台与版本、正文、联系方式（若有）。

### 手机号云账号
| 接口 | 请求 | 成功 | 失败 |
| --- | --- | --- | --- |
| `POST /acct/login` | `{phone, pw, name}` | `{ok, token, name, created, has_backup, backup_ts}` | `400 bad_phone` / `400 weak_pw`（<6 位）/ `403 bad_credentials` |
| `POST /acct/backup` | `{token, data}`（`data` 是字符串存档包，≤3MB） | `{ok, ts, size}` | `401 bad_token` / `400 empty_backup` / `413 blob_too_large` |
| `GET /acct/restore?token=` | 无 body | `{ok, name, ts, size, data}`（没备份过时 `ts=0, data=""`） | `401 bad_token` |

- 表：`cloud_accounts(phone PK, pw_hash, salt, name, token, created, seen)`、`cloud_backups(phone PK, ts, size, blob)`。
- 密码用 PBKDF2-HMAC-SHA256 6 万轮 + 16 字节随机盐；**每次登录换新 token，旧 token 立即失效**（所以两台设备同时用一个手机号会互相把对方挤下线，以最后一台为准）。
- 手机号规则：11 位、以 1 开头（客户端 `CloudApi.phone_ok` 先拦一遍，服务端 `_clean_phone` 再拦一遍）；看板 / 日志里只出现 `138****1234` 这种脱敏形式（`CloudApi.mask_phone`）。
- 一个手机号绑定一个港湾账号名（`name`）。若手机号已经绑了 A 账号，另一台设备用 B 账号登录后点「绑定手机号」：服务端会告诉客户端云端的 `name` 是 A，客户端切到 A 再问「用云端存档覆盖本机存档？」。

## 3. 客户端什么时候会发请求

- **反馈**（12-22 晚定稿）：
  - 离开港湾回码头时弹卡：`_leave_harbor()`（顶栏身份纸条、点自己的成员纸条、安卓返回键、电脑关窗 X）离开前把 `{mode, harbor, code}` 写进 `user://feedback_ask.json`，并把该模式记入 `user://feedback_asked.json`（`private` / `shared` **各只问一次**）；场景重载、码头摆好后 `_maybe_show_return_feedback()` 弹卡，提交走 `POST /feedback`（`kind=leave_private` / `leave_shared`），标题「离开「城名」了 —— 说两句再走？」，按钮「跳过 / 提交反馈」。
  - 个人页「✉ 给作者反馈」：随时可写，`kind=profile`，标题「给作者写两句」。
  - 名单里的「退出港湾」不再弹卡（人本来就在码头）。
  - 关窗 X / 安卓返回键：`_ready` 设 `SceneTree.auto_accept_quit = false`、`quit_on_go_back = false`，由 `_notification` 接管 —— 还在港湾里且该模式没问过 → `_leave_harbor()`（弹卡，不退出）；在码头或已问过 → 退出。返回键先关反馈卡 / 云同步面板 / 各层面板，关完还在港湾 → 回码头，在码头再按才退出。
  - 失败进 `user://feedback_pending.json`（最多 50 条），下次启动补发（`_flush_pending_feedback`，需已同意隐私守则、且不是测试/出图模式）。
- **云同步**：个人页「☁ 云同步 · 绑定手机号」→ `_open_cloud_panel()` 独立面板（手机号 + 密码 → 绑定；之后可用备份 / 恢复 / 解绑）→ `/acct/login`（成功即静默备份一次）；之后 `_tick_cloud_backup` 每 20 秒比一次本机存档签名，变了才在后台备份（`--no-save`、测试模式下不跑）。面板关闭时各控件引用置空，`_fill_cloud_acct()` 全程判空。
- **存档包**（`CloudApi.pack_account`）：只打 `user://accounts/<uid>/` 与 `user://shared/list.json`；跳过 `.prev` 备份和 >320KB 的图片；`json/txt` 按文本存、图片 base64；总量 ≤2MB。恢复（`apply_pack`）只认 `accounts/` 与 `shared/` 前缀，拒绝 `..` 和反斜杠，覆盖前先 `Account.backup_prev`。
- 反馈 / 手机号云账号固定走内置的官方云端：`_cloud_base_url()` 永远返回 `DEFAULT_CLOUD_URL`（`main.gd`），口令 `_cloud_token_now()` 对官方地址永远返回 `DEFAULT_CLOUD_TOKEN`（`harbor_sync.gd`）—— 和玩家在「共建港湾」里把同步地址改成什么（自建 / 局域网）无关。只有测试会用 `_cloud_url_override` 临时指到别处。
- 共建同步才看「访问口令」页的 `sync_url / sync_token`：`HarborSync.token_for_url(url)` 对官方云端也是**一律内置口令**，其它地址才读本机 `user://sync_token.txt`。发请求统一走 `src/scripts/core/cloud_api.gd`（`class_name CloudApi`），错误码在 `_parse` 里翻成人话。

### 3.1 排查记录：12-22 晚「反馈总说网络不通、看板收不到」（已修）

1. **本机遗留旧口令**：`user://sync_token.txt` 里存着以前连自建/测试服务器时写下的 18 位旧口令，`load_token()` 又优先读它 → 发给线上全是 `401 bad_token`（日志里 `[HarborSync] 访问口令不对`）。修：
   - `HarborSync.token_for_url(url)`：官方云端地址（主机含 `DEFAULT_CLOUD_HOST`）永远用内置 `DEFAULT_CLOUD_TOKEN`，本机旧文件不作数；
   - `HarborSync.save_token(t)`：内置口令不落盘，并顺手删掉遗留的 `sync_token.txt`；`_start_sync_card()` 启动预填时即调用清理；`HarborSync.configure()` 也改用 `token_for_url()`。
2. **提示把一切失败都叫「网络不通」**：`_submit_feedback` 现在把真实 `error` / HTTP 状态写进 toast 和 `[Feedback]` warning（`status=0` 才是网络层失败，401/403 会显示「服务器口令不对」等）。
3. **启动补发被主线程拖到超时**：`_flush_pending_feedback()` 原在 `_ready` 中段调用，界面还没搭完、主线程要忙 10 秒左右，6 秒超时的请求直接 `RESULT_TIMEOUT`（res=13，看日志 1~2ms 就返回）。修：补发挪到 `_ready` 末尾 `call_deferred`，函数内再 `await process_frame`，单条超时 10 秒。
4. **启动头几帧的瞬时超时**：即使延后，刚进游戏的第一发请求偶尔仍会瞬间返回 res=13。`CloudApi._send()` 对「耗时 <0.5 秒就返回 `RESULT_TIMEOUT`」的请求隔 0.35 秒重试，最多 3 次；真等满超时的不重试。
5. **线上自测**（隔离目录模拟：旧 `sync_token.txt` + 官方 `sync_url.txt` + `feedback_pending.json` 里一条待发）：正常启动 → `[Feedback] 待发反馈已全部补发（1 条）`，`feedback_pending.json` 变 `[]`，`sync_token.txt` 被清掉，看板出现该条（`【自测·断网修复2】`）。
6. **注意**：用户实机 `user://feedback_pending.json` 里已有的两条「作者辛苦了」（`leave_private` / `profile`）会在换上修好的客户端后首次启动时自动补发，无需重填。

## 4. 隐私守则

- 首次进游戏、只要 `user://privacy_ok.json` 里没有当前 `PRIVACY_VERSION`（现为 1）的记录，就先弹 `PrivacyPanel`（z 30）全屏卡片，七节 BBCode：
  1. 写下的东西默认只在本机；2. 只用共建港湾才同步到服务器及其字段；3. 手机号云同步可选、存什么；4. 退出反馈可选；5. 不做的事；6. 你的选择；7. 未成年人。
- 「同意并继续」写文件、关面板、重载场景进码头；「不同意，退出」直接 `quit()`。拒绝不留任何数据。
- 以后改守则：把 `PRIVACY_VERSION` 加 1，老用户会再被问一次。
- 联系邮箱（守则底部 + 登录页底部小字）：`13713608055@163.com`。

## 5. 本地怎么验

```bash
# 后端：起在临时目录，用临时库跑一遍接口
python deploy/harbor-cloud/harbor_server.py --port 8791 --db dist/tmp/t.db --token t1 --admin-key a1
# 客户端：默认地址/口令、小任务、反馈卡、打包/恢复、隐私守则
godot --headless --path src -- --tasktest
```

`--tasktest` 会打印一行 `TASKTEST bad=[] garden_click=true nag_gone=true garden_btn=true btn_card=true no_garden=true feedback=true leave_once=true cloud_panel=true sync_nick_gone=true pending=true phone=true pack=true apply=true privacy=true default_url=true token=true footer=true stale=true bubble_angle=true meteor=true switch_user=true`。
真联网验收：`godot --headless --path src -- --cloudlivetest`（用自测号 `10000000000` / `selftest-2026` 走一遍个人页云同步面板的绑定 + 自动备份）。
出图钩子：`--privacyshot`（强制弹守则）、`--feedbackshot`（离开港湾反馈卡）、`--startprofile`（码头个人页）、`--cloudshot`（个人页 + 云同步面板）、`--proffeedbackshot`（个人页 + 给作者反馈卡）、`--startshared`（共建页，已无「你的昵称」灰框）。

线上自测记录（12-22 部署 v11 后）：`/health` → `version 11`；无口令 `/feedback` 401、带口令 200 且看板「用户反馈」区能看到；`/acct/login` 新号 `created=true`、错密码 403 `bad_credentials`、重新登录后旧 token 401 `bad_token`、`/acct/backup` 200、`/acct/restore` 能取回；用管理口令能打开看板，用玩家口令只能看到说明页。
