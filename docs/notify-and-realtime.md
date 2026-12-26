# 提醒与"一起写"：这一轮改了什么

两份东西常被混在一起问，分开写清楚。

## 一、提醒（通知）

| | 手机（APK） | 电脑（Windows EXE） | 网页 |
|---|---|---|---|
| 间隔 | **1 天**（12-19 起，原 2 天） | 1 天 | 无 |
| 什么时候响 | 不在 App 里也响（原生闹钟） | **下次打开时**补弹一条系统通知 | 无 |
| 权限 | Android 13+ 要允许通知 | 不需要 | — |
| 自检 | 「个人」页 →「试一条提醒」 | 同左 | 按钮会说明不支持 |

- 间隔只在两个地方：`scripts/core/notifier.gd` 的 `INTERVAL_DAYS`，
  和 `android/build/src/main/java/.../HarborNotify.java` 的 `INTERVAL_MS`。**一起改**。
- 手机链式排程：闹钟响 → 发通知 → 自己排下一次；手机重启由 `HarborBootReceiver` 补排。
- 电脑没有"App 没开也能响"的能力，所以只能在启动时看 `is_due()` 再补一条。
  好处是不用装任何东西：Godot 起一个隐藏窗口的 PowerShell 走系统 Toast。
- 「试一条提醒」走的是同一条路径，所以它通了就等于真通知也通。

## 二、共建港湾的"一起写"

- 客户端 `HarborSync` 进城后，`main.gd` 每 **4 秒**安静地 `pull` 一次增量；
  写入一条心事时立刻 `push`（不用等谁点「再同步一次」）。
- `pull` 会带上昵称 = 顺便报到；服务端 `members.seen` 45 秒内算在线，
  `/pull` 和 `/join` 都会返回 `online`。
- 有变化才重建场景：没有新心事时一个像素都不动；如果玩家正在拖房子 / 放装饰，
  重建会推迟到下一拍（不然手里的节点会被删掉）。
- 断线不放弃：心跳放慢到 20 秒重试，服务器回来自己接上。

## 三、身份牌下面那列蓝纸条

- 最上面一张是**你自己**（港湾名 + 你的名字 + 头像），点它回起始页（码头）。
- 中间是这座港湾里的其他人：头像 + 名字 + 一颗墨点（实心 = 在线，空心 = 不在）。
- 最下面是天气胶囊，顺序永远是：我的纸条 → 别人 → 天气。
- 最多 4 条，多的折成「还有 N 人」，点一下列出全名单。

## 四、离线也收得到：港湾被更新了（服务端 v4）

服务器没有推送通道，所以分两路：

- **游戏开着（电脑 / 手机 / 网页）**：`main.gd` 启动 2.5 秒后、之后每 30 秒调 `_harbor_updates_check()`，
  对本机名单里「我」的共建城（最多 4 座）问 `GET /updates?city=&name=`。
  服务器按这个人的已读水位 `members.seen_seq`（每次带 name 的 `/pull` 推进）算出「别人写的新心事」。
  有人写过 → `NOTIFIER.notify_now`（电脑右下角 Toast / 手机通知栏）+ 游戏内 toast；
  同一批只提醒一次（`user://harbor_updates.json` 记每座城提醒过的 `seq`）。
  人正在那座城里时不查（4 秒心跳本来就会拉到）。
- **手机退到后台 / 没开**：原生 `HarborNotify.setWatch(url, city, name)` + `HarborWatchReceiver`，
  AlarmManager 每 **15 分钟**（requestCode 4103 / `ACTION_WATCH`）起来 `GET /updates`，
  `seq` 超过 `watch_seq_<city>` 才弹通知；城被删（404）弹一次「已经被发起人删掉了」。
  排队时机：进港湾连上时、`_harbor_updates_check` 发现名单第一座城变了时、手机重启（`HarborBootReceiver`）。
  退出 / 删掉 / 城没了 → `harbor_watch("", "", "")` 取消。**只有一座城被后台盯着**（名单里第一座）。
- 码头选港湾那一页：代号行会多一句「· N 条新」。

## 五、退出港湾 / 删掉港湾

- 选港湾那一页每座共建城的行里多两颗小字按钮：
  - **退出港湾**（所有人）：`POST /leave`。发起人退出 → 发起人顺位给下一位成员；最后一人退出 → 服务器连城带心事一起删掉。
  - **删掉港湾**（仅发起人；老城 `by` 为空时也露出来，由服务器判）：`POST /delete`，要 **4 秒内连点两下** 确认。
- 成功后：本机名单划掉（`ACCOUNT.forget_shared`）；如果人正在那座城里 → 回私人港湾 + 重载 + 提示一句。
- 正在城里时收到 404「没有这座城」（发起人删了）→ `_on_current_harbor_gone()`：划掉名单、提示「已经被发起人删掉了」、回码头。
- 用户在 `_leave_harbor`（身份纸条上的「退出」）被新手引导挡住导致「点了还是这个页面」—— 这个拦截已去掉，并先关写作框再换场景；空城自动弹写作框只对私人港湾 / 非共建城生效。

## 六、怎么验证

```bash
# 服务端（v4 的 /updates、/leave、/delete、not_owner、by）
python server/harbor_server.py --host 127.0.0.1 --port 8098 --db /tmp/smoke_v4.db
python server/smoke_test.py http://127.0.0.1:8098      # 99 项

# 客户端
godot --headless --path src -- --uxtest                 # 纸条顺序 / 上限 / 私有港湾没有纸条
godot --headless --path src -- --harbortest             # 通知文案 / 去重 / 退出与删掉按钮 / 两段确认 / owner 权限
godot --headless --path src -- --synctest               # 远端心事落库规则
godot --headless --path src -- --weathertest            # 通知：一天一发、状态键、Toast 脚本（INTERVAL_DAYS=1）
```

`run_server.bat` 必须保持 **GBK + CRLF**（UTF-8 / LF 会让 cmd 误解析中文而报错）。

## 七、码头第一页（认人 / 进港）的笔记本样式

- 用户："这个页面也要做成笔记本风格，加蓝色纸条做选项，单行本做这个小页面的底。"
- 第一页的卡片底换成**单行本黄纸**（`_draw_login_paper` 现画：黄底 #F6CF87 + 每 26px 一条横线 + 左边竖页边线，颜色取自 `assets/notebook/note_lined.png` = 用户给的 `2026.12.10_20.09.28.jpg`）。
  只在 `_start_page == 0` 出现（`_style_start_page_surface`），其它页（选港湾 / 共建 / 个人）还是原来的奶油圆角卡。
- 名字 / 密码两格 = 蓝纸条（`_blue_strip_input`，`blue_bar.png` 九宫格，深蓝墨字）。
- 「先不登录，随便看看」= 蓝纸条按钮（`_blue_note_btn`）。
- 「进港」= 用户给的单行本便签素材当底（`_note_lined_btn`：`StyleBoxTexture(NB_NOTE_LINED)`，边距 12/10，字压在上面深褐墨色）。
- 验收在 `--harbortest` ⑦：纸底只在第一页、名字/密码/随便看看是蓝纸条、进港底图是 `NB_NOTE_LINED`。

## 八、"连不上服务器"实际是空库 / 假代号 404

- 现场（用户截图）：服务器的日志里全是 `POST /join 404`、`GET /updates?city=AG267T 404`，而客户端写「连不上 192.168.56.1（服务器上没有这座城（代号 共建港湾））」。
- 两个根因：
  1. 他们双击 `server/run_server.bat`（默认 8000 + `server/harbor.db`），那是**新建的空库**；老数据在 `D:/win_temp/hb_demo/demo.db`。
     已把 demo.db 的 3 座城（`UAFBX6` 梧桐巷 3 号 / `TF7B3W` 海边的城 / `AG267T` 我们来过）合并进 `server/harbor.db`（保留新库里的 `LNP5Y5` 共建港湾）。现在 `server/harbor.db` 是唯一数据文件。
  2. 「连上并同步」在没进任何共建城时拿假代号 `SYNC_DEFAULT_CITY`（"共建港湾"）去 `/join` → 404，状态行不管啥失败都写"连不上 + 四件事（WiFi/防火墙…）"。已改：
     - `HarborSync` 新 `pong(info)` 信号（`ping()` = `GET /health`，不再走 `pulled`）；
     - `_sync_city()` 没代号返回 `""`；`_sync_connect()` 没代号时 `ping()`，`_on_sync_pong` 写「连上了：服务器 v4，上面有 N 座港湾…」；
     - `_on_sync_failed`：消息含「没有这座城」时不写"连不上"，改说「连上了 X，但它上面没有… 可能代号错了，或者发起人开的是另一台电脑 / 另一个端口（每台电脑的 harbor.db 各存各的城）」。
- 验证：`server/harbor.db` 合并后 4 座城 / 6 条心事；`smoke_test.py` 在副本上 99/99；8000 上的服务（用户自己开的）实时读到 4 城。

两个真人同时在线这件事，只能在两台设备上试：同一 WiFi、同一台服务器地址、
同一座港湾代号，各自写一条，对方 4 秒内应当看见房子长出来，姓名纸条上的墨点变实心。
离线通知同理：一方写、另一方退到后台，15 分钟内（手机）或下次打开游戏时（电脑）应弹出「「港湾名」来了一条新心事 · 某某 写的」。

## 九、这一轮修的三个体验问题

### 1. 顶栏蓝纸条「共建港湾 · 名字」→ 直接进「共建港湾」页

- 用户（截图）：点顶栏那张蓝纸条（`_who_btn`，点它走 `_leave_harbor`），期望落在「共建港湾」页
  （连服务器 / 新建一座 / 进入港湾 / 我的港湾列表），实际落在「选港湾」页（私人港湾 / 共建港湾 / 个人）。
- 原因：`_leave_harbor` 只设了 `ACCOUNT.reopen_ahead = true`，`_ready` 里一律 `_show_start_page(1)`。
- 现在：`ACCOUNT.reopen_page`（-1 = 按模式推断）；`_leave_harbor` 按 `_reopen_page_now()` 记 2（shared）/ 1（private）；
  退出港湾 / 被删掉（`_leave_done_local`、`_on_current_harbor_gone`）显式记 2；
  `_ready` 里走 `_reopen_target_page()` 落到对应页并清掉标记。验收在 `--harbortest` ⑨。

### 2. 新用户「进私人港湾 → 跳过教程 → 下一次进入就卡在写笔记页」

- 原因有两个：
  1. `_ready` 末尾有一段「空城自动摊开写作框」（`_notes.is_empty()` 且不是共建）；新用户第一次进私人港湾时
     它把 `_name_modal`（起名，z=0）整个压在下面（`_modal` z=7），点取消后才轮到起名；跳过教程后再进来
     又直接弹它。
  2. `_will_show_start` 在 `ACCOUNT.reopen_ahead` 被清掉之后才计算，于是「回码头」重载时条件算成 false，
     写作框自动弹在码头上面（`_modal` z=7 > `_start_panel` z=5），码头上点哪儿都被遮罩吃掉。
- 修法：**删掉空城自动弹写作框**（只由人点「写一条心事」/ 空格子打开）；`_name_modal.z_index = 8` 压在
  写作框（7）之上；`_reopen_target_page()` 顺手把重开页逻辑理顺。验收：`flow_probe` 全流程 + `--harbortest` ⑩。
- 之后新用户的顺序是：起名弹窗 → 引导气泡第 1 步 → 点「写一条心事」才开写作框；下次进入是空的城，
  不再钻进弹窗。

### 3. BGM 杂音大、不够多样

- 杂音来源：`tools/gen_audio.py` 原来的「空气/细雨」白噪底（0.4–6 kHz 带通 + 慢呼吸）。现在**整段去掉**
  （频谱 6–22 kHz 由 -36 dB 降到 -86 dB 以下，只听得到乐音）。
- 「更多样」：循环从 24 秒（4 段和弦）扩到 **48 秒 / 8 段**（Cmaj7 → Am7 → Fmaj7 → G6 → Em7 → Am7 → Dm7 → G7），
  新增钟琴主旋律（8 小节各一句小动机，一问一答）、分解和弦 4 种节奏型轮换、后半段低音多一记轻拍、
  奇数小节 pad 加一层轻高八度光环音；仍是环形缓冲 + 滤波预热，loop 接缝无缝。
- 重新生成：`python tools/gen_audio.py`（约 85 秒，纯标准库）。改完 WAV 后需重新导出三端（声音打进包里）。

## 十、这一轮：服务器自动找端口 / 小聊天抽屉 / 互送礼物 / 跳过教程送花园

### 1. 服务器"连不上"的真正原因 + 自愈

- 现场：游戏里记的服务器地址是 `http://192.168.56.1:8000`，但当时这台电脑上跑的是 **8099**，
  而且那个 8099 读的是 `D:/win_temp/hb_demo/demo.db`（旧测试库，只有 3 座城）；用户新建的
  `LNP5Y5 共建港湾` 写在 `server/harbor.db`（4 座城）。地址端口对不上 + 两个库不是同一份 → 怎么点都连不上。
- 解决：
  - 停掉读 demo.db 的 8099 旧进程（v4）；**端口 8000 + `server/harbor.db` 起 v5**（`run_server.bat` 默认就是这样）。
    桌面 `记忆港湾-服务器8099.bat` 也改成读 `D:/memory-harbor/server/harbor.db`（不再用 demo.db）。
  - `LNP5Y5` 的发起人 `by` 补成 `张翰堃`（以前是空，删不掉整座港湾）。
  - 客户端不再只认填的那一个地址：`_sync_url_candidates(raw)` = 填的 → 同主机另一个常用端口(8000/8099) →
    本机回环 127.0.0.1:8000/8099；`_sync_discover()` 依次探 `/health`（1.6 秒超时），第一个通的写回
    `user://sync_url.txt` 并自动填进地址栏。`_sync_connect()` / `_joint_do_create()` / `_joint_do_enter()`
    都先 `await _sync_discover()`，找不到时状态行会列出"试过哪些地址"。
- 验证：`/health` 返回 `version:"5", cities:4`；`/harbor?code=LNP5Y5` 返回 200（成员：张翰堃）。

### 2. 服务端 v5：`/chat` + 小聊天（`chat` 表）

- 新表 `chat(id, city, name, text, ts, seq, kind, to_name)`；`/pull` 多返回一个 `chat` 数组
  （`seq > since`，最多 200 条，按 seq 升序）；`POST /chat {city, name, text, kind, to}`；
  城不存在 404 `no_such_harbor`，缺参数 400。`kind` = `chat`（普通）/ `gift`（礼物盒）/ `flower`（花束），
  `to` 是收礼人。
- 删城（最后一人 `/leave`、发起人 `/delete`）一并 `DELETE FROM chat`。
- 客户端 `HarborSync` 新增 `send_chat()` 与 `chat_arrived` / `chat_sent` 信号。
- 冒烟测试从 99 项增到 **115 项**（新增 `v5 聊天 / 礼物（/chat）` 一节）。

### 3. 笔记本风格三处

- 「进港」按钮底图 `NB_NOTE_LINED` → `NB_NOTE_RED`（`note_red.png`，由单行本便签染红），字改深红。
- 详情卡右上角「×」→ 红纸条按钮 `_red_chip_btn`（`red_bar.png`）。
- 「改它的颜色 ▸」→ 蓝纸条按钮 `_blue_note_btn`（`blue_bar.png`），深蓝字。
- 选港湾那一页（`_show_start_page(1)`）也铺单行本黄纸底（`_style_start_page_surface`：paper = n == 0 or n == 1）。
  验收在 `--harbortest` ⑦。

### 4. 跳过新手教程 → 直接送第一座花园

- `skip.pressed` 从 `_dismiss_guide` 改成 `_skip_guide()`：先 `_gift_first_garden()` 再 `_dismiss_guide()`。
- `_gift_first_garden()`：还没有花园时，从 (0,0) 向外螺旋找第一个 `city.is_free(g)` 且
  `Decor.block_reason(city, g, "garden") == ""` 的格子，`community.place_decor(...)` 直接放好；
  `garden_spoken = true`（跳过的人不再听开场四句）；之后 `_decor_price("garden")` 不再是 0 → **35 点**。
- 花园冒泡 `_tick_garden_bubble` 照旧：每 40~70 秒在花园上方冒一句 `GARDEN_NAG_LINES`（指向还没做完的小故事），
  故事全做完就不再念。验收在 `--chattest` ⑧（`garden_n=1 price=35 spoken=true`）。

### 5. 港湾小聊天（抽屉）+ 互送礼物

- 抽屉：`_build_chat_drawer()` 建在 `_chat_root`（z=4）；平时只有右边缘一张蓝色竖标签「聊\n天」，
  面板 `offset_left = -CHAT_W`（在屏幕右边外面）。点标签 `_chat_set_open(true)` 由 0.22s 补间滑进来。
  只在共建模式（`ACCOUNT.mode == "shared"` 且有 `shared_code`）、不在选港湾页 / 预览模式时显示。
- 素材：`assets/notebook/chat_paper.png`（用户给的方格纸，760×1041）做面板底（九宫格 18px）。
- 消息：`_on_chat_msg` 按 id 去重、上限 240 条；抽屉关着时别人的消息 `_chat_unread += 1`（红字角标），
  打开清零并滚到底。自己发的标「你：…」蓝色，别人 INK 色。
- 礼物来源：小游戏赢一局 `game_done`：`kind_id == "flower"`（花店消消乐）→ 花束 +1；
  `kind_id == "grocery"`（杂货店推箱子）→ 礼物盒 +1。库存落 `user://gifts.json`，聊天抽屉里两枚蓝纸条
  按钮显示「花束 ×N」「礼物盒 ×N」。
- 送礼流程：点库存 → `_chat_gift_picker(kind)` 全屏遮罩 + 卡片 → 先挑人（`_sync_members` 除自己，在线标「· 在线」）；
  花束直接送「💐」，礼物盒进入 emoji 选择（6 列 18 个：💣💥🐶🐱🐰🐸🦊🐼🐷🐵🌸🌻⭐❤️🎈🍀🐟🐢）。
  发送即 `send_chat(emoji, kind, to)` 并扣 1 个库存。
- 收礼：别人送你的礼物在聊天列表里是一张红纸条「🎁 某某 送你的礼物盒 · 点我拆开」——**点之前只看到盒子**；
  点开 `_chat_open_gift` → `_chat_gift_burst` 动画（盒子鼓起 → 啪地缩小消失、12 片纸屑四散 → 里面的 emoji 弹出来，
  ~1.6 秒自动关，点一下也能提前关）→ 列表里留下「拆开了 某某 的礼物盒：💣」。拆过的 id 记在
  `user://gifts_opened.json`，重启后不会又包回去。别人送给别人的礼物，第三人只看到「A 送给 B 的礼物盒」，看不到 emoji。
- emoji 字体：项目字体 LXGW / Noto Sans SC 都没有 emoji 字形。新增 `assets/fonts/NotoEmoji-Regular.ttf`
  （OFL，单色 Noto Emoji 2.001，878KB，1489 字形），在 `_ui_font()` 里挂成 fallback（NotoSansSC 之后）。
  Web 上没有系统字体，没有它礼物里全是豆腐块。
- 验收：`--chattest` 覆盖候选地址、抽屉初始/开/合 offsets、未读与角标、去重、拆礼物（点前看不到 emoji、
  点后露出、动画出现并自动收掉）、给别人的礼物不泄露、自己的礼物可见、库存加减/不为负/落盘、挑人窗（在线标记、
  18 个 emoji、提示文案、没库存不开窗）、emoji 字体回退、跳过教程送花园。

### 6. 怎么跑

```bash
python server/harbor_server.py --host 127.0.0.1 --port 8098 --db /tmp/smoke_v5.db
python server/smoke_test.py http://127.0.0.1:8098     # 115 项
godot --headless --path src -- --chattest              # 本轮新功能
godot --headless --path src -- --harbortest            # ⑦ 新样式断言 + 原有
```

## 十一、这一轮：气泡更好点 / 高楼点哪层开哪层 / 收藏 / 退出笔记卡拉镜头

### 1. 居民头顶气泡点不中

- 原因：气泡在 3D 里有两个原点 —— `bubble_world()` 给的是**尾巴尖**，椭圆泡身在它右上方
  局部 (+0.149, +0.409)（`resident.gd` 的 `_emit_bubble` 把尾巴尖对到原点）。
  `_pop_bubble` 以前只比较"点到尾巴尖的距离 < 半径"，点在泡身中间反而可能超半径 → 落回格子。
- 现在：按正交镜头换算 `ppu = 视口高 / camera.size`，把泡身中心（尾巴 + 镜头右×0.149 + 镜头上×0.409）
  投到屏幕，做椭圆命中（rx .405×ppu×1.16 / ry .292×ppu×1.24），尾巴尖另给 0.22 世界单位的小圆。
  椭圆与尾巴谁近取谁；点在泡外仍不命中。`--bubble` 与 `--favtest` 都断言。

### 2. 高楼：点第几层就开第几层的笔记

- `_tower_hit(screen)`：对每个 `layers >= 2` 的格子，把占地四角在 y=0 与顶层高度投影成屏幕包围盒，
  在盒内且离镜头最近的那栋胜出；`_tower_layer_at(g, screen)` 用"地面→顶层"屏幕纵向比例等分算楼层（0 起）。
- `_grid_at` 末尾：先算地面射线落点 `ground`，再交给 `_tower_grid_at` —— 多层楼比地面落点更靠近镜头时认这栋楼
  （矮房子挡在高楼前时仍认矮房子）。`_click` 把 `_tower_layer_at(g, screen)` 传给 `_open_detail(g, layer)`。
- `_open_detail(g, layer = -1, focus_after_close = false)`：`layer >= 0` 直接定层，-1 仍是原来的"最上层"。

### 3. 收藏

- 存档：`favorites.json`（跟着账号目录走，`user://accounts/<uid>/favorites.json`；没登录落 `user://`），
  内容是笔记稳定 id（与 `HarborSync.note_id_for` 同算法），不随笔记同步/合并丢失。
- 书页 footer 两颗蓝纸条并排：左边「＋ 另起一张纸（N / MAX）」，右边「收藏」（`_nb_fav_btn`）。
- 书页里每张笔记卡改成可点的（PanelContainer + 透明 tap Button 叠加；内部右上角小蓝纸条
  「☆ 收藏 / ★ 已收藏」一颗换状态）。详情卡的动作行也加了同样一颗 `_detail_fav_btn`。
- 点「收藏」打开收藏页（`_fav_panel`，z=7）：列出所有收藏的笔记（带第几张纸、日期、心情、作者），
  卡片同样可点、可取消收藏；空态有提示。
- 居民台词：`_pick_bubble_line` 开头有 30% 概率先看 `_fav_joy_lines()`；对**心情为喜悦（JOY）**的收藏笔记
  `_fav_summary` 取第一句（≤22 字）套 4 个句式（"我翻到你收藏的那件开心事：…"等）。
  非 JOY 的收藏不进气泡。

### 4. 点笔记 → 看卡片 → 退出卡片后镜头拉近到那栋房子

- 书页/收藏页卡片点击 `_nb_open_note(note)`：先关书页/收藏页，再 `_open_detail(g, 该条所在层, true)`。
- `_close_detail()` 统一处理 × 与点空白：若 `_detail_focus_after_close`，调 `_focus_cell_smooth(g)`（0.36s 补间
  `_cam_target` / `_camera_rig.position` / `_camera.size` → 9.0）。旧的顶部笔记列表 `_goto_note` 也改成
  先开卡片、退出时拉镜头。

### 5. 怎么跑

```bash
godot --headless --path src -- --favtest    # 本轮新功能：高楼/气泡/收藏/卡片/拉镜头
godot --headless --path src -- --chattest / --harbortest / --bubble / --booktest / ...
```

## 十二、这一轮：聊天抽屉收起/背景/空态修好 + 样式微调（12-17）

### 1. 聊天抽屉：收起真的收进屏幕外 + 背景换成方格纸
- 根因：`_chat_panel` 初始/收起与打开的 offsets 写反了 —— 收起时 `offset_left=-CHAT_W, offset_right=0`
  就整块摊在屏幕上（挡住游戏），点标签“打开”反而把它推到屏幕外；所以「收起 ›」按了没反应，
  而且面板在屏幕上看得到、`_chat_open` 却是 false → 自己发的消息进来后 `_on_chat_msg` 不重画，看起来“没变化”。
- 修正：收起 = `offset_left=0, offset_right=CHAT_W`（整块在屏幕右沿外侧，只露右边那张「聊天」竖标签）；
  打开 = `offset_left=-CHAT_W, offset_right=0`；补间同改。初始也按收起状态放。
- 背景：不用之前那张聊天截图（截图自带灰底和写心事弹窗）；改成平铺用户给的方格纸无缝格纹
  `strip_grid.png`（就是 2026.12.10_20.10.08 那张裁的一格），和底栏/书页同一张纸。
- 空态：删掉“还没有人说话。写一句，城里在线的人 4 秒内就能看见。” —— 空列表就是一张空纸。

### 2. 样式
- 「进港」按钮：红便签 → 米色便签 `note_beige.png`（由 `note_lined.png` 去黄调淡，底色约 #FCF9F1，字用墨色 INK）。
- 码头前两页「单行本」纸底调浅调淡（新增常量 `PAPER_BG / PAPER_LINE / PAPER_EDGE`）：
  原来 `rgb(246,207,135)` → 现 `rgb(248,235,204)`，横线 / 页边线 / 描边同步减淡。
- 顶栏城卡：桌面宽屏时在顶栏水平居中（左右两块伸缩垫片，右垫片 177px 抵消左侧便签让位与两颗圆按钮），窄屏两行版仍贴左。
- 共建港湾列表里的「进去」绿色按钮 → 蓝纸条样式（`_blue_note_btn`，蓝底深蓝字）。

### 3. 验证
- `--chattest` 断言改为新几何（初始 0/330、打开 -330/0、收起 0/330）、面板底为方格纸平铺、空态无子节点；
  `--harbortest` ⑦ 改为「进港」= `NB_NOTE_BEIGE`、纸底 = `PAPER_BG`。
- `--chattest / --harbortest / --uitest / --layouttest / --favtest / --uxtest` 全部 `bad=[]`。

## 十三、12-17 第二轮：输入穿透 / 重复房屋笔记 / 共用积分 / 四个新玩法

### 1. 聊天框点击穿透到地图
- 根因：触摸模式自己分流 ScreenTouch，不经过 Godot 的 GUI 命中 —— 手指点聊天输入框时，
  同一位置也被当成"点地图格子"，于是冒出「水面 · 房子只能盖在陆地上」。
- 新增 `_ui_swallows(screen)`：扫 `_ui` 界面树里可见、`MOUSE_FILTER_STOP` 且 Rect 包含该点的控件。
  `_mobile_input` 按下时记 `_touch_ui_block[idx]`，抬起不再 `_mobile_tap`、拖动也不再平移地图；
  桌面左键 press / release 同过这道闸。`--mt2026test` ② 断言聊天输入框中心为 true、地图中部为 false。

### 2. 重进游戏后房屋变多、笔记被复制
- 根因：笔记同步 id 以前是 `by|gx|gz|page|ts|text` 现算的（`note_id_for`）。搬一次房子 gx/gz 变了，
  push 给服务器就算成一条新笔记；服务器旧坐标那条又永远留在库里，下次进游戏 pull 回来，
  旧格子已经空了 → `_merge_remote_note` 当成新笔记收下 → 多一栋房、多一条相同笔记（重复 4 次）。
- 修复：
  - `NoteStore` v8 把稳定 `id` 写进存档（读/写都带）；`_load_saved` 末尾 `_note_heal_ids()`：
    缺 id 的按当下内容补算一次（与服务器旧 id 对得上），再按 `_note_dedup_key`
    （by|page|ts|text，不含坐标）去重 —— 已经复制出来的自动收成一条并写回。
  - `_commit_note` 新建笔记当场写 `note["id"] = HarborSync.note_id_for(note)`；搬房子只改坐标，id 不变。
  - `_merge_remote_note` 收到内容相同的远端笔记直接跳过（不再长出幽灵房）。
  - 正式库 `server/harbor.db` 已备份并清理：LNP5Y5 只留 (0,0) 一条；本地 `shared/hlnp5y5` 同步清理。

### 3. 港湾货币在共建港湾里全城共用（服务端 v6）
- 服务端：`cities` 表加 `points`（`_ensure_column` 迁移）；`POST /points {city, name, points}`；
  `/pull` 与 `/harbor` 都带 `points`；`VERSION="6"`。
- 客户端：`HarborSync.send_points()` + 信号 `points_arrived`；`_on_sync_points` 首次以服务器为准，
  之后任一方变了就跟着改并刷新界面；`_points_share_tick()` 在 `_update_status()` 里发现本地变了就推上去
  （`_points_synced` 防止进港时本地旧值盖掉服务器）。冒烟测试 121 项全绿。

### 4. 新玩法
- **音乐厅（music，招牌 note，5 户起）→ 记忆回响（Simon）**：`mg_simon.gd`，只在共建港湾里两人玩；
  灯笼顺序看一遍，轮到谁从第一盏重念一遍，对了加一盏，点错输；输赢走 `game_net_send` 的 `mg` 消息。
- **警察局 → 合作拼图**：`mg_puzzle.gd`，4×4 拼图（雕塑 / 大榕树），两人"拼上一块"同步；
  拼完 `game_reward_landmark()` 在最近空地落成永久装饰（`statue` / `banyan`）。
- **学校 → 双人五子棋**：`mg_gomoku.gd` 加 `_net_mode`，共建港湾里两人执黑白对下；单人仍和电脑下。
- **邮局 → 邮车大冒险（横板 2D 赛跑）**：`mg_race2.gd`，自动前进 + 跳跃（空格/↑/点屏幕）躲木箱路障，
  先到终点旗的赢；共建港湾里同步对方位置同屏比赛。
  （12-19 补：**只有共建港湾是这一版**；私人港湾回到俯视三车道 `mg_race.gd`「邮车夜路」，
  分流见 `main.gd` 的 `_game_script_for()` / `_game_name_for()` 与 `--racetest`，详见第十九节。）
- 联机通道：`main.gd` 的 `game_is_shared / game_me_name / game_net_send / game_reward_landmark`；
  `_on_chat_msg` 识别 `kind=="mg"` 转给 `_mg_net.net_deliver`（不进聊天记录）；开局把心跳调到 0.25 秒，关局恢复 4 秒。
  基类 `mini_game.gd` 加握手（`hi` 广播等对手）、`is_online()`、`needs_shared()`。

### 5. 怎么跑
```bash
godot --headless --path src -- --mt2026test     # 重复笔记/点击穿透/记忆回响/合作拼图
godot --headless --path src -- --gametest       # 含新邮车大冒险（横板那版）
godot --headless --path src -- --racetest       # 邮局分流：私人=俯视三车道 / 共建=横板 2D
python server/smoke_test.py http://127.0.0.1:8000  # 121 项
```

## 十四、12-17 第三轮：手机布局 / 进港按钮 / 原生选图 / 头像同步（服务端 v7）/ 海报

### 1. 手机端布局
- 左上便签列：`_sticky_top()` 在紧凑模式为 26.0（桌面 5.0），`_apply_safe_area` 同步 `_sticky_col.offset_top = _sticky_top() + top_pad`。
- 右上身份牌 + 天气胶囊：`_right_stack_base_h()` 紧凑 94.0（桌面 78.0），`_right_w` 紧凑 132（原 112）；
  `_right_stack.offset_top` 紧凑 26.0（桌面 11）；身份牌高 50 / 姓名 14 / 类别 11，天气胶囊高 38 / 字 14。
- 底部抽屉收起时 `DRAWER_TUCK` 46 → 68 露出更多；抽屉 handle、`_drawer_band` 高 56、标签同步上移。

### 2. 首屏引导 & 相机模式
- `var _start_pending`：`_ready` 里 `_start_pending = plain_run and _start_panel != null and (ACCOUNT.reopen_ahead or ACCOUNT.current.is_empty())`；
  为 true 时 `_refresh_guide()` 直接隐藏，显示码头后 `_update_status` 里清掉 → 只有全新用户点「进港」进入港湾才弹新手教程。
- `_toggle_peek()` 末尾调用 `_chat_refresh_visible()`，进欣赏/拍照模式时右侧聊天抽屉一并隐去。

### 3. 「进港」按钮（桌面）
- 新素材 `src/assets/notebook/note_enter.png`（216×96：圆角米色纸渐变 + 细边 + 淡横线 + 投影），常量 `NB_NOTE_ENTER`；
  `_note_lined_btn` 改用 StyleBoxTexture，边距 34/34/30/34，文字色 (0.34,0.26,0.17)；`_uxtest` 的 `go_not_beige` 断言改为比对 `NB_NOTE_ENTER`。

### 4. 手机端相册 / 拍照（Android 原生选图）
- 新增 `src/android/build/src/main/java/com/pengchengai/memoryharbor/HarborPicker.java`：
  `pickImage()`（SDK≥33 `ACTION_PICK_IMAGES`，否则 `ACTION_OPEN_DOCUMENT`）、`takePhoto()`（`ACTION_IMAGE_CAPTURE` + FileProvider
  authority `com.pengchengai.memoryharbor.fileprovider`）；`onActivityResult` 把结果复制到 `cacheDir/harbor_pick/`；
  `state()/path()/reset()`，状态 0 空闲 / 1 等待 / 2 成功 / 3 失败。
- `GodotApp.java` 覆写 `onActivityResult` 转发给 HarborPicker；`AndroidManifest.xml` 声明 FileProvider；
  新建 `res/xml/harbor_file_paths.xml`（`<cache-path name="harbor_pick" path="harbor_pick/"/>`）。
- GDScript：`_android_picker_class()`、`_android_pick(target, camera)`、`_android_pick_wait(target, cls)`（0.25s 轮询 ≤180s）；
  `_note_take_photo` / `_note_open_album` / `_pick_avatar_image` 在 Android 先走原生选图，其余平台仍用 FileDialog。
- 注意：电脑版 / 网页版不受影响；Android 真机需装新 APK 验证相册、拍照、头像选图。

### 5. 服务端 v7：成员头像同步
- `server/harbor_server.py` `VERSION="7"`：新增 `profiles(name, avatar)` 表；`POST /avatar {name, avatar}`（`api_avatar` + `clean_avatar`，
  icon 版 `{kind:"icon",icon,color}`，image 版 `{kind:"image",data:base64}` 且 PNG ≤96KB）；`/pull`、`/join`、`/harbor` 都返回 `avatars`（名字→头像，
  空城 `{}`）；`/stats.json` 补 `/points`、`/avatar`。`server/smoke_test.py` 新增 v7 段 9 项，共 130 项全绿。
- 客户端 `harbor_sync.gd`：信号 `avatars_arrived(avatars)`、`send_avatar(avatar)`；join/pull/avatar 分支 emit。
- `main.gd`：`_remote_avatars`、`_person_avatar(nm)`（本机 `ACCOUNT.avatar_of` 优先，否则远端）、`_avatar_wire(av)`（图片压 64×64 PNG→base64）、
  `_decode_remote_avatar`（存 `user://avatars/friend_<md5前12>.png`）、`_push_my_avatar()`、`_on_sync_avatars()`、
  `_refresh_avatar_cards()`（刷新书页与收藏）、`_after_my_avatar_changed()`（换头像后同时推服务器）；`_on_sync_joined` 末尾 `_push_my_avatar()`。

### 6. 多人笔记卡
- `_make_note_card(note, width, show_page)`：外层 `card_row` HBox；多人模式且 `by` 非空时，卡片内左侧放作者头像（28px，`_person_avatar(by)`，
  无头像则 `_initial_badge(by, 28.0)`；`_initial_badge` 为通用首字圆，成员纸条 `_member_initial` 改调它 dia=16）；右侧 meta 行后 `by_lbl` 显示「· 姓名」字号 15。
- 换头像后 `_refresh_avatar_cards()` 会刷新已渲染的笔记卡与收藏，标识随之变化。

### 7. 宣传海报
- `tools/make_poster.py`（PIL）：1500×2400 米色方格纸背景 + 和纸胶带 + 标题「记忆港湾」（LXGWWenKaiLite 200px）+ 主视觉相片框 +
  六张特色卡（笔记 / 分享 / 装饰 / 小谜题 / 居民收藏 / 故事卡片「即将加入」角标）+ 底部 CTA + 页脚；
  主视觉 `dist/poster_assets/harbor_poster_hero.png`（ImageGen 生成，2496×1664）；输出 `dist/记忆港湾-宣传海报.png`，预览 `dist/poster_assets/poster_preview.jpg`。
- 重新生成：`python tools/make_poster.py`。

## 十五、12-17 晚间：气泡溢出 / 花园重复操作条 / 存档串库修复与恢复

### 1. 气泡文字超出泡外（`say_bubble.gd`）
- 原因：文字是一个矩形（4 行约 2.2×1.2），旧尺寸只把半宽/半高各加一点，矩形四角落在椭圆外（`(1.1/1.4)^2+(0.6/0.76)^2=1.24>1`）。
- 修复：先按行高定 `ry = half_h + max(0.24, half_h*0.55+0.08)`，再按角点落在椭圆内反推 `rx = half_w / sqrt(1-(half_h/ry)^2) + 0.14`；`--uxtest` 增加角点断言 `corner <= 0.92`。

### 2. 花园详情卡与顶部操作条重复
- `_open_decor` 的 `"garden"` 分支在 `_garden_talk(g)` 之后直接 `return` 并隐藏 `_decor_bar`：花园卡里已有「搬家 / 拆掉」，不再叠顶部「搬家 / 拆掉 / ×」横条。

### 3. 私人港湾被共建港湾覆盖（存档串库）
- 事故：`accounts/ub95283dd8d7c/`（张翰堃私人）与 `user://` 老家被写成 `LNP5Y5` 的同一份数据（city_name=共建港湾、1 条共享心事）。
- 恢复：损坏现场备份到 `dist/_backup/save-1217-2000-corrupt-before-fix/`；从 12-15 21:37 快照（`C:/temp/hb_probe/Memory Harbor/`，另存 `dist/_backup/save-1215-2137-snapshot/`）恢复根目录 37 条心事+43 件装饰+25 张图、账号 37 条心事+4 张图；截图验收 `HOMES 26 CELLS 34 RES 20`。
- 加固：
  - `account.gd`：`session_dir` / `begin_session()` / `store_dir()`（`_ready` 开头在 `_want_shared` 后调用），整场只准写启动时钉住的存档槽，避免 `use_private()` 后、`reload_current_scene()` 前回来的同步回调写错槽；`data_dir()` 在 `mode=="shared"` 且 `shared_id` 为空时回落到 `shared/_unknown/`，不再落账号目录。
  - `note_store.gd`、`community.gd`、`weather.gd`、`notifier.gd` 一律改用 `store_dir()`。
  - `Account.backup_prev()`：`memory_harbor_notes.json` / `memory_harbor_profile.json` 覆盖写前把上一版留成 `.prev`。
  - 验收：`--uxtest`、`--layouttest`、`--harbortest`、`--storytest`、`--favtest`、`--mt2026test` 全绿。

## 十六、12-17 夜：宣传海报改版（淡彩背景 + 截图卡片）

- 客户意见：卡片小字太小；前四个板块（写心事 / 分享 / 装饰 / 小游戏）要配游戏截图；分享卡展示多人笔记本；装饰放「圆桌会议」「气球奶牛」；主视觉缩小淡化当背景，不要霸屏挡住内容。
- `tools/make_poster.py` 重写：1500×3240。
  - 主视觉 `harbor_poster_hero.png` 缩到 1120 宽、与纸色混合 58% + 圆角高斯羽化（`paste_scene_bg`）融进纸面，作为标题下方整页背景；去掉旧相框/胶带/圆贴纸。
  - 分区纸条「在港湾里，你可以 · 六件温柔的小事，等你来发现」`draw_section_ribbon`。
  - 前四张 `draw_big_card`（1360×330）：图标圆 96、标题 50px、描述 37px；右侧 `paste_shot` 贴 1 或 2 张截图（白边圆角相框 + 标签 23px）：
    - 写心事 → `shot_note.png`（`--noteshot` 弹窗，「写一条心事」）
    - 分享 → `shot_shared.png`（`--bookmenu` 多人书页：头像 + 署名，「多人笔记本」）
    - 装饰 → `shot_pigs.png`（`--item=pigs` 圆桌会议）+ `shot_cow.png`（`--item=cowballoon` 气球奶牛）
    - 小游戏 → `shot_match3.png`（`--game=flower` 消消乐）+ `shot_gomoku.png`（`--game=school` 五子棋）
  - 后两张 `draw_small_card`（1360×200，图标 96 / 标题 48 / 描述 36）：居民、故事卡片（右上「即将加入」）。
  - 底部 CTA + 页脚不变。输出 `dist/记忆港湾-宣传海报.png` 与 `dist/poster_assets/poster_preview.jpg`，并复制桌面。
- 截图素材在 `dist/poster_assets/shots/`，取自临时存档环境 `C:/temp/mh_poster_env`（复制真实存档并伪造 9 条共建笔记 + 3 人头像，`--hour=10.5 --weather=clear` 白天出图），不碰真实存档。
- 出图参数：`--as=张翰堃 --shared=hlnp5y5 --bookmenu/--noteshot/--item=.../--game=... --hour=10.5 --weather=clear --shot --shotname=...`（`--resolution 1080x1620` 被屏幕钳到 783×1175）。

## 十七、12-17 深夜：服务器连不上排查 + 乌龟/法师冒泡 + 圣诞树小惊喜

### 1. 好友「没找到服务器」原因与修复（服务器）
- 原因：好友填的是 `http://192.168.56.1:8099`。`192.168.56.1` 是本机 **VirtualBox Host-Only 虚拟网卡**（`以太网 2`），只有这台电脑自己连得上；真实 WiFi 地址是 `10.2.74.85`（WLAN，Public 网络）。服务器日志里只有张翰堃自己的轮询，数据库 `members` 里也从未出现好友的名字 —— 请求根本没到服务器。另外 Windows 防火墙 Public 配置文件默认拦截入站，8099 没有放行规则。
- `server/harbor_server.py`：
  - 新增 `_win_adapters()`（解析 `ipconfig /all`，中英文系统都认，几十毫秒）与 `lan_adapters()`：标出每块网卡是物理还是虚拟（VirtualBox / Hyper-V / vEthernet / VPN / 蓝牙 / WSL 等 `_VIRT_RE`），按「默认路由网卡 → 其他物理网卡 → 虚拟网卡」排序；`local_ips()` 保持兼容；`LAN_IPS` 在 `main()` 启动时探一次，`fallback_host()` 用它。
  - `banner()` 只把物理网卡放在「★ 给好友填这个地址」下面，虚拟网卡单列并明确写「好友填了会显示没找到服务器」；附防火墙放行与同 WiFi 提示。
  - `/health` 增加 `lan`（首选出网 IP）与 `port`。
  - 冒烟 130/130 通过。
- 新增 `server/allow_firewall.bat`（GBK + CRLF）：双击 UAC 提权，`netsh advfirewall firewall add rule name="Memory Harbor 8000/8099" dir=in action=allow protocol=TCP localport=... profile=any`。
- 客户端 `main.gd` 连接失败提示同步改写：提醒核对 ★ 地址（不要填 192.168.56.x / 172.25.x 虚拟网卡）、服务器开着、放行防火墙、同一 WiFi。
- 服务器已用新代码重启在 8099（`--host 0.0.0.0 --port 8099 --db D:/memory-harbor/server/harbor.db`，备份 `harbor.db.bak20261217c`）。

### 2. 乌龟 / 法师 定时冒泡
- `main.gd`：`_tick_decor_life(delta)`（挂在 `_process`）→ `_tick_turtle_praise` / `_tick_mage_remind` / `_tick_xmas`。
- 乌龟：`TURTLE_PRAISE_LINES` 全是夸赞（你是最棒的！/ 今天的你特别好看。/ 每天都要开心啊。…）。`_run_turtle_ritual` 复活主人后立刻 `_turtle_praise_say(tg, true)`（常驻，等玩家点掉）；之后每 24~46 秒自动冒一句（4.6 秒），锚点在龟背上主人头顶 `(0, 0.92, 0)`。点击乌龟的台词仍保留（`人比棺材轻。`，`turtletest` 断言不变）。
- 法师：`MAGE_REMIND_LINES` 运动/喝水/护眼/早睡提醒，每 26~52 秒冒一句（4.6 秒），锚点 `(0, 0.62, 0)`。

### 3. 圣诞树小惊喜
- `_tick_xmas`：当前页有 `xmas` 时，首次 14~24 秒、之后每 55~95 秒触发一次 `_xmas_give`。
  - 概率 `_xmas_pick_kind()`：`roses` 红玫瑰海 10% / `points` +3 点港湾货币 50% / `letters` 情书+气球 20% / `piano` 蜡烛钢琴 20%。积分直接加并 `community.save()`，飘 `+3 ✦` Label3D + toast。
  - 奖励摆设记录在 `_xmas_reward = {page, cell, kind}`；`_rebuild` 末尾 `_xmas_after_rebuild()` 重新摆回（写心事触发的重建不会丢）。
  - `Decor.build_xmas_reward(root, city, g, kind)`（`decor.gd`）：`roses` → `_xmas_roses`（整格红玫瑰花海）；`letters` → `_xmas_letters_ground`（满格带爱心信封）+ `_xmas_letter_balloons`（3 只低空气球，各吊一沓情书，`decor_bob.gd` 起伏）；`piano` → `_xmas_piano`（立式钢琴）+ `_xmas_candles`（琴顶 5 支 + 地上 5 支蜡烛，火焰 + 加色光晕不依赖昼夜）。
  - 闪光 `_xmas_flash_burst(g)`：正对镜头的加色大光团 + 十字星芒 + 地面暖光斑 + `OmniLight3D` 真点光源；不受昼夜影响，`_xmas_flash_step` 5 次快闪、2.8 秒淡出。白天截图为强光（`--xmas=points` 可复现）。
- 花园：`GARDEN_NAG_LINES` 增加圣诞树惊喜句；全部任务收尾但还没圣诞树时，花园只反复念 `XMAS_NAG_LINE`；花园详情卡（`_garden_offer`）无圣诞树时也追加这句提醒。`item("xmas")` 描述改为「挂满小灯的冷杉 · 会时不时给你小惊喜」。

### 4. 验收
- 新增 `--xmastest`：夸赞/常驻/提醒/加分/闪光/玫瑰/重建后还在/情书+3 气球/钢琴+10 蜡烛/4000 次抽样概率/花园两句/自动刷新 全过。
- `--turtletest`、`--uxtest`、`--favtest`、`--layouttest` 全绿。
- 出图：`--xmas=roses|letters|piano|points`（不触发闪光看造型；points 触发闪光），截图在 `dist/preview/xmas_*.png`。

## 十八、12-18：圣诞树十字光芒改版（随机 1 分钟~2 天 / 点树领奖 / 奖励永久保留）

上一节（十七）里的「隔 55~95 秒自动发放奖励 + 2.8 秒闪光」已被本节取代：

- **出现时机完全随机**：每棵圣诞树独立记 `next_at`（绝对 Unix 时间戳，存 `Community.xmas_trees`，键同 `decor_key`：`页号|gx,gz`）。每次领取后 / 新树摆放时，`next_at = now + randf_range(60, 172800)`（最短 1 分钟、最长 2 天）。关掉游戏时间照走（按墙钟比对），重开时若已到点直接亮起。
- **十字光芒闪烁不停，点树才领**：到点由 `_tick_xmas -> _xmas_refresh` 从「尚未拿到的非积分奖励 + 积分」里按权重抽出本次 `kind` 存进状态并保存，`_xmas_sync_beacons` 建 `XmasBeacon` 节点（大光团 + 横竖十字光条 + 地面暖光斑 + `OmniLight3D`），`_xmas_blink_beacons` 每帧按 `sin` 明暗循环（约 1.2 秒一轮），昼夜可见；不点就一直闪、不自动发。点击树走 `_open_decor` 的 `"xmas"` 分支 → `_xmas_claim(g)`：清空 `kind`、重置下一次随机 `next_at`、领走奖励（积分 +3 / 非积分记入 `got`），并有一次 2.8 秒的领取闪光 `_xmas_flash_burst`。
- **四样非积分奖励（每棵树各一次）**：`roses` 红玫瑰海 / `letters` 满格带爱心情书 / `balloons` 低空 3 只吊着情书的气球 / `piano` 蜡烛钢琴（`decor.gd build_xmas_reward` 把原来的 letters+balloons 拆成两种；节点名 `XmasReward_<kind>`）。权重：积分 50、玫瑰 10、情书 10、气球 10、钢琴 20；已经拿到的非积分奖励不会再抽到。**四样全拿齐后，这棵树只剩积分**（100%），积分刷新时间仍是上述完全随机等待。
- **奖励永久装饰 & 存读档**：`got` 写进档案（`community.gd` `VERSION 4`，`save()/load()` 读写 `xmas_trees`），每次 `_rebuild` / 重开由 `_xmas_after_rebuild -> _xmas_spawn_rewards` 把该树所有 `got` 的摆设重新摆出来（`_xmas_reward_nodes`）；多棵树/多页各自独立。领奖后当场 `_xmas_spawn_rewards` 即时补上，不丢旧摆设。
- **新树才重置**：`Community.place_decor(..., "xmas")` 自动新建一份空 `got` + 随机 `next_at` 的状态；`clear_decor` 删状态；`main.gd _do_move` 搬圣诞树时把旧状态复制到新格（搬家不重置）。已有旧存档里的圣诞树首次运行时由 `xmas_tree()` 补一份随机排期。
- **居民气泡提醒**：`_xmas_has_active()`（有 `XmasBeacon` 在闪）时，`_pick_bubble_line` 以 55% 概率从 `XMAS_RESIDENT_REMIND_LINES` 里出提醒句（都带「圣诞树」与去看看的意思）；没有光时不出现。
- **验收**：`--xmastest` 重写覆盖 随机等待/概率/只余积分/重复不抽/十字光存在与闪烁/不点不消/四样领齐/摆设节点与蜡烛数/重建保留/四样后只刷积分/新树重置/搬家保留/存读档（磁盘 JSON + load 还原）/居民提醒开关；全过。`--uxtest / --turtletest / --favtest / --storytest / --layouttest / --mt2026test` 全绿。出图：`--xmas=roses|letters|balloons|piano|all|beacon`（`beacon` 看持续十字光，`all` 看四样同挂），截图 `dist/preview/xmas2_all.png`、`xmas2_balloons.png`、`xmas3_beacon.png`（白天）、`xmas3_beacon_night.png`（夜晚）。

## 十九、12-19：通知改「一天一发」/ 邮局按港湾分流 / 删掉一句文案 / 无操作闪退排查 + 心跳埋点 / 小组件方案

用户这一轮的四句话（原话摘要）：① 手机端**没有任何征兆、没有操作也会闪退**；② 邮局那个**俯视三车道**不见了（私人港湾才是它，共建港湾是横板 2D 多人）；③ 四头猪气泡里「敬供之后……」那半句**删掉**；④ **应用外的通知改成一天一发**（回来记笔记 / 完成任务 / 看居民的对话）；外加：手机端要能看到私人港湾缩略图 + 笔记数的小组件。

### 1. 通知：两天 → 每天（两处必须一起改）

| 位置 | 改动 |
|---|---|
| `scripts/core/notifier.gd` | `INTERVAL_DAYS = 1`（`INTERVAL_SECS = 86400`）；`BODIES` 九句按"每日语气"重写，覆盖用户点名的三类：回来记笔记（今天想写点什么吗 / 回来写两句 / 上一条还差个结尾 / 房子还在那儿站着）、完成任务（还有件小事没做完 / 花园的小任务）、居民对话（居民们今天聊了几句 / 听听他们在说什么 / 有居民在等你）；`channel_text()` 改「一天没回来弹一条」 |
| `HarborNotify.java` | `INTERVAL_MS = 1L*24*60*60*1000`；`BODIES` **与 GDScript 逐字同序**（九句）；类注释 / `ACTION_WEEKLY` 注释 / `weeklyIntent` / `ensureChannel` 描述 / 频道说明里的"两天"改"每天" |
| `HarborAlarmReceiver.java` | 注释改"每天"；周报到点后仍把每日那条从此刻起重排 `INTERVAL_MS`（现在 = 1 天）→ 周日 20:00 周报 + 明晚再收每日那条，**同一晚不会连收两条** |
| `HarborBootReceiver.java` / `AndroidManifest.xml` | 注释里的"两天""五天"改"一天" |
| `main.gd` | `_selftest` 断言 `INTERVAL_DAYS == 1`、`INTERVAL_SECS == 86400`、`BODIES.size() >= 9`；`_notify_boot` 的"提醒开着"首条与「试一条提醒」tooltip 文案同步 |

### 2. 邮局按港湾分流（私人 = 邮车夜路，共建 = 邮车大冒险）

- 根因：`GAMES["post"]["script"]` 上一轮被直接改成 `MG_RACE2`，于是**私人港湾也开成了横板**；`mg_race.gd` 一直在仓库里没被删。
- 修法（`main.gd`，新 `GAMES` 常量下方）：新增 `_game_script_for(id)` 与 `_game_name_for(id)`，**判据只认 `game_is_shared()`**（共建 + 已连上服务器 + 城已拿到）：
  - `post` + 非共享 → `MG_RACE` + 短名「邮车夜路」（。= `mg_race.game_title()` "邮局 · 邮车夜路" 去掉"邮局 · "）
  - `post` + 共享 → `MG_RACE2` + 短名「邮车大冒险」
  - 其它建筑照旧返回 `GAMES` 里的值。
- 所有消费方一次改齐：`_open_game`（实例化 + 联机通道只在 `game_is_shared()` 里接：`_mg_net / _mg_start_ts / _sync_beat_start(0.25)`）、`_game_tutorial`、`_play_bubble_lines`、建成解锁 toast、房子详情「玩一局」、玩法面板两行说明、`_mgfit` 探针。
- `mg_race2.gd` 同时修两个缺陷（设计负责人审读发现）：
  - **P0 吃第一枚金币就判赢、比赛冻住**：父类 `_target = maxi(game_win_score(), 1) = 1`，`_add(1)` → `_declare_win()` → `over = true` → `_process` 开头 return。改法：`mg_race2` 覆写 `_add()`（只加分、刷 HUD，不判赢）+ 覆写 `_refresh_hud()`（HUD 写"金币 + 已跑米数"，不写"金币 3 / 1"）；判赢**只**在 `_on_finish → _finished_win → _declare_win(5)`。
  - **P1 `is_endless()` 改 false**：赛跑一局定胜负，成功页改成「再来一局 / 关上」，不再长「继续挑战」。
- 验收：新增 `--racetest`（分流 + 短名与 `game_title()` 对齐 + 其它建筑不受影响 + 私人港湾真开一局是 `_lane_x` 那版且 `_mg_net == null` + 换道 + 满 60 秒判赢）。`--gametest` 加 `coin=*` 与 `one_shot=*` 两项。

### 3. 四头猪那句文案

- `main.gd` `_pigs_talk()` 与 `--say` 出图里同一句：`"我们少了一个朋友……去「装饰」里找「雕塑」，敬供之后猫哥会告诉你她是谁。"` → `"我们少了一个朋友……去「装饰」里找「雕塑」。"`（只删用户指名的后半句；圆桌 → 雕塑 → 猫哥的机制、脚本状态、`--storytest` 断言全部未动）。

### 4. 无操作闪退：埋点 + 排查

- `GodotApp.java` 新增 `Heartbeat`（守护线程，20 秒一行，512KB 轮转）：`heartbeat.log` 在 `Android/data/com.pengchengai.memoryharbor/files/`，行内含 时间 / 前后台 / 堆已用与上限 / 系统可用内存与 lowMemory / 进程 importance；`session start` / `resumed` / `paused` / `session end (normal)` 各一条。
- 排查结论、可疑点排序、下次复现要用户提供什么是单独一份：**`docs/architecture/crash-triage.md`**。

### 5. 桌面小组件（只出方案）

- **`docs/architecture/android-widget.md`**：需求口径（私人港湾缩略图 + 我记了多少条 + 城里一共多少条）、推荐架构（GDScript 落 PNG + stats.json → `AppWidgetProvider` + `RemoteViews`）、刷新时机、Android 12+ 限制、降级方案与工作量。本轮不写实现代码。

### 6. 验证（headless，唯一 APPDATA = `C:/temp/mh_eng_test`）

```bash
--racetest   RACETEST ok 私人=邮车夜路/mg_race.gd 共建=邮车大冒险/mg_race2.gd 换道=true 满60秒赢=true 私人局接联机=false bad=[]
--gametest   GAMETEST race2 jump=true air=true coin=true blocked=true won=true pts=5 over=true one_shot=true（其余各局同前）
--synctest   SYNCTEST added=1 dup=0 conflict=0 other_page=1 bad=[]
--selftest   （notifier 区间/文案条数断言随改）
```
