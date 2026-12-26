# 12-23 晚：自动连接修复 · 表情回应 / @ 提醒 / 群头衔 / 周报明信片（v13）

这一轮解决用户截图里的「共建页一直显示正在自动连接云端…、等很久没反应、必须手点连上并同步」，并把共建港湾再往前推四样：**表情回应、留言 @ 提醒、群成员头衔、城市周报明信片**（服务端 v13）。

## 1. 自动连接为什么之前不生效

- `_joint_auto_sync()` 旧逻辑开头是 `if ACCOUNT.mode != "shared" or ACCOUNT.shared_code.is_empty(): return`——只有「已经进了某座共建城」才会自动连。玩家停在码头 / 共建页 / 私人港湾时（截图正是这种）这个函数直接返回，卡片上初始文案「还没连上 · 正在自动连接云端…」永远不会被改写，只能自己点「连上并同步」。
- 共建页 `_show_start_page(2)` 之前没有补连；`_schedule_sync_retry` / `_tick_sync_retry` 也只在共建城里有意义，其它状态失败后不会再试。
- `_sync_connect` 没有并发保护，探测进行中重复调用会误写「连不上」。

## 2. 现在怎么做

| 时机 | 行为 |
| --- | --- |
| 登录状态下进入应用（`_ready` 末尾 deferred） | `_joint_auto_sync()`：任何状态都静默 `_sync_connect()`；进城中 → join + pull，没进城 → 只 ping 一次拿服务器版本 / 城数 / 心事件数 |
| 每次摊开共建页（`_show_start_page(2)`） | `call_deferred("_auto_connect_if_idle")`：已连上 / 正在探测 / 排着重试 / 有请求在路就不重复发 |
| 失败 / 掉线 | `_schedule_sync_retry()` 退避 4 → 8 → 16 → 30 秒，`clear` 后继续；任何状态（不再只限共建城）都重试 |
| 云端冷启动 `/acct/restore?meta=1` 失败 | `_cloud_boot_retry_later()` 同样的 4/8/16/30 秒退避（`_tick_cloud_backup` 里倒数） |
| 并发 | `_sync_probe_busy` 在 `_sync_connect` / `_joint_auto_sync` / `_tick_sync_retry` 全部检查；`_sync_silent` 只在真正发起时置位，失败后立刻复位 |

### 诊断日志（`trace.log`）

关键节点都写 `SYNC …`：

```
SYNC 自动连接开始：mode=private city= url=https://memory-harbor-sync.app.workbuddy.host/?sharecode=ZCCPFRYAIM
SYNC 探测结果 ["https://…"] → https://…
SYNC 服务器 ping 通：v13 · 4 座城 9 条心事
SYNC 进港成功：城 LNP5Y5 · 2 人
SYNC 失败：<原因>
SYNC 将在 4 秒后自动重试（第 1 次）
```

### 真联网验收 `--autosynctest`

```bash
APPDATA='D:\win_temp\appdata' godot --headless --path src -- --autosynctest
# AUTOSYNCTEST logged=true auto_ok=true ms=1779 url=… status=连上了：服务器 v13，上面有 4 座港湾（9 条心事）。…
```

流程：临时账号登录（私人模式）→ `_show_start_page(2)` → 不点任何按钮，等待 `_sync_ok` 变 true；25 秒超时算失败。用隔离的 `APPDATA` 跑，不碰真实存档。`_auto_connect_if_idle` 对参数的限制放行了 `--autosynctest`，其它 `--*` 测试仍不会联网。

## 3. 服务端 v13（`deploy/harbor-cloud/harbor_server.py`，`VERSION = "13"`）

新表（`CREATE TABLE IF NOT EXISTS`，旧库直接升级）：

| 表 | 用途 |
| --- | --- |
| `note_reactions (city, note, name, emoji, ts)` | 表情回应，主键 `(city, note, name, emoji)` 天然去重 |
| `note_mentions (id, city, note, comment_id, from_n, to_n, text, ts, seen)` | 留言里 @ 到的成员，`seen` 为 0 时下发提醒 |

新接口：

| 接口 | 说明 |
| --- | --- |
| `POST /react` `{city,name,note,emoji,on?}` | 六种回应 `🌸 ☕ 💡 😢 🎉 ❤️`；不传 `on` 即切换；非法 emoji → 400 `bad_emoji`；返回 `reacted/count` |
| `POST /comment` | 老接口不变，额外返回 `mentions: [名字…]`，并按 `@名字` 写 `note_mentions`（只认本城成员、不含自己、长名优先、同一留言同一人只记一次） |
| `POST /mention_ack` `{city,name,ids}` | 被 @ 的人确认看到，只改自己名下且 `seen=0` 的行 |
| `GET /weekly?city=&name=` | 近 7 天汇总：`new_notes/new_comments/new_likes/new_reactions/new_gifts`、`top_note`、`top_comment`、`most_active`、`total_notes`、`members`、`titles`、`points` |
| `GET /pull` | 新增字段 `reactions: [{note,emoji,count,mine}]`、`mentions: [{id,note,from,text,ts}]`（只给自己）、`titles: {名字:[头衔…]}` |
| `GET /updates` | 新增 `mentions`（未确认条数）与 `mts`（最新一条 ts） |

头衔规则 `titles_for()`（按真实数据实时算，每人最多 2 个，发起人优先占一格）：

| 头衔 | 条件 |
| --- | --- |
| 发起人 | 城的 `by` |
| 建筑师 | 心事数并列第一且 ≥ 2 |
| 热评人 | 留言数并列第一且 ≥ 2 |
| 点赞王 | 点赞数并列第一且 ≥ 3 |
| 话匣子 | 聊天条数并列第一且 ≥ 3 |
| 夜猫子 | 凌晨 0~4 点写的心事最多且 ≥ 1 |
| 送礼人 | 送出装饰最多且 ≥ 1 |

删城清理同步删 `note_reactions` / `note_mentions`。

## 4. 客户端 v13

- **表情回应**：详情卡「赞」下面一排 6 个表情按钮（选中 / 有回应时显示 `表情 数量`，自己点过的用暖色）；书页每条心事的互动行只显示数量 > 0 的表情小胶囊；点击先本地翻（立刻有反应）再 `_sync_node.toggle_reaction(note, emoji, on)`，服务器回来以 `reaction_sent` 校准。整城回应随 `pull` 整表替换（`_on_sync_reactions`）。
- **@ 提醒**：详情卡留言框上方「＠提醒：」列出城里其他成员（最多 5 个），点一下把 `@名字 ` 接进输入框；留言发出后服务器拆 @ 并写 `note_mentions`；被 @ 的人 pull 时收 `mentions` → `_on_sync_mentions` 弹 toast（最多两条）+ `NOTIFIER.notify_now` 系统通知，然后 `ack_mentions(ids)`；同一次运行里同一 id 只处理一次（`_mentions_seen`）。
- **头衔**：`_member_titles` 随 `pull` 更新（`_on_sync_titles`）；`_title_tag(名字)` 返回 `「发起人·建筑师」`，挂在成员纸条、书页作者、聊天消息、留言列表、周报明信片上；名单变化会刷新成员条、详情区、书页与聊天抽屉。
- **周报明信片**：共建城行的「周报明信片」/ 聊天抽屉头部入口 → `_open_weekly_postcard(code)`（独立的 `HarborSync` 节点 `_week_node`，不影响城里心跳）→ `GET /weekly` → 明信片风格面板（假邮票、日期区间、一周统计、最受喜欢的一条心事、最新留言、本周最活跃、全城累计）；可「收藏这张明信片」（`user://accounts/<我>/weekly_postcards.json`，上限 80 张）与「看收藏」。
- **未读 / 角标**：`/updates` 的 `mentions` 计入该城红标与桌面角标（`unread + mentions`），与「新心事」分别记水位（`_updates_marks["M:"+code]` 记 `mts`）。
- **安卓后台**：`HarborWatchReceiver` 解析 `/updates` 的 `mentions/mts`，`watch_mseq_<城>` 单独记水位，有新 @ 时发一条「「城名」里有 N 条 @ 你的留言，点开看看」通知（与新心事通知同轮则隔 400ms 发第二条）；`check` 返回 `unread + mentions` 作为应用角标数。
- **任务自检**：`--tasktest` 末尾追加 v13 断言（头衔标签、回应签名与替换、自己点回应后的对齐 / 取消清零、周报区间格式、@ 去重标记），全过 `TASKTEST bad=[]`。

## 5. 验收记录（2026-12-23 晚）

- 服务端本地端到端 `SRVTEST13 bad= []`：健康检查 v13、建城 / 入城、回应（开 / 第二人 / 非法 emoji / 不存在心事）、pull 的 `mine` 对错、取消回应、留言 @ 多人 / 重复只一次、`/pull` 与 `/updates` 的 mentions、确认后清零、确认别人无效、头衔（发起人 + 建筑师 / 热评人 / 不误给）、周报计数与 `top_note/top_comment/most_active/titles`、404、最后一人退城后五张表清理干净。
- `--tasktest`：`TASKTEST bad=[]`（v13 新断言全过）。
- `--autosynctest`（隔离存档，真连线上）：`auto_ok=true ms=1779 status=连上了：服务器 v13 …`。
- 线上：`https://memory-harbor-sync.app.workbuddy.host/health?sharecode=ZCCPFRYAIM` → `version:"13"`，`stats.json`：4 城 / 6 成员 / 9 条心事 / 9 格，数据完好。
- 产物：`dist/记忆港湾-手机版.apk`（12-23 12:25）、`dist/记忆港湾-电脑版.exe`（12-23 12:26）、`dist/web/`（`mainPack = pack-202612231226.pck`）。
- 线上：服务端与网页版均已重新发布（服务端 v13 同一链接 `memory-harbor-sync.app.workbuddy.host`；网页版 `memory-harbor.app.workbuddy.host/?sharecode=QQ54GYUQOV` 已指到新包）。
- 打包版电脑版实跑 `--autosynctest`：`auto_ok=true ms=7843`（首启冷启动）。

## 6. 已知限制

- 手机端角标 / 后台 @ 通知要在真机或带通知权限的 Android 上才看得到效果；本机无安卓设备，只验证了 APK 的 dex 里已包含 `watch_mseq_` 等新逻辑与 Java 编译通过。
- 周报明信片收藏只存在本机；换设备不会跟云备份走。
