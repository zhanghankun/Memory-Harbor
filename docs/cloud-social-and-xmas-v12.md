# 12-23：云同步自动连 · 群聊式互动（v12）· 圣诞树常驻小礼物

这一轮把「共建港湾」从"看心事的地方"往前推了一步：进应用默认自动同步、连不上会自动重试、连接表单收进「切换服务器 ›」；城里能**点赞 / 留言 / 赠送装饰**（服务端 v12）；圣诞树开出第一件小礼物后常驻树边，之后闪光变稀、只出积分。另外三格 L 形公共建筑、功能建筑活动彩灯、7 条故事线与「匿名：追花开」署名也在这一轮收尾。

## 1. 圣诞树新规则

| 状态 | 闪光间隔 | 出什么 | 点击行为 |
| --- | --- | --- | --- |
| 这棵树还没开出过非积分礼物（`got` 为空） | 60 秒 ~ 2 天随机 | 积分 50% / 玫瑰 10% / 情书 10% / 气球 10% / 蜡烛钢琴 20% | 拍卖：第一次点留下礼物，之后 `got` 非空 |
| 这棵树开出过任意一件非积分礼物 | 2 ~ 3 天随机（`XMAS_WAIT_LOCKED_MIN/MAX`） | 只出积分（每次 +3） | 闪光 → 点掉拿积分 → 下次仍 2~3 天 |
| 没有闪光 | — | — | 点树弹语言气泡：列出「这棵圣诞树开出过：…」「还没开出：…」；全开出 / 还没开出过各有文案；换一棵新圣诞树重置 |

- 抽到的小礼物**常驻**树边（玫瑰 / 情书 / 气球情书 / 蜡烛钢琴，`_xmas_spawn_rewards` 重建、搬家都保留），不会再被替换。
- 兑换 / 搬来一棵新圣诞树（`place_decor(..., "xmas")` 重置 `{next_at, kind, got=[]}`）又有机会抽中装饰。
- 验收：`godot --headless --path src -- --xmastest` 输出 `XMASTEST ok … 首样常驻=true 再点无奖=true 锁定间隔=true 锁定后只出积分=true 气泡清单=true 空树气泡=true 新树重置=true …` 全 true。

## 2. 云端连接：默认自动 + 自愈

- **启动自动同步**：`_ready` → `call_deferred("_cloud_boot_sync")`：`/acct/restore?token=&meta=1` 只查 `{ts,size}`（v12 新增 `meta=1`，不再下载整包）；云端更新且本机没动 → 自动拉整包恢复；本机改了 → 自动备份一次。本机指纹 `_cloud_sig()`（`name|size|mtime` 逐文件）与上次同步指纹对比。
- **连不上自动重试**：`_schedule_sync_retry()` 退避 4 / 8 / 16 / 30 秒（`_tick_sync_retry` 在 `_process` 里倒数），失败时不弹 toast，只写状态行「暂时连不上服务器（试过 …）—— 正在自动重试…」；连上（`_on_sync_joined` / `_on_sync_pong`）后清掉重试。
- **候选地址**：`_sync_url_candidates` 在云端地址后追加 `CLOUD_FALLBACK_URLS`；`_sync_discover` 每轮 sweep 两遍；HTTP 超时 8s → 15s。
- **连接表单收纳**：「连接共建服务器」大表单改为一张小卡「云端同步 · 自动连接」，只露标题 + 「切换服务器 ›」链接 + 状态行；点开才显示地址 / 口令 / 「连上并同步」/「再同步一次」/「检查云端」。旧的云端主机本机覆盖链接会在读取时自动纠正回默认地址并在写入默认值时删掉覆盖文件。
- **集中配置**（以后切自建服务器只改这一个文件）：`src/scripts/core/cloud_endpoint.gd`

  ```gdscript
  class_name CloudEndpoint
  const CLOUD_URL = "https://memory-harbor-sync.app.workbuddy.host/?sharecode=ZCCPFRYAIM"
  const CLOUD_TOKEN = "..."           # 与 deploy/harbor-cloud/token.txt 一致
  const SELF_HOSTED_URL = ""          # 以后自己的服务器：http://<IP或域名>:8000
  const SELF_HOSTED_TOKEN = ""        # 自建服务器的访问口令
  const FALLBACK_URLS = []            # 备用地址（按顺序试）
  ```
  `default_url()` / `default_token()` 自建优先；`main.gd` 的 `DEFAULT_CLOUD_URL`、`HarborSync.DEFAULT_CLOUD_TOKEN/HOST` 都从这里取。
- 切自建服务器步骤：① 服务器上 `python deploy/harbor-cloud/harbor_server.py --port 8000`（或托管），放好 `token.txt` / `admin_key.txt`；② 改 `cloud_endpoint.gd` 的 `SELF_HOSTED_URL / SELF_HOSTED_TOKEN`（想保留云端兜底就填 `FALLBACK_URLS`）；③ 重新打包；④ 旧云账号存档可用「个人页 → 云同步」手动备份/恢复迁移。

## 3. 服务端 v12：点赞 / 留言 / 装饰赠送

`deploy/harbor-cloud/harbor_server.py`，`VERSION = "12"`，SQLite 自动建三张新表（`CREATE TABLE IF NOT EXISTS`，旧库直接升级）：

| 表 | 列 |
| --- | --- |
| `note_likes` | `city, note, name, ts`，PK `(city, note, name)` |
| `note_comments` | `id AUTOINCREMENT, city, note, name, text, ts` |
| `decor_gifts` | `id AUTOINCREMENT, city, from_n, to_n, decor, ts, claimed` |

接口（都要访问口令；`/leave` 最后一人退出、`/delete` 删城时一并清掉这三张表里该城行）：

| 接口 | 请求 | 返回 / 错误 |
| --- | --- | --- |
| `POST /like` | `{city, name, note, on?}`（不传 `on` = 切换） | `{ok, note, name, liked, count}`；`404 no_such_note` / `no_such_harbor` |
| `POST /comment` | `{city, name, note, text}`（≤300 字，去控制字符） | `{ok, comment:{id, note, by, text, ts}}`；`404 no_such_note` |
| `POST /gift` | `{city, from, to, decor}`（`decor` 为 `[a-z0-9_]{1,24}`） | `{ok, gift:{id, from, to, decor, ts}}`；`400 cannot_gift_self` / `bad_decor` |
| `POST /gift_claim` | `{city, name, ids:[...]}` | `{ok, claimed:n}`（只认 `to_n=name` 且未领的） |
| `GET /acct/restore?token=&meta=1` | — | `{ok, name, ts, size, data:"", meta:true}`（不下载 blob） |

- `GET /pull?city=&name=` 每次随包下发整城 `likes: [{note, by, ts}]`（≤4000）、`comments: [{id, note, by, text, ts}]`（≤4000）；带 `name` 时额外下发给这个人的未领 `gifts: [{id, from, to, decor, ts}]`（≤100，`claimed` 后不再下发）。
- 点赞 / 留言会顺手把 `name` 记进 `members`（心跳）；`/updates` 的未读数仍只按心事 `seq` 算 —— 点赞 / 留言 / 礼物不会让应用角标亮起，进港拉取时刷新。
- 本地端到端自测（临时库 + `--host 127.0.0.1 --port 18099`）：点赞切换 / 显式 on / 幂等、404 不存在心事、留言、送自己 400、非法装饰 400、收礼前 pull 有礼物、claim 后不再下发、`meta=1` 不返 data、删城清理三表 —— 全部通过。
- 部署：WorkBuddy 托管站点 `memory-harbor-sync`，`/health` 应返回 `version:"12"`。

## 4. 客户端互动（群聊式）

- **心事详情卡**：图片下多一块「♥ 已赞 / ♡ 赞」+「N 人赞过」+ 留言列表 + 留言输入框（300 字）和「留言」按钮；未连上服务器时按钮置灰并提示「连上服务器后可点赞」。
- **书页笔记列表**：每条心事下多一行互动：`♡ 赞` / `♥ N`、`💬 留言` / `💬 N` + 最新一条留言预览；点 `♥` 直接切换点赞（本地先行，服务器回包 `like_sent` 对齐），点 `💬` 打开详情卡去留言。
- **装饰赠送**：兑换装饰后（`_start_place` 末尾）若已连上港湾且有别的好友，弹选择「送给好友… / 自己摆下」；选「送给好友…」列出每位好友「送给 X」，发送 `POST /gift`，对方收到推送 / 弹窗提醒（`Notifier.notify_now`），拉取到礼物后自动摆进镇上并庆祝；镇上没空地时进「装饰」页顶部的礼物盒 `🎁 好友送来的礼物`，腾出格再收。本地记录 `user://accounts/<id>/decor_gifts.json`（`seen` 去重 + `inbox`）。
- **应用图标红标（像微信）**：
  - 共建港湾每座城未读心事：起始页城卡片标题行前红底白字圆标 `N`（>99 显示 `99+`），进这座城后清掉；
  - 手机桌面角标：`HarborNotify.setBadge(n)`/`badgeCount()`，通知 `setNumber(n)`，并尝试各家 launcher 角标接口（华为 / 小米 / OPPO / vivo / 三星 / 通用 `BADGE_COUNT_UPDATE`）；`HarborWatchReceiver.check()` 汇总所有关注城未读调 `setBadge(total)`；
  - 电脑版任务栏图标左上角：`DisplayServer.set_icon()` 用 3×5 点阵画红底白数字（`_set_desktop_icon_badge`），归零恢复原图标；
  - 汇总入口 `_refresh_app_badge()`，在未读变化 / 进出城 / 收到 updates 时刷新。
- 共用信号（`src/scripts/core/harbor_sync.gd`）：`social_arrived(likes, comments)`、`like_sent(note, liked, count)`、`comment_sent(comment)`、`gift_arrived(gifts)`、`gift_sent(to, decor, ok)`；新方法 `toggle_like`、`send_comment`、`send_decor_gift`、`claim_gifts`。

## 5. 其他这一轮收尾

- 三格 L 形公共建筑（邮局 / 警察局 / 医院 / 消防站，一格停专属车）。
- 功能建筑办活动时附近聚人 + 日夜彩色灯光。
- 小镇故事线加到 7 条，点故事卡片弹带入感小故事；署名统一「匿名：追花开」（不带年份）。
- 流星抬高；气泡换角度不跑字（前一轮）。

## 6. 验收

```bash
godot --headless --path src -- --tasktest     # TASKTEST bad=[]（privacy 断言已改成测前备份/测后还原，可重复跑）
godot --headless --path src -- --xmastest     # XMASTEST ok … 全 true
python -m py_compile deploy/harbor-cloud/harbor_server.py
```

> 注意：新增 `class_name` 的脚本（如 `cloud_endpoint.gd`）后，首次无头运行前要让 Godot 刷新全局类缓存：
> `godot --headless --path src --editor --quit`，否则会报 `Identifier "CloudEndpoint" not declared`。
