# v19 · 共建港湾：送好友的装饰摆进城里（双方可见）+ 书与卡片的新留言红点 + 权属声明

日期：2026-12-26
版本：Android `versionCode 7 / versionName 1.0.6`、Windows `file_version / product_version 1.0.6.0`
产物：`dist-user/记忆港湾-手机版.apk`、`dist-user/记忆港湾-电脑版.exe`、`dist-user/web/`（`pack-202612260950.pck`）
服务端：沿用线上 v14（本次**不需要**升级服务端，见下文）

## 一、需求

1. 「送别人的装饰要显示在共建港湾里面，双方都可见。」
2. 「共建港湾其他用户更新笔记或者有留言的时候，'书'那个图标那里应该有红点提示；同时在书页里，有其他共建用户留言的时候也要在相应的卡片上红点提示。」
3. 「用 A。」—— 采用「公开可见 + 保留所有权利」的权属方案（非开源），补齐权属文件与 git 历史。

## 二、送好友的装饰摆进共建港湾（双方 / 全员可见）

### 以前为什么看不见
- `_gift_send_decor()` 只调 `/gift`（只给收礼人下发一条"未领礼物"）。
- 收礼人 `_receive_decor_gift()` 调 `_grant_decor()` 把装饰塞进**自己本地**的 `community.decor`（`user://shared/<城>/` 是每台设备各一份），
  没有同步给任何人：送礼的人看不到，其他成员看不到；收礼人换设备也看不到。
- 服务端 v14 的 `/pull` 只在 `gifts` 里给「给我的未领取礼物」，没有"整城送出了哪些装饰"的接口。

### 现在的做法（不改服务端，直接利用现有 `/chat` 全城广播）
- **发送端**（`main.gd` `_gift_send_decor`）：照旧调 `/gift`（保留收礼人的提醒 / 庆祝），同时**多发一条聊天消息**
  `send_chat(decor_id, "decor", to)` —— kind=`decor`、text=装饰 id、to=收礼人。v14 服务端 `/chat` 接受任意 kind 并随 `/pull` 全城下发。
- **所有成员**（`_on_chat_msg`）：收到 `kind=="decor"` 的消息 → `_refresh_city_gifts_from_chat()` 从 `_chat_msgs` 里
  汇总出礼物清单 `_city_gifts` → `_on_sync_city_gifts()`（签名变了才重建）。
- **摆在哪**（`_city_gift_cells` / `_city_gift_pick_cell`）：只摆在共建港湾的**第 1 张纸**；格位用
  `DeterministicRNG.hash_text("city_gift_<消息id>_<装饰>_<尝试>")` 取，避开湖、房子格（共享心事 `_notes`）和已摆的礼物格 ——
  **只看服务器上大家都一样的数据**，所以同一座城的成员算出来是同一格（双方看到的位置一致）。
- **渲染**（`_rebuild`）：只在 `Decor.build(_decor_root, city)` 这一下把礼物格**临时**塞进 `city.decors`，建完立刻摘掉 ——
  不进本地存档、也不会被"点装饰 → 搬家 / 拆掉"误操作到别人送的礼物。
- **收礼**（`_receive_decor_gift`）：不再把礼物塞进自己镇上 / 礼物盒；只弹通知、toast 与「收到礼物」庆祝，
  toast 改为「已经摆在共建港湾里，双方都看得到」。
- **聊天抽屉**（`_chat_rebuild`）：`decor` 消息单独一行——「你送给 X 的「风车」已经摆在共建港湾里」/「🎁 X 送你的「花束」…」/「X 送给 Y 的…」。
- 旧存档里 `_gift_inbox`（礼物盒）的既有条目仍可照旧收下（只保留兼容，不再新增）。
- 截图 / 老客户端：kind=decor 的消息在旧版 `_chat_rebuild` 里会落到 "礼物盒 / 花束" 分支，不影响使用。

> 备注：曾尝试给服务端 `/pull` 加 `gifts_all` 字段（服务端 v15），但本轮发布工具对 `deploy/harbor-cloud` 目录
> 报 `no-start-entry` 无法自动重发；已把服务端代码**还原回线上一致的 v14**，改用上面的 `/chat` 广播方案 ——
> 线上 v14 原样可用，不需要升级服务端。

## 三、书与笔记本卡片的新留言 / 更新红点

### 状态（`main.gd`，账号级文件）
- `_nb_seen_path()`：`user://accounts/<uid>/notebook_seen.json`（未登录 `user://notebook_seen.json`），按**城代号**分：
  `{cities: {<代号>: {notes_sig, cmax, cards: {note_id: 已看过的最大留言 id}}}}`。
- `_nb_other_notes_sig()`：只算**别人**（`by != 我`）的心事内容指纹（`id|ts|gx,gz|mood|kind|text` 排序后 sha256）；
  新增 / 改字 / 改色 / 搬家都会变；自己写的不算。
- `_nb_other_comment_max(only_note)`：**别人**留的言里最大的 id（自己留的不算）。
- 首次进入一座城（本机没有记录）：`_nb_seen_init_if_needed()` 把当前已有内容记为基线（老动静不亮红点）；之后的新动静才提示。
- 持久化：`_nb_seen_save()`（`community.no_save` 时不写，测试不污染真实档案）。

### 交互
- **书角红点**（`_nb_book_dot`，挂在左下角书本按钮 `_nb_book_btn` 右上角的小红圆点，`_refresh_book_dot` / `_nb_book_unread`）：
  别人的心事有更新（`notes_sig` 变了）或别人有新留言（`cmax` 变大）→ 亮；**打开书页**（`_toggle_nb_book_menu` → `_nb_mark_book_seen`）→ 消。
- **卡片红点**（`_make_note_card` 里 `UnseenCommentDot`）：这条心事有"别人留的、我还没点开看过的新留言" → 作者名旁边一颗小红点；
  **点开这条详情**（`_refresh_detail_social` → `_nb_mark_note_seen(note_id)`）→ 只消这条卡片的红点，并把 `cards[note_id]` 记为当前最大留言 id。
  打开书页不会清掉卡片红点（"书角已看"和"这条看过"分开记）。
- 实时刷新：`_on_sync_social` 更新点赞 / 留言后调 `_nb_seen_init_if_needed` / `_nb_refresh_book_dot`；书页正开着时顺手 `_nb_mark_book_seen` + `_nb_page_refresh`。
  `_refresh_city_from_notes` / `_on_sync_note` / `_on_sync_pulled` 后调 `_nb_on_notes_changed()` → 书角红点跟着变，书页开着则重画卡片。
- 默认城市 / 私人港湾不显示这些红点（`ACCOUNT.mode == "shared"` 才生效）。

## 四、权属方案 A（公开可见 · 保留所有权利 · 非开源）

- 仓库根 `LICENSE`（既有，All Rights Reserved）+ 新增 `NOTICE`（作者 / 首次开发起始 / 授权说明）+
  `THIRD-PARTY-NOTICES.md`（Godot MIT、霞鹜文楷 Lite / 思源黑体 / Noto Emoji 的 SIL OFL 1.1）。
- 新增 `src/assets/fonts/LICENSE-LXGWWenKai.txt`（OFL 1.1 全文 + LXGW 版权行）。
- 54 个 `src/scripts/**/*.gd`、`deploy/harbor-cloud/harbor_server.py`、`tools/build_all.sh` 顶部加版权/禁止复制声明；
  `README.md` 标题下加版权与授权提醒块。
- 新增 `.gitignore`（排除 `dist/` 构建产物（保留 `dist/preview/`）、`dist-user/`、`server/`、`tools/sdk/`、`src/.godot/`、
  `src/android/`、`*.apk/*.exe/*.pck`、`deploy/harbor-cloud/harbor.db*` / `token.txt` / `admin_key.txt` 等口令与数据）。
- `git init` + 初始提交 `8040516`「记忆港湾 1.0.5 源码与文档（作者：张翰堃 / 追花开）」（749 文件；提交作者
  `张翰堃 <zhanghankun@users.noreply.github.com>`，本地仓库 `user.name` 已设）。后续 v19 改动另交一次。
  （`.git` 约 290MB：含 `dist/preview/` 历程截图 251MB，若不想推大仓库可把 `dist/preview/` 移出仓库。）

## 五、验收

- 新增 `--giftdisplaytest ok []`：`kind=decor` 聊天消息 → 礼物清单 2 件；格位在界内且不在湖里；`_rebuild` 后装饰根节点里出现
  `Decor_windmill` / `Decor_ferris`；`city.decors` 不留礼物格（不污染本地）；重复计算格位稳定；别人的心事占了那格时自动避开且礼物数不变；
  `_receive_decor_gift` 不再往本地装饰里加一件。
- 新增 `--bookbadgetest ok []`：首进基线不亮红点；别人留言 → 书角亮 + 卡片 `UnseenCommentDot`；打开书页书角消、卡片仍在；点开详情卡片消；
  自己的留言不算；别人新增一条心事 → 书角又亮；再次打开书页存盘后清内存重读文件，已看状态仍保留（红点不复活）。
- 回归：`--booktest`（pager=0 / add_in_card=true / list_clear=true）、`--coachtest ok []`、`--tourtest ok []`、`--welcometest ok []`、
  `--tutpersisttest ok []`、`--roadshow --roadshowtest ok []`、`--chattest bad=[]` 全过。
- 版本产物：APK `aapt` → `versionCode='7' versionName='1.0.6'`；EXE `FileVersion / ProductVersion = 1.0.6.0`。
- 线上核对：`mainPack: "pack-202612260950.pck"`、`"virtualKeyboard":true`，线上包与本地逐字节一致；桌面已同步
  `记忆港湾-用户版-手机版.apk` / `记忆港湾-用户版-电脑版.exe` / 二维码 / `记忆港湾-用户版/`。

## 六、已知限制

- 礼物装饰只摆在共建港湾第 1 张纸（翻到别的纸不显示）；礼物的"身份"是那条 `decor` 聊天消息，
  聊天只保留最近 200~240 条（`/pull` 历史 200 + 本地 240）—— 很久以后老消息被挤出窗口，对应礼物就不再显示；
  被本地已有装饰占住的格子会由礼物让开（本地装饰优先）。
- 书角红点只统计"别人的心事更新 / 新留言"，不含点赞 / 表情回应（未要求）。
- 服务端仍 v14（未升级）：装饰广播走 `/chat`，无需新接口。
