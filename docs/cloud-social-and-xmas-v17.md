# v17（12-24 深夜）：新手教程遮挡/错位修复、网页版输入与画幅修复、路演体验版免登录直达教程

## 一、新手教程遮挡与错位

### 1. 教程期间「今天的小事」不再冒出来挡教程
- `src/scripts/ui/main.gd`：新增 `_tutorial_in_progress()`（`guide < 2` 或 `tut_shared` 1..11 都算教程没走完；`_no_coach` / `_guide_preview` 出图预览除外）。
- `_tick_daily()` 在开头判定教程进行中就 `return`（并 `_hide_community_tip()`），连小事标记一起延后；`_dismiss_guide()`、`_close_help()`（细则关掉）、`_close_welcome()`（欢迎页看完）三处收尾都清 `_daily_key` / `_daily_tick`，教程一结束下一拍照常长出来。
- `busy_ui` 判定里补上 `_guide.visible`。

### 2. 引导卡片不再压住色块 / 功能建筑行
- 根因：`_coach_place()` 用 `get_combined_minimum_size().y` 在自动换行 Label 还没按 320 宽排版前量高度，卡片落定后比量的高，朝目标方向长出去正好压住 `_mood_chips_row` / `_kind_row_ctrl`；另 `_coach_target_rect()` 在目标未显示时回退屏幕正中，整张卡与圈套在错误对象上。
- 修复：
  - `_coach_target_rect()` 目标不可见/未排版时返回零矩形，交给 `_coach_place` 逐帧等（最多 6 帧，等不到才退正中）；`target == "center"` 直接给正中矩形。
  - `_coach_place()`：先把 `card_w = min(320, 屏宽-24)` 写进卡片让文案按该宽度折行，再取高度；位置交给新抽出的 `_guide_card_pos(r, card_w, card_h, floor_y)` —— 同时算目标上方/下方两个候选，**不压住目标本身（`r.grow(4)`）**、不越底栏顶 `_coach_bottom_limit()`；优先摆上方（像气泡往下指），上方压住目标或放不下就换下方；两边都躲不开选离目标更远的一侧。落定后连续 4 帧重摆直到稳定。
  - `_coachtest` 新增断言：心情色这步、功能建筑这步的卡片矩形不得与目标矩形相交。

### 3. 「点开房屋看笔记」指引等调整完位置再出现
- 根因：`_commit_note()` 先 `_close_modal()`（会 `_refresh_guide` 重新露面第 3 步）再 `_open_adjust()`，`_refresh_guide` 判定时调整页还没显示、且 `_open_adjust` 自己不刷新引导，于是写字那步的卡片/圈浮在屏幕中间压着调整条。
- 修复：`_open_adjust()` 摊开调整页时立刻 `_guide.visible = false`；`_coach_place()` 也检查 `_adjust.visible`，调整页开着时一律收引导。收起调整页时 `_close_adjust()` 原有逻辑：先重开详情页，再 `_coach_show(COACH_DETAIL_STEP)`（第 4 步），成就庆祝也仍在这一刻弹。

### 4. 退出私人港湾后，正常引导「点共建港湾」
- 根因：`_leave_harbor()` 把 `tut_shared` 1→2 后重载场景；`_ready` 里 `_show_start_page(1)` 触发 `_refresh_guide()` 时 `_start_pending` 还是 `true`，`_refresh_guide` 直接隐藏返回；之后 `_start_pending = false` 却没有再刷新一次引导 —— 回到选港湾页后第 2 步气泡不出现。
- 修复：`_ready` 的 reopen 分支在 `_start_pending = false` 后 `call_deferred("_refresh_guide")`，第 2 步（目标 = 「共建港湾」那一整行 `_harbor_refs["shared"]`）正常出现。

### 5. 引导错位（新建一座 / 现在进去 / 选港湾页目标没框住）
- `_tour_target_rect()` 目标控件不存在或不可见/未排版时返回零矩形（不再回退屏幕正中）；`_tour_place()` 同 `_coach_place` 一样逐帧等目标布局稳定、用 `_guide_card_pos` 防遮挡，`found == false` 时不再画空圈。
- `_joint_show()` 切换 pick/new/enter/code 后补 `_refresh_guide()`，让「＋新建一座」→「建好，给我代号」→「现在进去」三屏的圈和气泡跟着新屏目标走（之前切屏后没有刷新，圈留在旧位置或回退正中）。
- 预置：`_coach_place` / `_tour_place` 布局稳定前 `call_deferred` 最多 4 帧重摆。
- 验收：`--roadshow --roadshowtest` 断言「选港湾」页圈完整套住「私人港湾」行、气泡不压该行。

## 二、网页版修复

### 1. 手机网页版密码框输不进
- 根因：Godot Web 的虚拟键盘桥 `GodotDisplayVK` 只在 `GODOT_CONFIG.virtualKeyboard === true` 时启用；导出模板给的是 `"experimentalVK":false` 且没有 `virtualKeyboard` 键，手机浏览器里点 `LineEdit` 不会弹系统键盘。
- 修复：`src/export_presets.cfg` Web 预设 `html/experimental_virtual_keyboard=true`；`tools/build_all.sh` 在导出后对 `index.html` 的 `GODOT_CONFIG` 再补一道保险（缺 `"virtualKeyboard":true` 就写入/改 true）。线上页面已确认带 `"virtualKeyboard":true`。

### 2. 网页版语言气泡空白 / 乱字符
- 根因：`Label3D`（气泡、加分飘字）只吃 `ThemeDB.fallback_font`，不吃主题 `default_font`；网页没有系统字体兜底，主界面字体还没挂上时（或未显式指定字体）气泡字为空或成豆腐块。
- 修复：`say_bubble.gd` 新增 `_bubble_font()` —— 优先 `ThemeDB.fallback_font`，拿不到就自己从 `res://assets/fonts/LXGWWenKaiLite-Regular.ttf` / `NotoSansSC-Regular.woff2` 里 `load`，构建时显式 `lb.font = bf`；`main.gd` 在 `_ready` 最前面就调用 `_ui_font()` 把 `ThemeDB.fallback_font` 挂好（早于建城/建居民）；`_float_bonus()` 的 `Label3D` 同样显式挂字体。

### 3. 竖屏网页整页被压成一条、顶栏/底栏文字挤成一团（乱字符）
- 根因：`_is_tall_layout()` 用 `get_viewport().get_visible_rect().size` 判宽高比；画幅还没切 EXPAND 前，可见区恒等于基准 720×1080（aspect=keep 的 letterbox），`1080 > 720×1.5` 恰好不成立 → 手机竖屏网页永远判不成窄长屏：整页 keep 成 393×589 黑边条、UI 按桌面宽度排，顶栏/底栏/左便签文字互相压叠，看起来就是「乱字符」。
- 修复：`_is_tall_layout()` 改用真实窗口（画布）尺寸 `DisplayServer.window_get_size()`（无效则 `get_window().size`）算宽高比；竖屏网页（>1.5）即走 EXPAND 铺满 + 手机 UI 缩放（逻辑宽 533 的成熟排版）。无头 Edge 393×852 实测：从黑边压条恢复全屏，三行选项/左便签/底栏排列正常。

## 三、路演体验版：跳过登录页，直达选择页并开始新手教程
- 入口：`--roadshow` 或网页 URL 带 `?demo=1` / `?roadshow=1`（`_web_demo_requested()`）。
- `_roadshow_prepare_account()`：进入路演后在**本机**自动开一个一次性访客号（`体验####`，密码固定；不请求服务器、不写后端任何记录）。网页端访客名记在 `window.__mhRoadshowGuest`、桌面端记在 `Engine` meta —— 同一页面会话里进港/回码头复用同一访客，教程进度不丢；重新打开页面拿到新访客 = 空白记录。
- `_ready`：路演不再 `_no_coach = true`，也不再铺种子演示城（`demo` 只认 `--demo`）；首次启动用 `Engine` meta `mh_roadshow_fresh` 标记落到 `elif rfresh` 分支：直接 `_show_start_page(1)`（私人港湾 / 共建港湾 / 个人 选择页）+ `_pre_tour_flag = true`，新手教程从「点私人港湾」开始（之后与真实新用户同一条流程：命名 → 十步 → 共建参观 → 细则 → 欢迎页）。
- 路演不碰服务器：`_joint_auto_sync` / `_auto_connect_if_idle` 直接返回；`_ready` 末尾自动同步/云备份、NOTIFIER、`_updates` 轮询、周报、节日卡、反馈卡都加 `not _roadshow`；`_maybe_show_return_feedback` 路演或教程进行中不弹；`_leave_harbor` 路演不记待问反馈。
- 「建好，给我代号」路演分支 `_joint_roadshow_create(nm)`：本机按同一字母表生成 6 位演示代号（不含 0/1/I/O），`ACCOUNT.join_shared` 写本机名单后走 `_joint_show_result(..., want_qr=false)` → `_joint_show("code")` → `_tour_set(5)` → 「现在进去」进本机演示共建城，完整走完聊天框 / 礼物 / 书页 / 示例笔记参观（不访问服务器、不在后端留下用户或笔记记录）。
- 体验版「✎ 反馈」按钮与反馈提交仍保留（`kind="roadshow"`，反馈会出现在作者后台反馈列表，不计入用户/笔记增长统计）。
- 二维码已更新为 `https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI&demo=1`（`dist-user/路演体验二维码.png`，桌面 `记忆港湾-路演体验二维码.png` 与 `桌面/记忆港湾-用户版/` 内同名）；线上用户版已重新发布，普通链接仍为 `https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI`（正常隐私守则 → 登录 → 选择页）。

## 四、版本与产物（用户版）
- Android `versionCode 2 → 3`、`versionName 1.0.1 → 1.0.2`；Windows `file_version / product_version 1.0.1.0 → 1.0.2.0`。
- `dist-user/记忆港湾-手机版.apk`（2026-12-24 23:52，aapt 核对 `versionCode='3' versionName='1.0.2'`）、`dist-user/记忆港湾-电脑版.exe`、`dist-user/web/`（`mainPack: pack-202612242353.pck`，`virtualKeyboard: true`）、`dist-user/路演体验二维码.png`。
- 桌面同步：`记忆港湾-用户版-手机版.apk`、`记忆港湾-用户版-电脑版.exe`、`记忆港湾-路演体验二维码.png`、`记忆港湾-用户版/` 内三件同名文件；旧开发版文件（`记忆港湾-手机版.apk`、`记忆港湾-电脑版.exe`、旧 `dist/`、旧开发站 `memory-harbor.app.workbuddy.host`）未动。
- 线上：用户版网页已重新发布（同链接 `?sharecode=QUKGI24RJI`，响应含 `pack-202612242353.pck` 与 `virtualKeyboard:true`）；服务端 v14 未改动。

## 五、验收记录
- 客户端回归（Godot 4.7.2 headless）：`--coachtest` → `COACHTEST ok []`（含新增「气泡不得压住色块行 / 功能建筑行」断言）；`--tourtest` → `TOURTEST ok []`；`--roadshow --roadshowtest` → `ROADSHOWTEST ok []`（访客号已登录、落在选港湾页、pre-tour 生效、引导可见、圈完整包住私人港湾行、气泡不遮该行、笔记为空）；`--storytest ok`（气泡模块正常）。
- 网页冒烟（无头 Edge 393×852，`?demo=1`）：无黑边全屏，直接落在「私人港湾 / 共建港湾 / 个人」选择页；私人港湾行被橙色圈完整套住，引导气泡在行上方、不压任何选项；控制台无脚本异常。
