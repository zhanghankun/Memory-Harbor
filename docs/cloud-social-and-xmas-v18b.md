# v18b · 扫码试用点「落成一栋房子」卡死修复（1.0.4）

日期：2026-12-25
版本：Android `versionCode 5 / versionName 1.0.4`、Windows `file_version / product_version 1.0.4.0`
产物：`dist-user/记忆港湾-手机版.apk`、`dist-user/记忆港湾-电脑版.exe`、`dist-user/web/`（`pack-202612251236.pck`）

## 一、现象

路演体验链接（`https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI&demo=1`）在新手教程第 4 步，点「落成一栋房子」后无法继续，表现像卡死：

- 网页版：手机浏览器上走到写字页 / 或重载进私人港湾后，整页缩成竖屏中间一条（上下黑边、UI 按桌面宽度排），点按钮点不中或点到别处；
- 真机 / 窄窗口：即使画幅正常，引导卡片的实际高度在文本自动换行定型后比 `size.y` 大，会盖住下方的「落成一栋房子」按钮，点击落到卡片上被 `mouse_filter=STOP` 吃掉，无法进入调整页。

## 二、根因

1. **竖屏画幅判定丢失（`_is_tall_layout()`）**
   - v17 已改掉 `get_viewport().get_visible_rect()`（恒返回基准 720×1080）改看 `DisplayServer.window_get_size()`，但浏览器里 `reload_current_scene`（进私人港湾 / 切城重载）后窗口尺寸会回到拉伸前基准 720×1080，`1080 > 720×1.5` 不成立 → 画幅切回 `KEEP`：整页缩成中间一条、触摸坐标又忽略黑边偏移，点「落成一栋房子」落在屏幕外。
   - 另外写字页 / 聊天框聚焦时手机系统键盘弹出会把 `window.innerHeight` 压掉近一半（393×430），只按「高 > 宽×1.5」也会瞬间判成宽屏，同样切回 `KEEP`。
2. **引导卡片压住目标按钮（`_coach_card` / `_guide_card_pos`）**
   - 卡片里的说明文字自动换行后，`Label` 的最小高度在下一帧才定型；`_coach_place` 摆位时按当时偏小的 `size.y` 算位置，定型后卡片变高向下长，恰好压住「落成一栋房子」按钮；`_coach_card` 是 `MOUSE_FILTER_STOP`，点击被卡片吃掉。

## 三、修复（`src/scripts/ui/main.gd`）

### 1. `_is_tall_layout()` 直接问浏览器视口
- Web 端用 `JavaScriptBridge.eval("String(window.innerWidth||0)+','+String(window.innerHeight||0)")` 取 CSS 像素视口（拿不到再退回 `DisplayServer.window_get_size()` / `get_window().size`）。
- **宽度 ≤ 720 直接判竖屏**（`if w > 0.0 and w <= 720.0: return true`），不再只看高度：键盘弹出压扁 `innerHeight` 也不会误判；其余仍按 `h > w * 1.5`。
- 手机原生与桌面 exe 行为不变（`_is_mobile()` 恒 true / 桌面非 web 恒 false）。

### 2. 新增 `_fix_guide_overlap()`（每帧兜底）
- 挂在 `_process` 的 `_adjust_arrow_tick()` 之后。
- 引导 / 参观教程进行中时取当前目标矩形 `r`（`_coach_target_rect()` 或 `_tour_target_rect()`，`center` 步跳过）。
- 卡片占用尺寸取 `Vector2(_coach_card.size.x, maxf(_coach_card.size.y, _coach_card.get_combined_minimum_size().y))`（防 `size` 还没跟上最小高度时漏判）。
- 若 `Rect2(_coach_card.position, cs)` 与 `r.grow(2.0)` 相交，就按 `_guide_card_pos(r, cs.x, cs.y, floor_y)` 重新摆到目标上方或下方（不越 `_coach_bottom_limit()`），同时写回 `_coach_card.size.y` 与 `_coach_ring` 位置尺寸。

### 3. 路演访客号扩位（附）
- 网页 `体验` + `Math.floor(Math.random() * 90000 + 10000)`（5 位），桌面 `randi_range(10000, 99999)`；减少桌面反复启动时撞到旧 `体验####` 目录导致 `uid_of` 目录复用、`--roadshowtest` 误报 `not blank notes=1` 的概率。

## 四、验收

- 自动化回归（Godot 4.7.2）：`--coachtest ok []`、`--tourtest ok []`、`--roadshow --roadshowtest ok []`、`--chattest bad=[]`。
- 无头 Edge 393×852 复现 `?demo=1` 完整流程（最终包 `pack-202612251236.pck`）：
  - 首屏直达「选港湾」并出现第 1 步引导气泡；
  - 点「私人港湾」→ 起名弹窗预填 `体验20125的港湾` → 确认；
  - 写一条心事（14 字，可落成一栋房子）→ 第 2 步色块 → 第 3 步确认 → 第 4 步引导卡在按钮上方不遮挡；
  - **点「落成一栋房子」→ 进入「挪一挪这栋房子」调整页**（不再卡死）；
  - 点「收起」→ 弹出「成就达成 · 第一笔 +3 分」→ 点「好耶」→ 详情页出现第 5 步引导卡，圈住详情卡、卡片不遮挡目标。
- 线上核对：`https://memory-harbor-user.app.workbuddy.host/index.html` 返回 `mainPack: "pack-202612251236.pck"`、`"virtualKeyboard":true`，下载的 `pack-202612251236.pck` 与本地逐字节一致（`cmp` 通过；需带浏览器 UA，裸 curl 返回 403）。
- 产物版本：`aapt dump badging` → `versionCode='5' versionName='1.0.4'`；EXE `FileVersion / ProductVersion = 1.0.4.0`。

## 五、交付

- 已重新发布用户版网页：`https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI`（路演体验链接加 `&demo=1`，二维码 URL 未变、图片内容无需更换）。
- 桌面同步：`记忆港湾-用户版-手机版.apk`、`记忆港湾-用户版-电脑版.exe`、`记忆港湾-路演体验二维码.png` 与 `桌面/记忆港湾-用户版/` 内同名文件（哈希与 `dist-user/` 一致）。
- 构建目录 `dist-user/web/` 已清掉中间旧包，仅保留 `pack-202612251236.pck` 与 `index.pck`。
