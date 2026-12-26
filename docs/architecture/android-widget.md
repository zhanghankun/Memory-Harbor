# Android 桌面小组件：方案（本轮只出方案，不写实现）

> 用户原话（12-19）：「手机端能不能做一个小组件，用户可以看到**私人港湾的缩略图**，还有**用户记了多少笔记**，**有多少笔记**。」
> 状态：**方案稿（P1）**。本轮没有新增任何 Android 小组件代码；真机验证与实现排在下一轮（依赖主理人统一打包）。

---

## 1. 需求与口径（先把三个数字定死）

| # | 要展示的东西 | 取数口径（建议，实现时写进 `--widgettest` 断言） | 数据在哪 |
|---|---|---|---|
| ① | **私人港湾缩略图** | 当前这一页（`_page`）的俯视缩略图：镜头正俯视 + 隐藏所有 UI 层，只留纸面/房子/装饰 | 运行时用 `SubViewport` 出一张 PNG 存盘（见 §3.1） |
| ② | **"我记了多少条"** | 当前存档 `_notes` 里 `by == ACCOUNT.current` 的条数（未登录时 `by == ""` 的全算自己的）。私人港湾里就是全部 | `user://accounts/<uid>/memory_harbor_notes.json`（`NoteStore.save_path()`，JSON 里 `notes` 数组） |
| ③ | **"城里一共有多少条"** | 当前存档 `_notes.size()`。私人港湾 = 自己这一份；共建港湾 = 这座共享城的全部（含别人写的） | 私人：`user://accounts/<uid>/…`；共建：`user://shared/<CODE>/…`（`ACC.data_dir() + "memory_harbor_notes.json"`） |

- 两个计数都在 `Save` 之后变：`main.gd` 的 `_save()`（写心事 / 落成建筑）→ 触发一次发布（防抖，见 §4）。
- **口径提醒**：共建港湾里 `by` 是昵称，重名的两个人会被算成一个人 —— 现有存档就是这么存的（没有 id），小组件沿用同一口径，不为此改数据格式。
- 缩略图**只反映本机最新的本地存档**：共建城别人刚写的、本机还没 pull 到的，图上没有；离线也照样显示上一次的图（不显示"加载中"）。

## 2. 可行性结论

**可做**，且不需要新的系统权限、不需要联网、不需要用户授权弹窗：

- `AppWidgetProvider` 本来就跑在**本 App 的进程**里（同 uid）→ 能直接读我们自己写的文件，不需要 FileProvider 也能拿 `Bitmap`。
- 唯一必须走系统的两件事：`AndroidManifest.xml` 里注册 receiver（带 `APPWIDGET_UPDATE` intent-filter + `meta-data`），和 `res/xml` 的 `appwidget-provider` 描述。
- Godot 侧不用改引擎：`SubViewport` 出图 + 写 PNG/JSON 是现成能力（`--shot` 那套已经在用）。

**边界（不做）**：

- 不做"小组件里直接记笔记 / 切港湾"（只做「展示 + 点开 App [+ 刷新按钮]」）。
- 不做实时更新（系统对小组件刷新有硬限制，见 §6）；不做多种尺寸的复杂排版（先做一种，可缩放）。
- 不支持 iOS（WidgetKit 是另一套；用户只问手机端，安卓先做）。

## 3. 推荐架构：GDScript 生产 → Java 展示（一条单向数据流）

```
GDScript（App 在跑的时候）
   ├─ 出缩略图 PNG（≤ 480×270，RGB_565 级别）
   ├─ 提炼 counts JSON
   └─ 写到 widget/ 目录（原子写：先写 .tmp 再 rename）
                │
                ▼
HarborWidgetProvider（Java，AppWidgetProvider，系统在更新/点击时拉起）
   ├─ 读 counts.json   → 两个 TextView
   ├─ 读 thumb.png     → BitmapFactory → 缩放 → RemoteViews.setImageViewBitmap
   ├─ 点图/点字        → PendingIntent（打开 App）
   └─ 点「刷新」        → 重读文件并 updateAppWidget（拿不到新数据就重画旧的）
```

### 3.1 GDScript 侧：一个"发布器"（建议新文件 `src/scripts/core/widget_publisher.gd`，`class_name WidgetPublisher`，全静态，和 `notifier.gd` 同风格）

- **目录方案（关键决定）**：推荐**写到 `getExternalFilesDir(null)/widget/`**，与 `crash.log` / `heartbeat.log` 同一个"连电脑就能拷"的地方。
  - 为什么不在 `user://`：`user://` 是 app 私有目录，Java 侧要 `new File(ctx.getFilesDir(), …)`，而 Godot 4 安卓上 `user://` 的物理位置**必须真机核一次**才敢写死（不确定就不写死）。
  - 怎么拿到路径：Java 侧加 `public static String dir()`（返回 `getExternalFilesDir(null)` 绝对路径字符串），GDScript 走 `JavaClassWrapper` 同一套路（`Notifier._bridge()` 已经证明可行；桌面端返回空 = 不发布）。
  - 降级：`dir()` 拿不到 → 再退回 `OS.get_user_data_dir() + "/widget/"`，并在 `--widgettest` 里把两条路径都打出来。
- **产出两个文件**：
  - `widget/stats.json`：`{"notes_mine": 12, "notes_city": 37, "page": 1, "mode": "private", "harbor": "我的港湾", "at": 1766..., "w": 480, "h": 270}`
  - `widget/thumb.png`：`Image.save_png` 出来的 RGB8 图，目标 **480×270**（16:9，≈ 390KB 未压缩 → 压缩后 ≈ 60~150KB；见 §5 的 1MB 预算）。
- **出缩略图的做法（复用"出图"那套，不新造轮子）**：
  1. 记下 `_camera_rig` 的角度（`_cam_yaw/_cam_pitch/_cam_target`）、`_ui.visible`、hover/选中高亮；
  2. 摆成俯视 + 居中当前页建筑包围盒，`_ui.visible = false`（还有悬停提示、气泡层一起藏）；
  3. 等 1~2 帧 `await RenderingServer.frame_post_draw`，`_sub.get_texture().get_image()`；
  4. `img.resize(480, 270, Image.INTERPOLATE_BILINEAR)` → 转 `FORMAT_RGB8` → `save_png`；
  5. **无论成功失败都恢复**相机 / UI 可见性（用 `try/finally` 语义：出完立刻恢复，不 `await` 太久）。
  - 出图**只在"已经退到后台"或"刚操作完"时做**：最小化风险（不在玩家看屏幕时闪一下）—— 这也是为什么要挂在 `NOTIFICATION_APPLICATION_PAUSED`（见 §4）。
- **防止互相踩**：一个静态布尔 + 60 秒冷却，避免"刚落成 5 栋房子 → 重建 5 次 → 出 5 张图"。

### 3.2 Java 侧：`HarborWidgetProvider extends AppWidgetProvider`（放 `com.pengchengai.memoryharbor`）

- `onUpdate(ctx, mgr, ids)`：对每个 widgetId 调 `render(ctx, mgr, id)`（读 `stats.json` + `thumb.png` → `RemoteViews` → `updateAppWidget`）。
- `onReceive` 额外处理自定义 action `com.pengchengai.memoryharbor.WIDGET_REFRESH`（「刷新」按钮 / GDScript 发布后立刻刷新）。
- `render()` 降级链（**任何一步失败都不许抛**）：
  1. `stats.json` 不存在 → 显示「打开「记忆港湾」写下第一句」占位；
  2. `thumb.png` 不存在 / 解码 null → 只显示数字（隐藏图）；
  3. 两个都在 → 正常显示。
- 缩略图怎么塞进 `RemoteViews`（**两条路，推荐 A**）：

| 方案 | 做法 | 优点 | 坑 |
|---|---|---|---|
| **A. `setImageViewBitmap`（推荐）** | `BitmapFactory.decodeFile` → `Bitmap.createScaledBitmap(bmp, w, h, true)`（w×h 取小组件实际像素，`appWidgetManager.getAppWidgetOptions` 扣掉 padding）→ `rv.setImageViewBitmap(R.id.harbor_widget_image, bmp)` | 不引入 FileProvider；不依赖 URI 权限 | **RemoteViews 走 Binder 有 ~1MB 总量限制**（整个 RemoteViews 一起算）。480×270 ARGB_8888 ≈ 518KB + 两个 TextView 绰绰有余；更保险用 `RGB_565`（≈259KB）或压到 360×200 |
| B. `setImageViewUri` + `FileProvider` | `FileProvider` 暴露 `files/widget/thumb.png`，Android 12+ 还要 `android:grantUriPermissions` + 读权限 | 不在 Binder 里搬位图 | 要新增 `androidx.core` 依赖 + `provider_paths.xml`；launcher 实现差异大 |

- 点击：图 / 文字整体一个 `PendingIntent.getActivity`，Intent 用 `packageManager.getLaunchIntentForPackage(packageName)`（**和 `HarborNotify.show` 里打开 App 一模一样的写法**），`FLAG_UPDATE_CURRENT | FLAG_IMMUTABLE`。
- 「刷新」按钮：`PendingIntent.getBroadcast(... WIDGET_REFRESH ...)` → 重读磁盘文件并重画（**不触发 Godot 出图**——App 没跑时出不了图，只能重读）。
- 文案：`我记了 %d 条　·　城里一共 %d 条`（`%d` 由 `stats.json` 填；读不到就写 `—`）。

### 3.3 需要新增的文件（一次列全）

| 文件 | 用途 | 必需 |
|---|---|---|
| `src/android/build/src/main/java/com/pengchengai/memoryharbor/HarborWidgetProvider.java` | `AppWidgetProvider` + `render()` + `dir()` 静态方法 | 是 |
| `src/android/build/src/main/res/xml/harbor_widget_info.xml` | `appwidget-provider`：`minWidth=250dp`、`minHeight=110dp`、`updatePeriodMillis=0`、`resizeMode="horizontal\|vertical"`、`widgetCategory="home_screen"`、`description` | 是 |
| `src/android/build/src/main/res/layout/harbor_widget.xml` | `LinearLayout`（图 `ImageView` + 两行 `TextView` + 「刷新」小按钮） | 是 |
| `src/android/build/src/main/AndroidManifest.xml` | `<receiver android:name=".HarborWidgetProvider" android:exported="true">` + `APPWIDGET_UPDATE` intent-filter + `meta-data` 指向上面那个 xml | 是（**只在 manifest 里加一段，不动现有 receiver**） |
| `src/scripts/core/widget_publisher.gd` | GDScript 发布器：出图 + 写 stats + 防抖 | 是 |
| `src/scripts/ui/main.gd`（少量） | 挂钩：`_notification(NOTIFICATION_APPLICATION_PAUSED)` / `_save()` 之后防抖调用 / `--shot` 旁边加 `--widgetshot` 出图验证 | 是（改动很小） |

## 4. 刷新时机（什么时候重画）

| 触发 | 谁发起 | 做什么 |
|---|---|---|
| 用户选中小组件 / 系统首次放置 | 系统 `onUpdate` | 读磁盘 → 画 |
| 改尺寸（`APPWIDGET_OPTIONS_CHANGED`） | 系统 | 重新 `createScaledBitmap` → 画 |
| **App 退到后台**（`NOTIFICATION_APPLICATION_PAUSED`） | GDScript | **出缩略图 + 写 stats**，然后发 `WIDGET_REFRESH` 广播让小组件立刻重画（App 还在跑，广播能收到） |
| 写了一条心事 / 落成一栋房 / 换页 / 换港湾（`_save()` 之后） | GDScript（**防抖 6 秒**） | 写 stats（**不出图**，出图太贵）→ 发广播 |
| 每天那一下通知闹钟（`HarborAlarmReceiver` 里，可选） | Java | 顺带 `HarborWidgetProvider.updateAll(ctx)`：只重画（不产新数据） |
| 点小组件上的「刷新」 | 用户 | Java：重读磁盘 → 画（没有新文件就重画旧的） |
| `updatePeriodMillis` | 系统 | **设为 0（不用）**：最小 30 分钟且 Doze 下更久，靠它等于没刷新，还费电 |

> 关键点：**"出图"只在 App 还活着的时候做**（退到后台那一下 / 数据变更时防抖后），小组件自己永远只读文件。

## 5. RemoteViews 1MB 预算（最容易踩的坑，先算清楚）

- Binder 事务上限 ~1MB（整个 `RemoteViews` 序列化后）；`Bitmap` 走 `ImageViewBitmap` 是**按像素内存**算的。
- 480×270：
  - `ARGB_8888` = 480×270×4 = **518KB** → 加 layout / 两个 TextView / PendingIntent ≈ 530KB，安全但没余量；
  - `RGB_565` = 480×270×2 = **259KB** → 很安全。
- 建议：**PNG 存盘用 RGB8（体积小、写盘快），喂给 RemoteViews 前 `BitmapFactory.Options.inPreferredConfig = RGB_565` 并按 `getAppWidgetOptions` 的实际像素目标重采样**；如果目标 widget 很小（2×1 格），直接按 ~360×200 解码。
- 兜底：`setImageViewBitmap` 包 `try/catch`，抛了就退回"只画数字"（降级方案本来就在，见 §8）。

## 6. Android 12+ 与其他系统限制（写进说明，别让用户以为是 bug）

| 限制 | 影响 | 处理 |
|---|---|---|
| `updatePeriodMillis` 最小 30 分钟，Doze 更久 | 不能靠系统周期刷新 | 用 §4 的"事件驱动"，`updatePeriodMillis=0` |
| `PendingIntent` 必须 `FLAG_IMMUTABLE` | 不加直接崩 | 所有 PendingIntent 都加（现有 `HarborNotify` 已是这个写法） |
| `android:exported` 必须显式写 | 新系统要求 | receiver 写 `exported="true"`（系统要能发 `APPWIDGET_UPDATE`） |
| Android 12+ 限制后台启动 Activity | 「点开 App」的 PendingIntent 不受影响（用户点击属用户动作） | 不做"小组件自己弹页面" |
| 国产 ROM（MIUI / EMUI / ColorOS）桌面小组件入口很深，部分不支持缩放 | 用户可能找不到 / 不能改尺寸 | 说明里写路径：桌面 → 添加小部件 → 记忆港湾；layout 用 `LinearLayout` 适配缩放（别写死 px，用 `dp` + `match_parent`） |
| 进程被杀后系统仍会 `onUpdate`（同进程冷启） | 只是重读文件，几十毫秒 | 没风险（读不到文件就显示占位） |
| 多用户 / 多港湾（`accounts/<uid>`、`shared/<CODE>`） | "我的 / 城里"口径会错 | 发布时把 `ACCOUNT.current / ACCOUNT.mode` 对应的数字写进 `stats.json`，小组件只认这份"当前港湾"的快照 |

## 7. 工作量与风险

| 项 | 估算 | 说明 |
|---|---|---|
| GDScript 发布器（出图 + 写 stats + 防抖 + `dir()` 桥） | **0.5~1 天** | 出图链路复用 `--shot`/`_sub` 那套；风险在"俯视 + 藏 UI"要挑对帧 |
| Java `HarborWidgetProvider` + layout + `appwidget-provider` + manifest | **0.5 天** | 与 `HarborNotify` 同风格，代码量小 |
| 真机验证（不同 ROM 的放置/缩放/点击/进程被杀后更新） | **0.5~1 天** | 主力不确定性在这里 |
| 合计 | **2~3 人日 + 真机验证** | 建议做两档：先"只有数字"（0.5 天能上），再"加缩略图" |

风险（按大小）：

1. **缩略图出图时闪屏 / 打乱玩家视角**：只在退到后台 / 无操作时出图，出完立刻恢复；相机状态记录-恢复必须包在同一个函数里（失败也要恢复）。
2. **RemoteViews 超 1MB**：按 §5 做（RGB_565 + 按控件像素重采样 + `try/catch` 降级）。
3. **`user://` 物理路径不确定**：已用"Java `dir()` 给路径"绕过；`--widgettest` 把两条路径都打印核对。
4. **定时/后台被冻结**：`NOTIFICATION_APPLICATION_PAUSED` 之后只有几秒窗口，出图要快（480×270 一帧 GPU 回读，实测量级 ~10ms）；超时/异常就保持旧图。
5. **截图时机的存档口径**：`--widgetshot` 要写到一个明确的临时目录，别污染真实 `widget/`。

## 8. 降级方案（先做这个也行）

- **只做数字**：`HarborWidgetProvider` 只读 `stats.json`（`我记了 N 条 · 城里 M 条`），不读 PNG、不裁 Binder 预算、不用 `dir()` 之外任何东西 → 半天能交，零崩溃风险。
- **连 stats 都没有时**：显示「打开「记忆港湾」写一句，这里就有数了」。
- 缩略图做好了再叠上去（同一个 layout 里 `ImageView` 的可见性切换即可）。

## 9. 验收建议（验证驱动：先写 `--widgettest` 再写实现）

- `--widgettest`（headless 可跑）断言：
  1. `WidgetPublisher.stats()` 返回的 `notes_mine / notes_city` 与用 `NoteStore.load_notes()` 手算的一致（含共建城的"别人写的"那条）；
  2. 出图：存的 PNG 存在、尺寸 = 480×270、`FORMAT_RGB8`、字节数 ≤ 300KB；
  3. 写盘是原子的（目录里不残留 `.tmp`）；
  4. 出图后相机/`_ui.visible` 已恢复原值（防"截图回不去"类回归）；
  5. 桌面端（无 Java 桥）调用发布器不报错、只打一行日志（和 `Notifier` 的桌面分支一个口径）。
- 真机验收清单：放置 → 显示上次数据；开 App 写一条 → 退后台 → 小组件数字 +1 且缩略图更新；杀掉 App → 点「刷新」只重画不崩；改尺寸 → 图不拉伸糊掉。

---

### 附：为什么不是"用 Godot 做小组件"

- 小组件是系统 RemoteViews（普通 View 树），Godot 的画面只能以 **Bitmap/静态图** 进去 —— 没有"在小组件里跑一个 Godot 视口"这条路。
- 所以必然是"Godot 出图 → 系统显示"；本文的方案就是把这个交接面（两个文件 + 一个广播）做最小、最稳。
