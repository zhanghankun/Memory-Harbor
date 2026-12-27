# v20 · 后端「私人港湾」口径 + 绑定手机号云端同步共建城 + 年报（3D 城可分享旋转）+ 书页 / 共建港湾搜索 + 手机重连加固 + 铺路让草木让位

日期：2026-12-27
版本：Android `versionCode 8 / versionName 1.0.7`、Windows `file_version / product_version 1.0.7.0`
产物：`dist-user/记忆港湾-手机版.apk`、`dist-user/记忆港湾-电脑版.exe`、`dist-user/web/`（`pack-202612271011.pck`）
服务端：`deploy/harbor-cloud/harbor_server.py` 升级到 **v15**（已重新发布到 `https://memory-harbor-sync.app.workbuddy.host/?sharecode=ZCCPFRYAIM`，保留线上 4 城 / 22 条心事）

## 一、需求（用户原话）

1. 「后端我还希望能看到有多少个私人港湾，只要登录使用应用就是新用户。」
2. 「绑定手机号之后私人港湾以及共建港湾都会云同步。」
3. 「生成年报，首先参考周报，有多少心事，最早/最晚几点写下心事，各个心情颜色有多少篇 + 暖心的话，最后放上这座城市的 3D 图片，用户可以分享让好友能转动角度的观赏。」
4. 「可以在书那里加上搜索，在共建港湾那里加上搜索引擎（用户可以搜索共建港湾名称，也可以搜索共建港湾里的好友名字来方便寻找共建港湾）。」
5. 「手机端老是连不上服务器。」
6. 「铺路的时候，树什么的应该消失而不是存在并且穿模。」

## 二、服务端 v15（`deploy/harbor-cloud/harbor_server.py`）

- **私人港湾 / 登录用户口径**：新增表 `app_users(name, first_ts, last_ts, platform, version, opens, notes)`；新增 `POST /visit {name, platform, version, notes}`（需口令）记录「只要登录使用应用就算一位用户 / 一座私人港湾」。
  - `daily_growth()`：新增 `private` 每日序列与 `private_total`（`app_users` 里的独立账号数），并把 `app_users` 的 `first_ts` 并入「新增用户」；`/health`、看板、`/stats.json` 同步带上。
  - 看板：新增第 5 个指标「私人港湾（登录用户）」，新增「每日新增私人港湾（登录使用应用）」曲线；说明文字更新口径。
- **共建港湾搜索引擎**：新增 `GET /search?q=`（需口令）—— 按**港湾名称 / 成员昵称 / 代号**匹配 `all_harbors()`，最多返回 40 座城的公开概况 `{code,name,by,members,notes,cells,last,created}`（不返回心事正文）。
- **年报 3D 城分享**：新增表 `showcases(id, ts, owner, city, year, data, views)`；
  - `POST /showcase {name, city, year, notes:[{x,z,m,p}]}` → `{ok, id, url}`（链接形如 `https://<host>/s?id=<id>`）。
  - `GET /s?id=` 免口令只读观赏页（`/s` 加入 `OPEN_PATHS`）：纯 HTML + canvas 2.5D 投影小城，**拖动旋转 / 滚轮或双指缩放**，不依赖任何外部库；失效链接有友好提示页。
  - **云托管网关适配（发布后实测发现）**：网关把 `Host` 改写成 `127.0.0.1`、把 query 里的 `sharecode` 剥掉，但会在请求头带上 `x-wb-base-url: https://<域名>/?sharecode=…` 与 `x-wb-share-code`；且**任何路径不带 `sharecode` 都直接 403「链接不完整」**。
    - `_host()` 改为优先取 `x-wb-base-url` 的域名（顺带修好分享链接 / 二维码里的主机名）。
    - `/showcase` 返回的链接拼成 `https://<域名>/s?id=<id>&sharecode=<码>`（先看 `x-wb-share-code`，再退回 query）。
    - 线上实测：`POST /showcase` → `https://memory-harbor-sync.app.workbuddy.host/s?id=…&sharecode=ZCCPFRYAIM` → `GET` 200（7956 字节，内嵌城市数据、`node --check` 脚本通过）；`/health` → `version 15, cities 4, notes 22`。
- 云备份 `/acct/backup`、`/acct/restore` 不变（数据是客户端打包的 JSON，上限 `MAX_BODY=4MB` 仍够用）。

## 三、客户端

### 1) 云同步包含共建港湾（`src/scripts/core/cloud_api.gd`、`main.gd`）
- `CloudApi.pack_account(name)`：除 `accounts/<uid>/` 与 `shared/list.json` 外，再把 `Account.shared_for(name)` 能进的每座 `shared/<id>/` 一起打包；
  优先级从高到低：私人港湾非图片 → `shared/list.json` → 共建城非图片 → 私人图片 → 共建城图片（超 2MB 先砍图片，再砍低优先级）。
- `apply_pack(blob)` 原本就允许写 `accounts/` 与 `shared/` 前缀 → 恢复后共建城数据也回来了（写前仍留 `.prev`）。
- `_cloud_sig()` 把共建城的文件（大小 + 修改时间）算进指纹 → 在共建城里写了心事 / 改了数据，20 秒内自动触发云备份；恢复提示改为「已从云端恢复 N 个文件（私人港湾 + 共建港湾）」。
- 客户端上报私人港湾：`_report_visit()` 在连上云端（`_on_sync_pong` / `_on_sync_joined`）时调用 `HarborSync.visit(name, 心事数, 平台, 版本)`，每个账号每次开应用报一次（失败静默，连上再报）。

### 2) 年报（`main.gd`，参考周报面板）
- 复用 `_weekly` 纸面与 `_weekly_*` 渲染，新增 `_report_mode` 与一组 `year_*` 卡片：
  - `year_overview`：这一年共 N 篇心事、用到 M 种心情颜色、**最早 HH:MM 写下 · 最晚 HH:MM 写下**、日期范围（本地时区）；
  - `year_mood`：每种心情颜色各一张 —— 这一年写了 N 篇、最早 / 最晚时间、`WEEK_WARM` 里那句暖心的话；
  - `year_quote`：一句别人写过的话；
  - `year_city`（最后一张）：**这座城市的 3D 截图**（`_sub.get_texture().get_image()` 裁中央 16:10 缩 720 宽）、「分享这座 3D 城」按钮、生成后的链接框与「复制链接」。
- 入口：**书页右上角「年报 ›」**（在 × 左边）与**笔记面板底部「今年年报」**。
- 分享：`_yearly_do_share()` 把 `{name, city, year, notes:[{x,z,m,p}]}` 发给 `HarborSync.publish_showcase()` → `POST /showcase` → `showcase_done(id, url)` → 卡片上出链接可复制；好友点开 `/s?id=` 就能拖动旋转看 3D 城。
- 数据用 `_year_range(year)`（本地 1 月 1 日 00:00 ～ 次年 1 月 1 日 00:00）；`_yearly_build_pages(year)` 空年只有一张 `year_empty`。

### 3) 书页搜索（`main.gd` `_build_nb_note_page`）
- 页眉下新增搜索框（`_nb_search_box`，跨所有纸搜索）：文字 / 作者 / 心情名（如「喜悦」）/ 日期（`YYYY-MM-DD`）都能命中（`_nb_note_match`）；
  搜索时列表跨纸过滤，顶部标签显示「搜索中 / 找到 N 条」，无结果显示提示；翻纸 / 点上一张下一张自动退出搜索；清空即回到按纸翻页。
- 书页布局：搜索框下移列表起点（y=132），列表高度 `page_h-186`，页脚「收藏 / ＋另起一张纸」不变。

### 4) 共建港湾搜索引擎（`main.gd` `_joint_pick_panel`、`harbor_sync.gd`）
- 共建页（pick）两张选项卡下面新增搜索行：输入框（港湾名称 / 好友昵称 / 代号）+「搜索」按钮（回车也可）。
- `_joint_do_search()`：探活 → `HarborSync.search_harbors(q)` → `GET /search?q=`；结果渲染成卡片行（城名、代号 · N 人 · M 条心事、成员名单 +「进这座城」），
  点「进这座城」直接 `_joint_enter_code_of(code, name, members, by)` 进港；列表封顶 230px 内滚动；失败 / 空结果有文字提示。
- `HarborSync` 新增 `search_arrived(harbors, query)` / `search_failed(msg)`（失败不刷同步状态行、不触发重连）。

### 5) 手机端连不上服务器（`main.gd`、`harbor_sync.gd`）
- **切回前台立刻重连**：`_notification` 新增 `NOTIFICATION_APPLICATION_RESUMED` → `_on_app_resumed()`：强清卡住的探测、`HarborSync.on_resume()` 换掉旧连接、退避清零；在共建城就立刻 `_reconnect_for_chat(true)`，否则静默补一次 `_joint_auto_sync()`。
- **探测代际 + 看门狗**：`_sync_discover` / `_sync_check_cloud` 带 `_sync_probe_gen`，被强清的旧协程醒来直接退出；`_tick_sync_retry` 每帧检查探测超过 13 秒就 `_sync_probe_reset()`（换新 HTTPRequest），不再出现「上一次探测还在路上」卡死。
- **HarborSync 看门狗**：`_busy_since_ms` + `watchdog(19000)` 每帧由主界面调用；超过 19 秒（> HTTP 15 秒超时）没回音就 `_hard_reset()` —— 释放旧 HTTPRequest、清掉过期队列、把当前这条按失败报上去走自动重连。
- 旧连接被作废后的迟到 `request_completed` 直接忽略（`_current.is_empty()`）。

### 6) 铺路让草木让位（`main.gd`）
- 根因：铺地（`Decor.is_paint`）只标 `_decor_rebuild_dirty` → `_rebuild_decor_only()` 只重建 `_decor_root`，**不重建 `_scenery_root`**；
  `Scenery.build()` 本身已经跳过 `city.decors` 的格子，但没被再调一次，所以树还立在刚铺好的路上（穿模）。
- 修复：新增 `_scenery_rebuild_dirty`，铺地时置位；`_rebuild_decor_only()` 里发现置位就清空并重建 `Scenery.build(_scenery_root, city, state)`，
  再补 `WEATHER.apply_snow(_scenery_root, …)` / `Scenery.set_night` / `Scenery.set_rain`；`_rebuild()` 时清掉标记。

## 四、验收

- `--yearlytest ok []`（全年 4 篇：total / 3 色 / 最早 00:15 / 最晚 23:42；心情卡计数与最早最晚；引用句卡；末张 year_city；card 数 = pages 数、色带 = pages-1；空年只有 year_empty）。
- `--searchtest ok []`（书页搜「贝壳」跨两张纸 2 条、作者「小满」1 条、心情「忧伤」1 条、无结果提示、清空回普通列表；共建搜索 3 行渲染 + 空结果清空）。
- `--pavetest ok []`（铺 `path_walk` 后 Scenery 网格换新，顶点 69489 → 69417）。
- `--packtest ok []`（`pack_account` 含 `accounts/…` + `shared/list.json` + `shared/zzpackcity/…`；`apply_pack` 能把改坏的共建城文件写回原样）。
- 回归：`--booktest`、`--bookbadgetest ok []`、`--weeklytest ok []`、`--giftdisplaytest ok []`、`--notetest`、`--uitest bad=[]`。
- 线上核对：`https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI` 的 `index.html` 引用 `pack-202612271011.pck` 且 `virtualKeyboard:true`（与本地逐字节一致）；APK `aapt` → `versionCode 8 / versionName 1.0.7`；EXE → `1.0.7.0`。
- 本地临时服务（127.0.0.1:18500，v15）核对：`/health` version 15、`/visit` → `private_total:1`、`/search?q=阿青`（URL 编码）与 `q=RLDY` 均命中、`POST /showcase` 返回 `/s?id=…`、`GET /s?id=` 200 且脚本 `node --check` 通过、`/stats.json` 出现 `private_harbors:1` 与 `daily.private`、看板含「私人港湾（登录用户）」「每日新增私人港湾」。

## 五、交付

- 版本：Android `versionCode 7→8 / versionName 1.0.6→1.0.7`、Windows `1.0.7.0`。
- 构建：`OUT_DIR="D:/memory-harbor/dist-user" bash tools/build_all.sh`（APK / EXE / web）。
- 发布：网页版重新发布到 `https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI`；服务端重新发布到 `https://memory-harbor-sync.app.workbuddy.host/?sharecode=ZCCPFRYAIM`（v15）。
- 桌面同步：APK / EXE / 二维码 / `记忆港湾-用户版/`。
