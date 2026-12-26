# v18（12-25）：共建港湾非发起人聊天修复（发不出话 / 收不到历史）+ 发起人身份误判

## 一、用户报告
「非共建港湾发起人，在聊天框中发不出话，甚至也没接受到其他用户之前发出的话。」

## 二、定位过程与根因
- **服务端不是拒绝方**：本地临时库（`deploy/harbor-cloud/harbor_server.py`，`--token abc123`，不碰线上）用 curl 复现「发起人甲建城 → 甲 /join → 甲 /chat ×2 → 成员乙 /join → 乙 /pull(0) → 乙 /chat → 甲 /pull」全部 200；`/chat` 不校验成员身份，写入 `members` 并 `bump_seq`。
- **客户端链路（headless 复现钩子 `--memberchattest`）**：三种成员进港路径（直接落状态 / 真实「进入港湾」入口走 `/harbor` → `_on_harbor_found` → `_joint_enter_code_of` → `_enter_shared` → 重载 / 同一台设备先有发起人记录）在同步节点连上后，历史聊天与发送都正常。**问题在于「成员进港后聊天这条同步没连上 / 连上之前」**：
  1. 进港自动连接只有 `_ready` 末尾一次 `_joint_auto_sync` 与失败退避（4→8→16→30 秒）。自动连接那一次若未跑成（弱网 / 云端网关冷启动、`/health` 探活首轮超时），`_sync_node` 仍为 null 或 `city` 为空：聊天抽屉照样能拉开，但 `_chat_send_text()` 只 toast「还没连上港湾」、从不下发请求（用户感受 = **发不出话**）；从未 join / pull → 别人之前说的话一条都收不到（**收不到历史**）。
  2. `_sync_discover()` 对任意地址都追加本机回环 `127.0.0.1:8000/8099` 候选：手机端 / 云端地址首轮 `/health` 超时一次时，每个回环候选各白等 5 秒超时，把「还没连上」的窗口拉长到 15 秒以上（本地复现日志：`/health res=13 RESULT_TIMEOUT` ×3 后才在第二轮成功）。
  3. 附带真 bug ①：`account.gd` 的 `join_shared()` 在 `owner` 为空且本地无旧记录时把 `owner` 写成 `current` → 成员被当成本地发起人，`_is_shared_city_owner()` 对「凭代号自己进城的成员」误判（影响改本城旧笔记等权限；不影响聊天收发）。
  4. 附带真 bug ②：服务端 `api_pull()` 全量分支取聊天用的是 `ORDER BY seq ASC LIMIT 200`（**最旧** 200 条）；城里聊天超过 200 条后，后进城的成员拉到的全是旧消息，最近别人说的话永远不会下发（增量只从当前水位往后，补不回来）。与「收不到别人之前发出的话」方向一致。

## 三、修复
### 客户端（`src/scripts/ui/main.gd`）
- **聊天自动重连**：新增 `_reconnect_for_chat(force)` —— 清掉退避倒计时立即 `_sync_connect()`（探测中 / 队列有请求时不并发）。触发点：
  - `_chat_refresh_visible()`：共建城里聊天抽屉该可见但 `_sync_is_connected()` 为假 → `call_deferred("_reconnect_for_chat", false)`（有退避排着就不插队）；
  - `_chat_set_open(true)`：拉开聊天抽屉时还没连上 → `_reconnect_for_chat(true)`；
  - `_chat_send_text()`：发送时还没连上 → 见下。
  - `_sync_is_connected()` 要求 `ACCOUNT.mode == "shared"`、`shared_code` 非空、`_sync_node.city == ACCOUNT.shared_code`（不再只看 `city` 是否非空，避免连着旧城/半连接状态误判）。
- **没连上时先攒着、连上自动发**：`_chat_pending_text`；`_chat_send_text()` 未连上时把文字收进 `_chat_pending_text`、清输入框、toast「正在连上港湾…连上后这句就发出去」并强制重连；`_on_sync_joined()` 末尾调用 `_flush_chat_pending()` 把攒的那句发出，同时刷新聊天抽屉可见性 / 内容。
- **探测不再白等回环**：`_sync_discover()` 当候选首个是内置云端地址或运行在手机端时，过滤掉 `127.0.0.1:8000/8099`；`_sync_connect()` 的忙碌分支补一行 `SYNC 连接跳过：上一次探测还在路上` 便于排查。
### 账号（`src/scripts/core/account.gd` + `main.gd`）
- `join_shared()`：`owner` 为空且本地无旧记录时不再兜底成 `current`，留空串等服务器 `/harbor` 或 `/join` 报回 `by` 再补（新建港湾时调用方本就显式传了 `owner=当前用户`）。
- `_is_shared_city_owner()`：新记录（含 `owner` 键）按 `owner == me` 判，空串 = 未知 → 不是发起人；v15 及以前无 `owner` 键的老记录仍按 `by` 兜底。
### 服务端脚本（`deploy/harbor-cloud/harbor_server.py`，源码已改，线上仍 v14）
- `api_pull()` 全量分支聊天改为「按 `seq DESC, id DESC` 取最近 200 条再升序返回」：
  `SELECT * FROM (SELECT * FROM chat WHERE city = ? ORDER BY seq DESC, id DESC LIMIT 200) ORDER BY seq ASC, id ASC`。
- 本次**未重新发布线上同步服务**（线上 v14 城市聊天量远小于 200 条，不影响本次问题；避免在缺少 DB 持久化确认时覆盖线上 `harbor.db`）。下次服务端维护发布时随版本带上。

## 四、验收
- 服务端本地临时库（127.0.0.1:18124，token abc123，`/tmp/mhchat2.db`）：
  - 发起人甲建城 `7C5VAU` 并预发「大家晚上好」「有人来聊天吗」；
  - 成员乙（直接落状态路径）：`SYNC 进港成功：城 7C5VAU · 2 人`；`MCHAT step2 sync_ok=true city=[7C5VAU] … chat_n=3 others=2 mine=1`；`MCHAT step3 sent_back=true msgs=4`；`MCHATTEST … bad=[]`；
  - 成员丙（`--mchat_enter` 走真实「进入港湾」入口 → 重载）：`MCHAT step2 … others=4`、`sent_back=true msgs=5`、`bad=[]`（历史聊天 + 自己发出的都能看到，心跳 `beat_ok=true`）。
- 自动化回归（Godot 4.7.2 headless）：`--chattest bad=[]`、`--coachtest ok []`、`--tourtest ok []`、`--jointest bad=[]`、`--harbortest bad=[]`、`--roadshow --roadshowtest ok []`。
- 测试后清理桌面开发机 `%APPDATA%/Godot/app_userdata/Memory Harbor` 中测试写入的 `sync_url.txt`（原指向 127.0.0.1:18124）、`sync_token.txt`（abc123）、`shared/list.json` 测试城 `7C5VAU/h7c5vau` 与目录（备份 `list.json.bak-v18test`）；保留开发城 `K7QM3X`、`LNP5Y5`。

## 五、版本与产物（用户版）
- Android `versionCode 3 → 4`、`versionName 1.0.2 → 1.0.3`；Windows `file_version / product_version 1.0.2.0 → 1.0.3.0`。
- `dist-user/记忆港湾-手机版.apk`（2026-12-25 09:45，aapt 核对 `versionCode='4' versionName='1.0.3'`）、`dist-user/记忆港湾-电脑版.exe`、`dist-user/web/`（`mainPack: pack-202612250946.pck`，`virtualKeyboard:true`；已重新发布 `https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI`，路演体验链接 `&demo=1` 与二维码沿用）。
- 桌面同步：`记忆港湾-用户版-手机版.apk`、`记忆港湾-用户版-电脑版.exe`、`记忆港湾-用户版/` 内同名文件（二维码未变）。
- 诊断工具：`--memberchattest --mchat_url= --mchat_code= --mchat_token= --mchat_me= --mchat_owner= [--mchat_enter] [--mchat_wait=] [--mchat_send=]`（只连本地/临时服务；需 `env -u HTTP_PROXY -u HTTPS_PROXY` 在沙箱内跑回环）。
