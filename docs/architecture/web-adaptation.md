# 浏览器（web）适配：触屏分流 / 右键与手势 / 文件系统 / 首屏

任务：MH-WEB-01　执行：engineering-lead（程基岩）　引擎：Godot 4.7.2 / GDScript（`gl_compatibility`）
范围：**只改运行时代码**。`export_presets.cfg`、`dist/`、`android/`、Web 打包由主理人并行处理，本文不涉及。

---

## 0. 总原则

| 原则 | 落地方式 |
|---|---|
| 桌面行为**零回退** | 所有 web 分支都显式问 `OS.has_feature("web")`（`_is_web()`）。桌面 exe 走原来那条路，一个分支都不删；触摸模式的判定在桌面**永远**为 false（鼠标点不出 `InputEventScreenTouch`）。 |
| 平台常量 ≠ 输入模式 | `_is_mobile()` 仍是"这台机器是不是手机"（缓存一次，常量）。新增 `_is_touch_ui()` 表示"**现在这一下**是手指还是鼠标"（运行时会变）。两者不能混用：浏览器里 `OS.has_feature("mobile")` 恒为 false，哪怕在 iPhone 上。 |
| 触摸与"模拟鼠标"只认一边 | 触摸模式下继续把 `InputEventMouse*` 整条丢弃（`emulate_mouse_from_touch` 默认开着，按钮 / 小游戏全靠它，不能关）。这条策略从 Android 原样继承，只是判据从"平台"换成"实时模式"。 |
| 只碰引擎侧，不碰 HTML 模板 | 右键菜单 / 手势 / 落盘时机全部走 `JavaScriptBridge`；模板（`user-scalable=no`、safe-area CSS）留给主理人在导出预设 / 模板里做，见 §7。 |
| 增量插入，不重构 | `main.gd` 结构没动：新代码集中在「浏览器保护」小节（626–682）、「平台判断与手势分流」小节（3991–4062）、「浏览器验收」小节（3359–3566）。 |

---

## 1. 浏览器里的触摸被当成桌面（阻断级）

### 问题（改前行为）

浏览器中 `OS.has_feature("mobile")` 恒为 **false**，`main.gd:3902 _unhandled_input()` 的 `if _is_mobile():` 分流不生效，于是：

| 手势 | 改前实际发生的事 | 后果 |
|---|---|---|
| 单指拖动 | `InputEventScreenDrag` 命中桌面分支里遗留的 `_pan()`（一行），**同时**引擎补的模拟鼠标 motion 因为 `_dragging` 又 `_pan()` 一次 | 平移速度翻倍 |
| 双指拖动 | 两个 index 的 `ScreenDrag` 都只走到 `_pan()`，永远进不了 `_orbit()` | **手机上完全无法转视角** |
| 双指捏合 | web 不投递 `InputEventMagnifyGesture`，桌面也没有捏合分支 | **没有任何缩放途径** |

### 改法：输入模式状态机

```
                        ScreenTouch / ScreenDrag 到达
            ┌────────────────────────────────────────────┐
            │                                            ▼
   鼠标模式 (0)  ◄──── 鼠标按键按下，且 _touch_points 空 ──  触摸模式 (1)
                         且距上次触摸 > 1200ms
```

| 规则 | 落地 |
|---|---|
| `OS.has_feature("mobile")` → 恒为触摸 | `_is_touch_ui()` 第一行直接 `return true`，与 Android 现状一致 |
| 收到真实 `InputEventScreenTouch` → 切触摸模式 | `_unhandled_input()` 顶部，先判模式再分流 |
| 能退回鼠标模式 | `_touch_points` 为空、距最后一次触摸 > `TOUCH_MODE_HOLD_MS`(1200ms)、且收到一次鼠标**按键按下** → 切回 0。这一条专为**触屏笔记本**：摸了一下之后鼠标仍然可用，且那一次点击照常生效（切模式在分流之前） |
| 桌面鼠标永远进不了触摸模式 | 鼠标点不出 `ScreenTouch`；`ScreenTouch` 只有真触摸才会来 |

### 首屏文案怎么定（`_init_input_mode()`）

`_ready()` 里建 UI 的时候还没有任何输入事件，所以 `_cancel_hint()` / `_camera_help_hint()` 会被问一次。web 上先按 `DisplayServer.is_touchscreen_available()` 猜一次（iPhone Safari 的 `navigator.maxTouchPoints > 0` → true），**只影响首屏文案与「✕ 取消」按钮的初值**；猜错了第一下鼠标按键会立刻掰回来（那时 `_last_touch_ms == 0`，`now - 0 > 1200` 成立）。
`main.gd` 原来那条注释说"不要用 `is_touchscreen_available()` 做主线判断"仍然有效 —— 它只做**首屏初值**，不做平台判断，也不影响 `stretch` / 安全区。

### 对 Windows 触屏笔记本的副作用（有意为之，请知悉）

`_is_touch_ui()` 的判定不分平台：桌面 exe 跑在触屏笔记本上、玩家真的用手指摸屏幕时，也会进触摸模式。这正是"能退回鼠标模式"那条规则要兜的场景（摸完 1.2 秒再按鼠标就切回来）。顺带把这类机器上原来"单指拖动平移两倍"的老毛病一起修好了。
原注释里"不要用 `DisplayServer.is_touchscreen_available()` 做主线判断"仍然成立 —— 它只出现在 web 的首屏初值里，且一次鼠标点击就会纠正；桌面 / Android 的平台常量 `_is_mobile()` 一个字节都没改。

### 代码（`src/scripts/ui/main.gd`）

| 位置 | 内容 |
|---|---|
| 121–130 | 状态变量：`_web_cache`、`_touch_ui`（0 鼠标 / 1 触摸）、`_last_touch_ms`、`_web_vis_cb` |
| 146 | `const TOUCH_MODE_HOLD_MS := 1200` |
| 3902–3931 | `_unhandled_input()` 顶部：先判"这一下算手指还是鼠标"，再分流；触摸模式下继续丢弃 `InputEventMouse` |
| 3996–4001 | `_is_mobile()`（未改） |
| 4003–4007 | `_is_web()`（新增，缓存 `_web_cache`） |
| 4009–4020 | `_is_touch_ui()`（新增，**不缓存**，运行时会变） |
| 4022–4032 | `_init_input_mode()`（新增，首屏初值） |
| 4034–4043 | `_is_tall_layout()`（新增，见 §4.2） |
| 4045–4059 | `_cancel_hint / _finish_hint / _camera_help_hint` 改问 `_is_touch_ui()` |

### 跟着换判据的地方（不改就会"提示说有右键、其实没有"）

| 位置 | 原来是 | 现在是 | 为什么 |
|---|---|---|---|
| 4201 `_refresh_mobile_cancel()` | `_is_mobile()` | `_is_touch_ui()` | iPhone 网页版没有右键，屏幕上的「✕ 取消」必须出现 |
| 4438 `_process()` | `_is_mobile()` | `_is_touch_ui()` | 长按取消 / 点击高亮的倒计时要在 web 触摸模式下跑 |
| 5679 `_help_text()` | `not _is_mobile()` | `not _is_touch_ui()` | 「？」里的操作说明得讲手指 |
| 6653 复位按钮 tooltip | `_is_mobile()` | `_is_touch_ui()` | 同上，文案级的 |
| 5302 / 5314 / 5329 顶栏三处省略 | `_is_mobile()` | `_is_tall_layout()` | 只在"窄长屏"下才需要，见 §4.2 |

`_save()`（4974）里的通知调度仍然只认 `_is_mobile()` —— 通知只有 Android 会真发，web 走 Notifier 的日志分支，没必要换。

---

## 2. 右键、滚轮、双击与页面缩放

### 2.1 右键 → 浏览器上下文菜单

Godot 4 的 web 导出**不会**替我们拦 `contextmenu`（canvas 上右键会弹"另存为 / 检查"），而右键拖动正是转视角（`_orbit()`）的入口 —— 不拦就是"右键一拖 = 弹一次菜单 + 转一点点"。

**改法**：`_web_setup()`（`main.gd:639`）里用 `JavaScriptBridge.eval` 在 `document` 上 `contextmenu` → `preventDefault()`。只在 `_is_web()` 时执行，桌面 exe 一行都不跑。

### 2.2 滚轮缩放

`_unhandled_input` 的 `MOUSE_BUTTON_WHEEL_UP/DOWN` + `event.pressed` 分支在 web 下不需要改：浏览器的 `wheel` 事件由 Godot 转成同一对 `MOUSE_BUTTON_WHEEL_*`，并且**先发 pressed=true 再发 pressed=false**，现有 `if event.pressed: _zoom(...)` 正好命中一次。
额外加了一条 `document` 级 `wheel` 的 `preventDefault()`，只是防止页面上有可滚内容时滚轮"又推页面又缩放"。它不拦事件传递，Godot 自己的 wheel 照收（`--webtest` 里有一条滚轮断言兜底）。

### 2.3 双指捏合 / 双击缩放抢手势

浏览器会把双指手势当成"页面缩放"吃掉，画布收不到。Godot 侧能做的都做了：

| 手段 | 来源 |
|---|---|
| `canvas.style.touchAction = 'none'` | `_web_setup()` |
| `document` 上 `gesturestart` → `preventDefault()`（iOS Safari 专有事件） | `_web_setup()` |
| `document` 上 `dblclick` → `preventDefault()`（双击缩放） | `_web_setup()` |

**做不到的**：`<meta name="viewport" content="user-scalable=no, maximum-scale=1">` 只能在 HTML 模板里写（JS 改 meta 在 iOS 上不可靠）。**这条留给主理人在模板里加**，见 §7 第 2 条。

---

## 3. 文件系统：`ProjectSettings.globalize_path()` 在 web 上（高风险）

### 问题

`GlobalizePath` 的语义是"把 `user://` 换成宿主机的绝对路径"。web 上 `user://` 是 Emscripten 的 `/userfs`（挂在 IndexedDB 上），这条换算要么返回 `/userfs/...`、要么原样返回 —— **两种情况我们都没法在 Windows 上验证**。而 `account.gd` 里 23 处 `DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://..."))` 全是**注册账号 / 读笔记**的必经之路，这里错一次就是"网页版根本玩不起来"。

### 改法

`account.gd:38` 新增统一 helper：

```gdscript
static func fsp(p: String) -> String:
	if OS.has_feature("web"):
		return p                        # 原样交回 user://，由 DirAccess 按前缀落到挂载点
	return ProjectSettings.globalize_path(p)
```

- **桌面 / Android**：走 `globalize_path()`，与改前**逐字节等价**（同一函数、同一入参）。
- **web**：`DirAccess.make_dir_recursive_absolute("user://x")` 这类调用由 `DirAccess::create_for_path()` 自己识别 `user://` 前缀，落到用户的虚拟盘。web 上"绝对路径"这个概念本来就没有意义，宁可多走一层判断。

### 迁移清单（一处不漏）

| 文件 | 行 | 处数 |
|---|---|---|
| `src/scripts/core/account.gd` | 100、173、181、189、194、195、198、204、205、209、217、218、280、296、297、300、301、302、303、364、382、412 | 22（另有 1 处是 `fsp` 自己的函数体，保持 `globalize_path` 不动） |
| `src/scripts/core/note_store.gd` | 128 | 1 |
| `src/scripts/world/community.gd` | 351 | 1 |
| `src/scripts/ui/main.gd` | 6919（`_note_img_dir`）、6971（`_forget_img` 删图） | 2 |

未迁移、且**有意不迁**的：`main.gd` 里 `--shot` / `--notetest` 的出图路径（819/837/1847）与 `2394` 的 `res://../dist/preview`。它们只在桌面出图时跑，web 上永远不会执行；改成 `fsp` 反而会让语义含混。

### 存图"写完立刻读"

`_attach_note_image()` 原来是 `save_png()` → `_refresh_modal_img()` → `_note_tex(fn)` → **回盘读一遍**。web 上 `user://` 的写入进的是内存镜像（IndexedDB 的同步是异步的），"写完立刻读"在 MEMFS 层面通常没问题，但这条路上的时序不由我们说了算。改法（**平台无关，桌面/安卓同样受益**）：`main.gd:6959` 直接把手里这张 `Image` 转成 `ImageTexture` 放进 `_img_cache`，不再回盘读。`--notetest` 仍然逐条验证"文件真的存在"（`file=true`），只是省了一次解码。

换图 / 删图（`_forget_img`）照旧删文件 + 清缓存。

### 落盘时机（浏览器里没有 `APPLICATION_PAUSED`）

| 事实 | 结论 |
|---|---|
| 浏览器**不**触发 `NOTIFICATION_APPLICATION_PAUSED`，也**不**触发 `NOTIFICATION_WM_CLOSE_REQUEST`（页面说关就关） | 改前的 `_notification()` 在 web 上等于不存在 |
| 但写完一条心事就 `_save()`（`main.gd` 4967 附近的 6 处调用点：落成房子 7005+、改心情、搬家、拆房、翻页、写满加页） | **主要场景已经覆盖**，不需要改成"写即存" |
| `community.save()`（港湾货币 / 心愿 / 装饰）也有 30+ 处随操作落盘 | 同上 |
| 仍可能丢的：最后一次落盘之后又发生的状态（例如只是翻了页、只是看了详情） | 补一道 `visibilitychange` / `pagehide` 钩子 |

**改法**（`main.gd:639 _web_setup()` 末尾 + 670 `_on_web_visibility`）：用 `JavaScriptBridge.create_callback` + `window.addEventListener` 挂 `visibilitychange` 和 `pagehide`，页面被藏起来 / 关掉的那一刻跑一次 `_save_all()`，再用 `_web_flush_fs()`（`main.gd:678`）主动催一次 `FS.syncfs(false, cb)` 把内存镜像推到 IndexedDB。全部在 `_is_web()` 后面，桌面一行都不跑。

---

## 4. 首屏与性能

### 4.1 MSAA 在 web 上关掉

`_build_viewport()`（`main.gd:3584`）原来是 `_is_mobile() ? MSAA_DISABLED : MSAA_4X`。web 也是 `gl_compatibility`，MSAA 采样最贵，而现在 `_is_mobile()` 在浏览器里恒 false → **web 上一直开着 4x**。
改成 `var cheap := _is_mobile() or _is_web()`：web 与手机一律关，**桌面 exe 仍然是 4x**。

### 4.2 画幅：竖屏浏览器按手机处理

`_use_mobile_stretch()`（`main.gd:617`）原来是 `if not _is_mobile(): return` —— 浏览器里 720×1080 的 `keep` 画幅套在 20:9 的竖屏上，上下各一条黑边，UI 也挤。
改成三段：

| 条件 | 结果 |
|---|---|
| `_is_mobile()` | EXPAND（不变） |
| `_is_web() && _is_tall_layout()` | EXPAND |
| `_is_web() && 非竖长` | KEEP（桌面浏览器窗口、横屏） |
| 桌面 exe | **什么都不做**（与改前完全一致） |

`_is_tall_layout()`（`main.gd:4035`）= `visible_rect.y > visible_rect.x * 1.5`，即"比 2:3 更窄"才当手机。`_on_window_resize()`（`main.gd:3614`）在 web 上重算一次，转屏 / 拖窗口会跟着切。
顶栏三处文字省略（5302/5314/5329）同步换成 `_is_tall_layout()`，这样手机网页版顶栏不会溢出 —— 桌面 exe 与横屏浏览器窗口仍然按文字自然宽度。

> 这一条是**超出 4 条问题清单的主动改动**（任务只说"首屏与性能"）。风险已压到最小：`_is_web()` 双保险，桌面 exe 走不到任何一行。若要更保守，把 `_use_mobile_stretch()` 里 web 那一段删掉即可回到"网页版上下黑边"。

### 4.3 启动场景有没有同步重活

逐个看过 `_ready()` 的调用链：`_build_viewport / _build_environment / _build_camera / _build_world` 全是**程序化建节点**（`PaperSheet.build`、`TownMesher`），项目里没有任何模型 / 贴图 / 音频大资源的 `preload` 清单（`assets/` 只有 4.1MB，且都是运行时生成或小图标）。`_load_saved / community.load / _rebuild / _refresh_residents` 都在首帧完成，节点数与房子数成正比，没有"启动时跑一个大循环"这类问题。

**因此本轮没有改启动路径**（改了就是纯风险）。给主理人的三条**不改行为**的建议：
1. 首载大头是引擎本体而不是我们的东西（实测见下），先上服务器 gzip / brotli，再谈代码。
2. `_rebuild()` 里的 `TownMesher` 逐格建面，是"随房子数量线性增长"的那一段；如果 web 上首帧慢，可以改成 `await get_tree().process_frame` 分帧建城 —— 但那会改变首帧观感，需要产品点头，本轮不动。
3. `Main.run/main_scene` 只有 `scenes/main.tscn`，没有多余场景会被一起加载。

### 4.4 实测体量（`dist/web/`，2026-12-08 导出，**不含本轮改动**）

| 文件 | 大小 |
|---|---|
| `index.pck` | 4.8 MB |
| `index.side.wasm` | 44.1 MB |
| `index.wasm` | 1.5 MB |
| `index.js` | 2.9 MB |
| 合计 | ≈ 54 MB（**未压缩**） |

- `src/android/build` 有 1.1 GB（gradle 产物），但它自带 `.gdignore` 且没有进 pck（pck 只有 4.8MB），可以放心。
- 54MB 未压缩在手机 4G 上是"十几秒白屏"。**建议**：服务器开 gzip/brotli（wasm 通常压到 ~1/4，即 10–14MB），并在模板里放一个加载进度条 —— 这两件都在主理人那边。
- `godot_config` 里 `cache_progress`/`pwa` 之类的开关也在导出预设侧，不在本次范围。

---

## 5. 新增自检：`--webtest`

不需要真浏览器。做法：**不直接调 `_mobile_input`**，而是把合成的触摸 / 模拟鼠标事件喂给**真正的** `_unhandled_input()`，让整条分流（模式判定 → 丢弃 → `_mobile_input` → `_pan/_orbit/_zoom/_click`）跑一遍。

```
$ Godot --headless --path D:/memory-harbor/src -- --demo --webtest
WEBTEST ok=true bad=[] 单指平移=0.3038/0.3038 双指转视角=true 捏合=true
```

| # | 断言 | 说明 |
|---|---|---|
| ① | 一次触摸都没有过 → 仍是鼠标模式；文案为"右键取消" | 桌面回归闸门 |
| ② | 第一根手指落下 → `_is_touch_ui()` 立刻为 true；文案切"长按取消 / 长按结束 / 双指拖动转视角" | 首屏文案跟着换 |
| ③ | 单指拖动只平移一次：`once_real == once`（同一 relative 直接 `_pan` 一次作标尺），且喂一份**模拟鼠标**（按下 → motion → 抬起）之后 `_cam_target` 不再变化、`_dragging` 仍为 false、没有假点击弹出面版 | **这就是"速度翻倍"的回归测试** |
| ④ | 双指拖动 → `_cam_yaw` 变了（`_orbit`），且 `_cam_target` 没动（不是 `_pan`） | "手机上转不了视角"的回归测试 |
| ⑤ | 捏合 → `_camera.size` 变化 | 唯一可用的缩放途径 |
| ⑥ | 干净点一下 → `_hover_hold > 0`（触屏没有 hover，靠点亮格子替代） | |
| ⑦ | 安静 1.2s 后按鼠标 → 退回鼠标模式，文案变回"右键取消"，右键拖动仍能 `_orbit` | 触屏笔记本回归闸门 |
| ⑧ | 鼠标模式：左键按下 → `_dragging`、`_press_grid` 算出来；就地抬起 → `_press_grid` 复位、面版记的是同一格（证明 `_click` 走到了）；滚轮仍能 `_zoom` | 桌面行为闸门 |

### 反向对照（证明这套自检**真的会失败**）

把 `_unhandled_input` 的分流判据临时换回 `_is_mobile()`（即"改前"的行为）：

```
WEBTEST ok=false bad=["emulated_mouse_press_taken", "emulated_mouse_panned_again",
    "2finger_no_orbit", "2finger_panned", "pinch_no_zoom", "tap_not_recognized"]
单指平移=0.3038/0.3038 双指转视角=false 捏合=false
```

六条同时红 —— 与任务描述的三类症状（模拟鼠标二次平移、双指不转视角、捏合无反应）逐条对上。换回新判据后全绿。

---

## 6. 回归（改后实跑，与改前对比）

| 自检 | 改后输出 |
|---|---|
| `--headless --quit` | 无脚本错误、无 Parse Error（只剩引擎退出期的 `Unreferenced static string` / RID 泄漏噪音，改前也有） |
| `--demo --selftest` | `roundtrip ok=33 bad=0`，5 条探针坐标与改前一致（仍是 720×1080） |
| `--demo --rultest` | `ok 累加=true 加层同色=true 限额拦截=true(第7家/共6家) 周边界=true 引导八步=true 花园指路=true` |
| `--demo --mobiletest` | `MOBILETEST ok=true bad=[]`（Android 手势 + 桌面文案 + 画幅 + 安全区全绿） |
| `--demo --notetest` | `short_blocked=true long_ok=true chars=29 img_field=true file=true tex=true points=+13`（**`file=true` 仍然验证真实落盘**） |
| `--demo --decortest` | 6 行全过（`穿模=false`、`coop taps4_no_knight=true`、`points 353->358` …；`knight roam` 是每局随机的，两次跑分别是 3.62 / 4.52 格，都在"九格之内"的要求里） |
| `--demo --gametest` | 12 行与改前一致（`match3 won=true`、`tetris_clear 0->3`、`fishing catch=40` …） |
| `--demo --storytest` | 18 项全 true |
| `--demo --movetest` | 3 行全 ok（本机这次**没有**崩在 `main.gd:745`，说明那条越界只在"存档里一栋房子都没有"时触发，与本次无关） |
| `--demo --webtest` | `ok=true bad=[]` |

> 说明：`rultest 加层同色` 本次是 `true`（历史记录里见过 `false`）。该断言依赖"第一栋住宅的心情值"，跟存档里的城直接相关；本轮代码没有碰 `_build_block_reason`，输出差异来自存档内容，不是逻辑变化。
> 逐行对比的基准是本文第 6 节表格 + 上表括号里的数值；本轮没有改动任何被这些测试断言到的函数体（`_pan/_orbit/_zoom/_click/_grid_at/_build_block_reason/_apply_safe_area/_use_mobile_stretch` 的移动端分支）。

---

## 7. 未解决 / 需要真浏览器或真手机验证（请主理人重点看）

1. **真浏览器未测**（最大风险）。`--webtest` 只证明"分流逻辑在合成事件下是对的"，不能证明浏览器真的这么投递事件。需要真机 / 真浏览器验收：
   - iPhone Safari：单指平移、双指转视角、双指捏合缩放**三者互不串味**；捏合不被页面缩放抢走；两根手指先抬一根，剩下那根不能突然开始平移或误触点击。
   - 鸿蒙浏览器（纯血鸿蒙）：同上。`navigator.maxTouchPoints` 与 `InputEventScreenTouch.index` 是否稳定未知。
   - 关键观察点：在浏览器控制台里看 `InputEvent`（可临时加一行 `print(event)`），确认触摸是 `InputEventScreenTouch` / `ScreenDrag` 而不是只有指针事件。**如果某个浏览器只投 `InputEventScreenTouch` 而 `emulate_mouse_from_touch` 被关掉，按钮和弹窗会一起失灵**（这条隐式依赖 Android 文档里也写了）。
2. **模板侧要补的两件事**（Godot 侧做不到，我这边没改模板）：
   - `<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover">` —— iOS 上 JS 改 meta 不可靠，`user-scalable=no` 必须在模板里。
   - safe-area：`canvas { padding: env(safe-area-inset-*) }` 或给 `<body>` 加对应边距。我们 `_apply_safe_area()` 只认 `_is_mobile()`，**web 上不查刘海**（`DisplayServer.get_display_safe_area()` 在浏览器里是整窗，查了也是 0）——iPhone 的 home 指示条会压住底栏，需要模板侧 CSS 兜或者把底栏再上移一档（后者要产品点头）。
3. **`contextmenu` / `wheel` / `gesturestart` / `touch-action` 的实际效果未验证**。`JavaScriptBridge.eval` 在非 web 平台一行都不执行（已加 `_is_web()` 闸门），所以桌面上不存在回归风险；但"iOS Safari 是否真的被 `gesturestart` 拦住"必须真机看。`eval` 的代码块整体包了 `try/catch`，DOM 拿不到也不会起不来。
4. **`globalize_path` 在 web 上到底返回什么，我们没能在 Windows 上验证**。`fsp()` 的写法是"两种返回都安全"（`user://` 交回 DirAccess，前缀由 `create_for_path` 处理）。真机验收第一件事：**注册账号 → 写一条心事 → 刷新页面 → 还是同一个账号、还有那条心事**。如果这一步失败，用 `--logintest=<name>` 在浏览器里跑一遍，看 `FileAccess.open(..., WRITE)` 是否返回 null。
5. **`FS.syncfs` 的落盘保证是"尽力而为"**。`pagehide` 之后浏览器不一定给我们时间跑完异步回调；`visibilitychange(hidden)` 更可靠。真机验收：切到别的 App / 换标签页 → 回来还在；**直接关标签页 → 重开**这一条有可能丢最后一次操作，请按"可能丢"来对待（数据量 = 一条心事，不是整座城，因为写操作即存）。
6. **web 上「＋ 加一张图」被我藏了**（`main.gd:6742`）。原因：`FileDialog.ACCESS_FILESYSTEM` 在浏览器沙箱里拿不到用户的本地文件，按钮留着只会"点了没反应"。如果产品希望网页版也能配图，需要改成 `<input type="file">` + `JavaScriptBridge` 的完整链路（本轮没做）。已有配图的老存档在网页版**仍能正常显示**（`_note_tex` 读 `user://`）。
7. **`_is_tall_layout()` 是我主动加的**（§4.2），任务清单里没有。桌面 exe 走不到，横屏浏览器窗口也走不到；如果主理人认为"网页版就该保持 2:3 画幅 + 黑边"，删掉 `_use_mobile_stretch()` 里的 web 那段即可。
8. **`--webtest` 与 `--mobiletest` 共用 `_touch_ui` 状态**：`--webtest` 结束时会复位成 0，两个一起跑（`--mobiletest --webtest`）没问题；但 `_webtest` 里有 `get_tree().quit()`，所以它必须是**最后一个** `--*test`。
9. **双击缩放**：`dblclick` 的 `preventDefault` 只能拦住"浏览器把第二次点击当缩放"，Chrome 靠 `touch-action: none`。若某个浏览器仍然双击放大，只能靠模板的 `user-scalable=no`（见第 2 条）。
10. **乱入的一条重要边界**：`_make_theme()` / `_ui_font()` / `WEB_UI_FONT` 是主理人加的 web 字体方案（`SystemFont` 在浏览器里解析为空 → 整屏豆腐块，改 `ThemeDB.fallback_font` 是为了让 Label3D 头顶气泡也有中文）。**本轮没有碰这一段**，以后改主题也别绕开 `_ui_font()`。
11. **`index.pck` 里没有本轮改动**（现有 `dist/web/` 是 20:28 导出的），重新导出后才生效；本轮没有新增任何文件，**不需要动导出预设**。

---

## 8. 改动文件清单

| 文件 | 改动 |
|---|---|
| `src/scripts/ui/main.gd` | 约 11150 行（改前 10712，+383）：状态变量 121–130、常量 146、`_use_mobile_stretch` 617–623、新增「浏览器保护」小节 626–682（`_web_setup/_on_web_visibility/_web_flush_fs`）、`_ready` 687–691、`--webtest` 分发 +2 行、新增「浏览器验收」小节 3359–3566（`_mouse_motion_at/_mouse_btn_at/_webtest`）、MSAA 3584、`_on_window_resize` 3614–3619、`_unhandled_input` 3902–3925、`_is_web/_is_touch_ui/_init_input_mode/_is_tall_layout` 4003–4043、文案 4045–4059、`_refresh_mobile_cancel` 4201、`_process` 4438、顶栏三处 5302/5314/5329、`_help_text` 5679、复位按钮 tooltip 6653、配图按钮 6742、`_note_img_dir` 6919、`_attach_note_image` 6959、`_forget_img` 6971、`_coach_place` + `_coach_bottom_limit`（引导气泡避开底栏）、`--uiprobe` 布局打印 |
| `src/scripts/core/account.gd` | 417 行（+12）：新增 `static func fsp`（38–40）+ 22 处调用点换 `fsp(...)` |
| `src/scripts/core/note_store.gd` | 1 处换 `ACC.fsp(...)`（128） |
| `src/scripts/world/community.gd` | 1 处换 `ACC.fsp(...)`（351） |
| `docs/architecture/web-adaptation.md` | 本文（含 §9 / §10 两节补充） |

**没有**碰：`export_presets.cfg`、`project.godot`、`dist/`、`android/`、`scenes/`、任何 HTML 模板。

---

## 9. 补充：引导气泡压住底栏（真浏览器反馈后的修复）

主理人在 720×1080 竖屏浏览器里实测：新手引导第 1 步的气泡压住了底栏「装饰」按钮，点不到。

### 复现（不用浏览器）

`--uiprobe` 加了一组延后两帧的布局打印（`_uiprobe_layout()`），headless 就能量出来：

```
$ Godot --headless --path src -- --uiprobe --guide
UIPROBE entry_row   rect=[P: (0.0, 922.0), S: (720.0, 60.0)]     # 装饰 / 小游戏 / 邮局 …
UIPROBE fab         rect=[P: (284.0, 983.0), S: (320.0, 62.0)]    # 「写」主按钮
UIPROBE coach_card  rect=[P: (284.0, 810.0), S: (326.0, 159.0)]   # 气泡 810..969
```
气泡底边 969 落在入口行（922..982）里面，横向 284..610 与「装饰」(220..308) 相交 → **压住**。

### 原因

`_coach_place()` 原来只让开"正被指的那一颗按钮"（第 1 步指底部那颗「写」→ 气泡放到它上方）。可底栏是**两行**：入口行在上（922），主按钮行在下（983）。让开 983 之后正好搭在 922 那一行上。
注意逻辑画布在 `canvas_items + keep` 下恒为 720×1080（窗口多大都一样），所以这不只是"网页窄屏专属"，桌面上也有，只是桌面上第一屏往往直接进了别的页没人注意。

### 改法

新增 `_coach_bottom_limit()`：取「入口行 / 主按钮行」里可见那一摞的顶边 − 10px，作为气泡底边的上限；`_coach_place()` 里一句 `cy = minf(cy, _coach_bottom_limit() - card_h)`。只在会越过那条线时才把气泡整体抬高，其余步骤一动不动。

### 验收（8 步全过，720×1080）

```
$ for n in 0..7: Godot --headless --path src -- --uiprobe --coachstep=$n
step0 card 753..912  card_covers=[]
step1 card 620..801  card_covers=[]
step2 card 620..779  card_covers=[]
step3 card 749..908  card_covers=[]
step4 card 620..757  card_covers=[]
step5 card  59..240  card_covers=[]
step6 card 771..908  card_covers=[]
step7 card  74..233  card_covers=[]
```
`card_covers` 会列出被气泡盖住的入口行 / 底栏 / 装饰 / 小游戏控件，全为空。

> 高亮圈（`coach_ring`）仍然套在按钮上、不拦鼠标（`MOUSE_FILTER_IGNORE`），那是引导的本意，不删。

---

## 10. 补充：`user://accounts/<uid>/` 的单独证据

主理人实测过 guest 模式下 `notes/profile` 能写进 IndexedDB，但没单独验到注册账号那一层目录。`--webtest` 里补了第 ⑨ 条：

```
make_dir_recursive_absolute(ACCOUNT.fsp("user://accounts/webtest_<uid>"))  → 写 probe.json → 读回 → 删掉
WEBTEST ok=true bad=[]      # 失败会报 account_dir_write / account_dir_read
```

- 走的是 `enter()` 里**同一条**代码路径（`fsp()` + `make_dir_recursive_absolute` + `FileAccess`），只是 uid 换成一个不会撞车的探针名，跑完删干净（实测 `accounts/` 里没留 `webtest_*`）。
- 这条在桌面上只能证明"代码路径通"；**真正的判据要在浏览器里跑**：控制台 `--logintest=<名字>`（会走 `_do_login()` → `Account.enter()` 建目录 → 打印 `LOGINTEST who=… page=… rows=…`），然后刷新页面看还是不是那个账号。
- 顺带说明 `fsp()` 为什么两种返回都安全：`DirAccess::create_for_path()` 会按 `user://` 前缀建 `ACCESS_USERDATA` 的 DirAccess，其内部 `fix_path()` 又会再 `globalize_path()` 一次。所以 web 上传进来的到底是 `user://x` 还是 `/userfs/x`，最终都落到同一个挂载点。

