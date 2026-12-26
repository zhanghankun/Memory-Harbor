# Android 移动端适配（触屏输入 / 屏幕适配 / 生命周期）

任务：MH-ANDROID-01　执行：engineering-lead（程基岩）　引擎：Godot 4.7.2 / GDScript
范围：**只改运行时代码**。`export_presets.cfg`、Android SDK/插件、APK 打包由主理人并行处理，本文不涉及。

---

## 0. 总原则

| 原则 | 落地方式 |
|---|---|
| 桌面行为**零回退** | 所有移动端逻辑都由 `_is_mobile()` 单点判断；桌面走原来那条代码路径，一个分支都不删。`project.godot` 的 `stretch/aspect` 保持 `keep` 不变。 |
| 平台判断只认一个东西 | `OS.has_feature("mobile")`。**不用** `DisplayServer.is_touchscreen_available()` 做主线判断 —— 部分 Windows 触屏笔记本会返回 true，会把桌面端误判成手机。 |
| 触摸事件与"模拟鼠标"只认一边 | Godot 的 `input_devices/pointing/emulate_mouse_from_touch` 默认开着（按钮、小游戏全靠它，**不能关**）。所以移动端在 `_unhandled_input` 里把鼠标事件整条丢弃，只处理 `InputEventScreenTouch/Drag`，避免同一个手势做两遍动作。 |
| 增量插入，不重构 | `main.gd` 结构没动：新增代码集中在「移动端」小节（3664–3838）与「生命周期」小节（496–600）。 |

平台判断与缓存在 `main.gd:3666 _is_mobile()`（结果缓存成 `_mobile_cache`，`_unhandled_input` / `_process` 每帧都会问）。

---

## 1. 没有右键 = 不能转视角（阻断级）

### 问题
桌面靠 **右键拖动**转视角（`_orbit()`）、**滚轮**缩放、**左键拖动**平移。触屏三样全无；原来 `main.gd` 里 `InputEventScreenDrag` 只接了 `_pan()`，手机上永远只能平移，俯仰固定在 −36°，看不到城市另一面。

### 改法（手势重新分配）
| 手势 | 行为 | 落到哪个已有函数 |
|---|---|---|
| 1 指拖动 | 平移纸面 | `_pan()`（原有） |
| 2 指拖动 | 转视角 | `_orbit()`（原有，桌面右键走的就是它） |
| 双指捏合 | 缩放 | `_zoom()`（原有，桌面滚轮走的就是它） |
| 点一下 | 选格子 | `_click()`（原有） |
| 按住 ≥450ms | 取消放置/搬家 | `_cancel_place()` / `_cancel_move()`（原有） |

### 代码
| 位置（`src/scripts/ui/main.gd`） | 内容 |
|---|---|
| 107–136 | 移动端状态变量：`_mobile_cache`、`_touch_points`（手指 index → 坐标）、`_touch_down_ms`、`_touch_multi`、`_pinch_dist`、`_lp_fired`、`_hover_hold`，以及常量 `LONG_PRESS_MS=450`、`MOBILE_HOVER_SECS=0.7`、`MOBILE_TAP_SLOP=12` |
| 3586–3601 | `_unhandled_input()` 顶部插入移动端前置分流（详见下方代码） |
 | 3664–3838 | 新增「移动端：平台判断与手势分流」小节：`_is_mobile / _cancel_hint / _finish_hint / _camera_help_hint / _primary_touch / _mobile_input / _start_pinch / _step_pinch / _mobile_tap / _mobile_hover_pulse / _end_mobile_hover / _mobile_tick / _refresh_mobile_cancel / _on_mobile_cancel` |
| 4062–4064 | `_process()` 里挂 `_mobile_tick(delta)`（长按判定 + 高亮倒计时） |

`_unhandled_input` 的前置分流：

```gdscript
func _unhandled_input(event: InputEvent) -> void:
    if _is_mobile():
        if event is InputEventMouse:
            return                      # 模拟鼠标事件丢掉，只认触摸
        if _mobile_input(event):
            return                      # 触摸已处理完
    # ↓ 以下全部是原封不动的桌面分支
```

### 关键实现细节
- **两指只认"先按下的那根手指"的位移**（`_primary_touch()`）：两根手指的 `relative` 都累加会把转速放大一倍，手感像在甩镜头。
- **同帧不重复动作**：`_touch_multi` 一旦置真，本轮手势里的单指拖动不再 `_pan()`，抬指也不再算点击。
- **捏合自算**：`_step_pinch()` 用两指距离比 `_pinch_dist / d` 算缩放倍率，每次夹在 `[0.92, 1.09]` 之间（和原 `InputEventMagnifyGesture` 分支同一个量级）。**没有依赖** `InputEventMagnifyGesture` 在 Android 上是否送达；收到了也照旧走原来的分支（`main.gd:3657` 未改）。
- **缩放/平移/转视角都复用原有函数**，所以跟"纸面边界钳制"（`_clamp_cam_target`）、"俯仰半球钳制"（`CAM_PITCH_MIN/MAX`）自动一致。

### 桌面端
`_is_mobile()` 为 false，一行都不进新代码。`--mobiletest` 会断言桌面 `_orbit / _pan / _zoom` 仍然有效。

---

## 2. 悬停（hover）在手机上不存在

### 问题
`_update_hover()`（`main.gd:3952`）只被 `InputEventMouseMotion` 驱动，负责格子高亮网格 + 提示文案。触屏没有 motion，玩家点下去看不到自己点的是哪一格。

### 改法
移动端点一下 → 先点亮格子，再执行点击；高亮停留 **0.7s** 后自动灭。
- `_mobile_tap()`（3776）：`_mobile_hover_pulse()` → `_click()`。
- `_mobile_hover_pulse()`（3783）：把 `_hover_grid` 先清成 `NO_GRID` 强制重算（同一格连点两次也要重新亮），再调**原有的** `_update_hover(screen)`（染色 + 文案都沿用），记下 `_hover_hold = 0.7`。
- `_end_mobile_hover()`（3790）：到点隐藏 `_hover` 网格，**并且只清掉自己写进提示栏的那一句**（`_hover_hold_hint` 比对），不会把"「花园」放好了"之类的别人写的提示擦掉。

倒计时在 `_mobile_tick()`（3801）里走，`_process` 每帧调一次。

### 桌面端
`_is_mobile()` 为 false → `_mobile_tick` 不跑，`_update_hover` 仍只由鼠标 motion 驱动，行为不变。

---

## 3. 「右键取消」的文案与交互

### 改法
1. **文案收口**：新增 `_cancel_hint() -> String`（3673）与 `_finish_hint() -> String`（3678），桌面返回「右键取消 / 右键结束」，移动端返回「长按取消 / 长按结束」。原来写死的 5 处全部改成调它：

| 原位置 | 现在 | 内容 |
|---|---|---|
| 3968（原 3335） | `_cancel_hint()` | 放置装饰："点这里放下「%s」· …" |
| 3977（原 3344） | `_cancel_hint()` | 搬家："点这里，把东西搬过来 · …" |
| 4462（原 3825） | `_finish_hint()` | 铺地开始："…可以一路刷过去 · …" |
| 4464（原 3827） | `_cancel_hint()` | 放置开始："点纸上的空格放下「%s」· …" |
| 4506（原 3869） | `_finish_hint()` | 铺地续接："…接着点下一格 · …" |
| 8742 / 8745（原 8051/8055） | `_cancel_hint()` | `_start_move()` 的搬家提示 |

   顺带补齐的同类文案：空城提示（`_update_status` 里的 `_camera_help_hint()`，桌面"滚轮/左键/右键"、移动端"单指/双指/捏合"）、帮助正文（`_help_text()`，5282，只替换"看的角度"那一段）、⟲ 复位按钮 tooltip。

2. **长按取消**：`_mobile_tick()`（3801）里，单指按住 ≥ `LONG_PRESS_MS (450ms)` 且位移 < 24px 时：
   - `_placing != ""` → `_cancel_place()`（会退回港湾货币，沿用原逻辑）
   - `_move_from != NO_GRID` → `_cancel_move()`
   - 两者都没有 → **什么都不做**，这一下照旧算点击（不吞操作）
   - 触发后置 `_lp_fired = true`，抬指时不再算点击，避免"取消了又顺手放下去"。

3. **显式「取消」按钮**：`_build_ui` 内新增 `_mobile_cancel_btn`（`main.gd:5042`），复用写心事弹窗那颗 `cancel` 的样式函数 `_ghost_btn()`。
   - 位置：`PRESET_BOTTOM_RIGHT`，`offset_left=-112 / right=-20 / top=-158 / bottom=-116` → 逻辑坐标 `x 608–704, y 922–964`。这一带是入口行（社区/装饰/小游戏/成就/笔记）右侧的空档：入口行按钮实际占 `x 124–596`，底栏主按钮占 `y 974–1054`，**不挡顶栏也不挡底栏**（`--uiprobe` 实测见 §7）。
   - 显隐：`_refresh_mobile_cancel()`（3826）统一算 `_is_mobile() and (_placing != "" or _move_from != NO_GRID)`；入口挂在 `_update_status()` 第一行（10494），另外在 `_start_move()`/`_cancel_move()` 里各补一次（这两处不走 `_update_status`）。
   - 桌面上这颗按钮**永远隐藏**（`--mobiletest` 断言）。

### 桌面端
文案仍返回「右键取消 / 右键结束」，右键分支（`main.gd:3194` 一带）完全没动，按钮不出现。

---

## 4. 屏幕适配与刘海安全区

### 4.1 画幅：`keep` → `expand`，但**只在移动端**
- `src/project.godot` 的 `window/stretch/aspect` **仍然是 `keep`**（只加了注释）。
- 移动端在 `_ready()` 第一行调 `_use_mobile_stretch()`（`main.gd:603`，调用点 611）：
  ```gdscript
  get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
  ```
  必须在建 3D 视口 / UI **之前**切：`_build_viewport()` 和 `_build_ui()` 都按当时的可见区域算尺寸。

**为什么不在 project.godot 里直接改 expand**：那是全局设置，会把桌面一起改掉 —— 全屏 1920×1080 下逻辑画幅会从 720×1080 变成 1920×1080，横向突然多出一大片视野、顶栏被拉得很开，属于实打实的"桌面行为回退"。运行时只对 mobile 生效，等于"手机用 expand、桌面用 keep"，两全。

**expand 下逻辑宽度下界是 720**（数学上必然）：`scale = min(w/720, h/1080)`，所以竖屏再窄也只会得到 720×更高，横向可用宽度永远 ≥ 720。也就是说原来担心的"窄屏顶栏溢出"在 `expand` 下不会发生 —— 见 §7 实测余量 89px。

### 4.2 安全区
`_apply_safe_area()`（`main.gd:3320`）：
1. 只有 `_is_mobile()` 才计算；桌面 / 拿不到安全区 → `top_pad = bottom_pad = 0`，**布局与改前逐像素一致**。
2. `DisplayServer.get_display_safe_area()` 是**物理像素**，换算成逻辑像素：
   ```
   k = 屏幕物理宽度 / 视口逻辑宽度      # 就是 stretch 的缩放系数
   逻辑内边距 = 物理内边距 / k
   ```
   任务里建议的 `DisplayServer.screen_get_scale()` 是**屏幕密度**，只有当设备 dp 宽度正好是 720 时才与 `k` 相等，所以这里用比值而不是密度（两处都在 `--uiprobe` 里打出来对照）。拿不到屏幕尺寸时退回 `window_get_size()`。
3. 内边距夹在 `[0, 64]` 逻辑像素：万一某台设备报的是 dp 而不是 px，也只是少留/多留一点，不会把顶栏推到屏幕中间。
4. 应用对象（顶部整体下移 top_pad，底部整体上移 bottom_pad）：
   | 控件 | 基准 offset |
   |---|---|
   | `_top_row`（顶栏横条） | `11 / 61` |
   | `_status_sub`（顶栏下小字） | `66 / 88` |
   | `_decor_bar`（装饰操作条） | `104 / 156` |
   | `_bottom_wrap`（底栏主按钮） | `-106 / -26` |
   | `_entry_row`（五个入口） | `-158 / -114` |
   | `_hint_wrap`（悬停提示） | `-200 / -162` |
   | `_toast_wrap`（浮动提示） | `-250 / -208` |
   | `_mobile_cancel_btn` | `-158 / -116` |
5. 调用点：`_build_ui()` 末尾（5141）、`_on_window_resize()` 里（3308，转屏/分屏/刘海高度变化）。每次都从上面这套基准常量重算，重复调用是幂等的。

### 4.3 窄屏兜底
移动端额外给城卡加省略能力（`_build_ui` 内，仅在 `_is_mobile()` 时生效）：
- `name_col.custom_minimum_size = Vector2(96, 0)`（最窄留 96px）
- `_status.clip_text = true` + `TextServer.OVERRUN_TRIM_ELLIPSIS`（城名过长自己出省略号）
- `_stat_line` 同上

桌面端不加这层 (`keep` + 720×1080 基准下本来就有 89px 余量，且不希望改变城市名的截断时机)。

---

## 5. Android 生命周期

`_notification()`（`main.gd:506`）：

| 通知 | 行为 |
|---|---|
| `NOTIFICATION_WM_GO_BACK_REQUEST` | `_on_back_request()`：**从上往下一层层关最上面那张面板**，见下表；实在没东西可关才 `get_tree().quit()` |
| `NOTIFICATION_APPLICATION_PAUSED` | `_save_all()` —— 立刻写盘（安卓随时可能收走进程） |
| `NOTIFICATION_WM_CLOSE_REQUEST` | `_save_all()`（桌面关窗口也顺手存一次） |

`_on_back_request()`（518）的关闭顺序（先关"最上面"的那一个）：

```
_ask_panel（确认卡）→ _start_panel（码头，这一层按返回=退出）
→ _cel_panel（庆祝页）→ _game_overlay（小游戏）→ _help（细则）
→ _weekly（周报）→ _notes_panel（笔记）→ _ach_panel（成就）
→ _play_panel（玩法）→ _shop_panel（装饰）→ _community_panel（社区）
→ _modal（写心事）→ _name_modal（起名）→ _rewrite（重写）
→ _detail（建筑详情）→ _guide（新手引导）→ 放置中/搬家中的 cancel
→ _decor_bar（装饰操作条）→ 退出
```

`_save_all()`（588）：
```gdscript
if community.no_save: return      # 自检/出图跑在演示存档上，永不写盘
_save()                # 笔记（NoteStore）
community.save()       # 城镇状态（装饰/货币/心愿…）
NOTIFIER.schedule_after_interval()   # 排下一条"回来看看"
```

**MSAA**：`_build_viewport()`（3273）—— 移动端 `MSAA_DISABLED`，桌面仍 `MSAA_4X`。这块开销在 `gl_compatibility` + 中低端机上很致命，而 720×1080 的纸面风格几乎看不出差别。
（`project.godot` 里的 `anti_aliasing/quality/msaa_3d=2` 作用于主视口，3D 其实渲染在 `SubViewport` 里，真正吃性能的是 `_sub.msaa_3d`，所以改这里才有效。）

---

## 6. 通知调度层（GDScript 侧，已接上 Java）

新文件 `src/scripts/core/notifier.gd`（`class_name Notifier extends RefCounted`，全静态）。

| 内容 | 说明 |
|---|---|
| `INTERVAL_DAYS = 1` / `INTERVAL_SECS = 86400` | 提醒间隔（**1 天一发**；12-19 由 2 天改来，与 `HarborNotify.INTERVAL_MS` 同改） |
| `state_path()` | `ACC.data_dir() + "notifier.json"` —— 与 `account.gd` 的口径一致：私人港湾一人一份、共建港湾共用一份、没登录落回 `user://` |
| `last_notify_unix()` / `set_last_notify_unix(ts)` | 读/写"上次真的发出提醒"的时刻（json 一个字段） |
| `is_due(now)` | 没发过、或已超 `INTERVAL_SECS` |
| `pick_body()` | 从 6 句正文里随机取一条（**仅桌面日志与 `notify_now` 用**，链式排程的文案在 Java 侧，见下方风险） |
| `schedule_next(at_unix)` | 桌面：`print` 日志；移动端：把绝对时刻换算成"还剩几天"→ `_bridge_schedule(days)` |
| `schedule_after_interval(now=-1)` | 便利版：`now + INTERVAL_SECS`（每次打开/写笔记调一次，链式排程从此刻重新起算） |
| `notify_now(title, body)` | 走 `_bridge_notify()`（`showNow`）；**真的发出去了才**更新 `last_notify_unix` |
| `can_notify()` | 桌面恒 false；Android = `available() && permitted()`（留给以后的「提醒」开关） |
| `cancel_all()` | 转发原生 `cancel()`（留给以后的「关掉提醒」） |
| `_bridge()` | 懒加载 + 缓存 `JavaClassWrapper.wrap("com.pengchengai.memoryharbor.HarborNotify")`，桌面/类缺失返回 null 并只警告一次 |
| `_bridge_schedule(days)` / `_bridge_notify(title, body)` | 真实调用：先 `available()` 探活，再 `scheduleAfterDays(double)` / `showNow(String,String)`；返回 bool 供调用方决定要不要记时间 |

**桥的实现方式：`JavaClassWrapper`（Godot 4 内建），不需要 Android 插件（.gdap）。**
Java 侧是静态方法集合类 `com.pengchengai.memoryharbor.HarborNotify`：

```
static boolean available()                  // 桥就位（Context 拿到没）
static boolean permitted()                  // 通知权限（Android 13+）
static boolean scheduleAfterDays(double)    // 主用：从现在起 N 天排一次（链式）
static boolean scheduleAt(long ms)          // 绝对毫秒
static long    nextAt()                     // 下次提醒的毫秒；没排过 0
static void    cancel()                     // 撤回全部
static void    showNow(String title, String body)
```

排程是**链式**的：闹钟到点由原生 `HarborAlarmReceiver` 自己发通知并排下一次，不依赖 App 启动；重启后 `HarborBootReceiver` 补排。所以 GDScript 只需"重新起算"。

**为什么全部走动态调用**（`Engine.get_singleton("JavaClassWrapper")` + 无类型变量）而不是直接写 `JavaClassWrapper.wrap(...)` / `var c: JavaClass`：这两个标识符只在 Android 构建里注册，桌面版写死会在**解析期**报"标识符未定义"，整个工程连桌面都跑不起来。动态取则只有移动端会走这条分支 —— `--headless --quit` 已验证桌面解析通过。

### 调用时机（三处）
| 位置 | 时机 |
|---|---|
| `_ready()` 末尾（`main.gd:1426–1428`） | 每次启动、用户进来之后重新起算（`if not community.no_save`）|
| `_save()`（`main.gd:4093`，仅移动端） | 用户写过一条心事 → 从此刻重新起算 |
| `_save_all()`（`main.gd:588`） | 切后台 / 退出前再排一次 |

**为什么 `main.gd` 用 `const NOTIFIER := preload(...)` 而不是直接写 `Notifier.xxx`**：本工程直接跑二进制、不走编辑器扫描，新写的 `class_name` 不会进 global class cache（工程里已有注释说明这一点，见 `main.gd` 顶部 `DECOR_FX` 那段）。`class_name` 照样留着，将来进编辑器就有了。

### 没有做「提醒」开关的原因
`can_notify()` 已经就位（`--uiprobe` 会打），但开关还需要：偏好持久化 + UI 一行 + Android 13+ 的 `POST_NOTIFICATIONS` 运行时权限请求入口（现有 Java 接口里没有 `requestPermission()`）。这三样里第三样必须改 Java 侧，所以先不做 UI，避免出现"开关点了不生效"的死开关。要开的时候：Java 加 `requestPermission()` → `Notifier.request_permission()` 转发 → 底栏入口加一颗按钮。

---

## 7. 实测数据与自检

### 顶栏余量（`--uiprobe`，无需渲染，headless 可跑）
```
UIPROBE viewport=(720.0, 1080.0) mobile=false stretch=1
UIPROBE top_min=(595.0, 49.0) avail=684.0 margin=89.0
UIPROBE cancel_btn rect=[P: (608.0, 922.0), S: (96.0, 42.0)] visible=false
UIPROBE notifier can_notify=false last=0 due=true
```
- `avail = 720 - 2×18 = 684`；实测最小宽 **595**（任务记的 579 是另一份城名/状态下的值），**余量 89px**。
- `expand` 下逻辑宽度下界恒为 720（§4.1），所以手机竖屏下同一条横栏仍是 684 可用 → 不会溢出。
- 取消按钮 `x 608–704`，入口行按钮实际占 `x 124–596`，**不重叠**。

### 新自检：`--mobiletest`
把 `_mobile_cache` 掰成 1，喂合成触摸事件给 `_mobile_input`，逐条断言；桌面那一套再断言"没被改坏"：

```
$ Godot --path D:/memory-harbor/src --headless --quit -- --mobiletest
MOBILETEST ok=true bad=[]
```
覆盖：桌面文案（右键取消/结束）、桌面 `can_notify()` 必须为 false、桌面 `_orbit/_pan/_zoom` 仍有效、桌面上取消按钮隐藏、移动端文案（长按取消/结束/捏合提示）、1 指拖动只平移不转视角、拖动过的手势不算点击、2 指拖动转视角、捏合缩放、点一下被识别、长按取消生效且按钮随之隐藏、没东西可取消时长按不吞点击、Notifier 状态读写与间隔常量、桌面安全区 0 边距、移动端画幅真切成 EXPAND 而桌面保持 KEEP。

### 回归（改前 / 改后对比，全部一致）
| 自检 | 结果 |
|---|---|
| `--headless --quit` | 无脚本错误（改前改后都干净） |
| `--selftest` | 屏幕→格子反算 5 条 + roundtrip，数值与改前逐字相同（画幅仍 720×1080） |
| `--decortest` | 6 行全 true |
| `--notetest` / `--playtest` / `--pagetest` / `--caretest` / `--gametest` | 与改前逐行相同 |
| `--rultest` | `加层同色=false` —— **改前就失败**，与本次无关 |
| `--movetest` | 本机崩在 `main.gd:745 city.cells.keys()[0]` 越界 —— **改前同样崩**（当前存档没有房子），与本次无关 |

新增诊断入口：`--uiprobe`（打印画幅/安全区/顶栏余量/取消按钮位置）。

---

## 8. 未解决 / 存疑（请主理人重点看这几条）

1. **真机未验证**（最大风险）。Windows 上 `OS.has_feature("mobile")` 恒为 false，`--mobiletest` 只验证了**分流逻辑**，没验证 Android 上真实的事件序列（例如两指按下时 `InputEventScreenTouch.index` 是否稳定、`_unhandled_input` 收到的先后顺序）。需要的真机验收项：
   - 单指拖动是否只平移、双指拖动是否转视角、捏合是否缩放（三者互不串味）；
   - 两指松开其中一根后，剩下那根不能突然开始平移/误触点击；
   - 竖屏/横屏各一次（横屏时 `safe_top` 左右内边距我们**没有**处理左右，见第 3 条）。
2. **安全区换算的数值没真机核对**。公式用的是"物理宽/逻辑宽"，并夹在 64px 内。挖孔屏 + 底部手势条的实际内边距请在真机上截图核对（`--uiprobe` 会把 `safe / scale / screen` 打出来）。
3. **横屏左右安全区未处理**。只做了 top/bottom 内边距（任务要求如此）。如果将来要做横屏，左右刘海需要另外加 left/right padding。
4. **`InputEventMagnifyGesture` 在 Android 是否送达未验证**。即使不送达，`_step_pinch()` 自算的捏合也能用；两条路同时到会有一点点额外缩放（不会破图），可接受。
5. **对 `emulate_mouse_from_touch` 的隐式依赖**：移动端在 `_unhandled_input` 里把鼠标事件整条丢掉，前提是触摸会生成模拟鼠标事件给 Control / 小游戏。**如果哪天把这个 project setting 关掉，所有按钮和小游戏会同时失效**（不只是本功能）。已在代码注释与本文写明。
6. **长按阈值 450ms 与"慢一点的点击"冲突**：放置/搬家模式下，按下超过 450ms 才抬起会被判成长按取消。有显式「取消」按钮和提示文案兜住；真机手感如果太灵敏，把 `LONG_PRESS_MS` 调到 600 即可（`main.gd:135`）。
7. **`_start_panel`（码头）按返回 = 直接退出**：因为它是栈底，上面没有可关的东西。如果希望"在登录页按返回退到游戏"，需要再定一层语义（但游戏此时还没进来，暂按退出处理）。
8. **桌面切窗口宽高比**：`keep` 不变，所以 16:9 全屏下仍然是上下黑边（与改前一致）。如果以后想让桌面也吃满，把 `_use_mobile_stretch()` 的 `_is_mobile()` 判断去掉即可。
9. **`mg_fishing.gd:209–216` 同时处理 `InputEventMouseButton` 与 `InputEventScreenTouch`**：触摸时会 `_cast_to()` 两次。因为该函数是幂等的（同一个落点重设一遍），**没有可见影响**，为控制改动面本次未动它。
10. **通知桥已接上（`HarborNotify`），但真机整条链路未验证**：`--headless` 跑在桌面上，只验证了"桌面分支不碰 Java"与解析通过。真机需要确认：`JavaClassWrapper.wrap` 能拿到类、`available()/permitted()` 的返回值、`scheduleAfterDays(1.0)` 返回 true、1 天后真的弹通知、重启后 `HarborBootReceiver` 补排。观察点：`adb logcat | grep -i godot`，以及 `--uiprobe` 打出的 `notifier can_notify=…`。
11. **通知文案两处维护**（结构性风险）：链式排程的正文由原生 `HarborAlarmReceiver` 自己轮换（`scheduleAfterDays` 只收天数，传不了字符串），GDScript 侧 `Notifier.BODIES` 只用于桌面日志与 `notify_now`。**两边必须保持一致** —— 建议把 `Notifier.BODIES` 的 6 句直接搬到 Java 侧，或反过来让 Java 侧只存一个索引由 GDScript 决定；现在两处各一份，改文案容易漏。
12. **通知权限**：Android 13+ 需要 `POST_NOTIFICATIONS` 运行时权限。现有 Java 接口只有 `permitted()` 没有 `requestPermission()`，所以 GDScript 侧只做"检测"不做"请求"，也没做 UI 开关（见 §6 末尾）。
13. **`schedule_next(at_unix)` 的语义映射**：因为原生主入口是"从现在起 N 天"，我把绝对时刻换算成剩余天数再交过去。链式排程下两者等价（调用点都是"现在 + 1 天"）；如果以后要排一个很久以后的精确时刻，应该改用 `scheduleAt(ms)`，目前未接。
14. **无操作闪退抓不到现场**：`CrashLogger` 只覆盖 Java 未捕获异常；原生崩溃（SIGSEGV/SIGABRT）、被 LMK/OOM 杀、GL 上下文丢失都"没有异常就没了"。12-19 补了 `GodotApp.Heartbeat` → `heartbeat.log`（20 秒一行：前后台 / 堆 / 系统内存 / importance），排查口径与假设排序见 **`docs/architecture/crash-triage.md`**。

---

## 9. 改动文件清单

| 文件 | 改动 |
|---|---|
| `src/scripts/ui/main.gd` | 增量插入（10692 行，改前 9995 行）：变量 107–136、生命周期 496–600、自检 3049–3231、安全区 3320–3361、`_unhandled_input` 3586–3601、移动端小节 3664–3838、UI 构建内 4 处（name_col/_status/_stat_line 省略、`_mobile_cancel_btn`、`_apply_safe_area` 调用）、文案 6 处 |
| `src/scripts/core/notifier.gd` | **新增**（约 190 行）：状态读写 + `schedule_next/schedule_after_interval/notify_now/can_notify/cancel_all` + `JavaClassWrapper` 桥（`HarborNotify`） |
| `src/project.godot` | 只加注释；`stretch/aspect` 保持 `keep`。**主理人加的两行没动**：`window/handheld/orientation=1`、`textures/vram_compression/import_etc2_astc=true` |
| `docs/architecture/android-adaptation.md` | 本文 |
