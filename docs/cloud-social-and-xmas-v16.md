# v16（12-24 晚）：手机端修复、后端 v14、路演体验版与建筑/性能打磨

## 一、手机端 bug 修复
### 1. 共建港湾「本用户写的笔记无法修改」
- 现象：详情卡显示作者「缀花开」，当前登录账号「张翰堃」打开时「修改」锁成「🔒 好友的笔记」，「改它的颜色 / 搬家 / 拆掉」也锁；赞/留言/表情显示「连上服务器后…」。
- 根因：旧昵称 / 成员署名的 `by` 与 `ACCOUNT.current` 不同；原判定只认 `by == ACCOUNT.current`。另 `_on_sync_joined()` 连上后没有刷新已打开的详情卡互动区。
- 修复：
  - `src/scripts/ui/main.gd`：新增 `_is_shared_city_owner()`（按 `ACCOUNT.my_shared()` 里当前 `shared_id` 的 `owner`，老记录回退 `by`）与 `_note_can_edit(note)`（自己署名，或当前账号为本城发起人）；`_refresh_detail()` 的修改按钮与 `_open_note_edit()` 守卫改用 `_note_can_edit`。
  - `_owner_edit_push_ids`：发起人编辑旧署名笔记时把 id 记入待推集合，`_push_shared()` 带上这些笔记；`_on_sync_pushed` accepted>0 后清空。
  - `_on_sync_joined()`：若 `_detail` 可见调用 `_refresh_detail_social()`，连上后按钮立即解禁。
  - `deploy/harbor-cloud/harbor_server.py` v14 `/push`：existing 笔记的 `owner_by != name` 时，若 `city_owner == name`（发起人）则放行修改并**保留原作者署名** `note["by"]=owner_by`；普通成员仍 `skipped`。
- 实测：本地临时库验证 owner 修改被 accepted 且作者仍为原作者；非发起人仍 skipped；总自检通过。

### 2. 新版本 APK 没更新 / 小任务还有搬家拆掉
- Android `src/export_presets.cfg`：`version/code` 1→2、`version/name` 1.0.0→1.0.1（Windows file/product_version 1.0.1.0）；`dist-user/记忆港湾-手机版.apk` 用 `aapt` 核对 `versionCode=2 / versionName=1.0.1`。
- 桌面新增清晰文件名：`记忆港湾-用户版-手机版.apk`、`记忆港湾-用户版-电脑版.exe`（并同步 `桌面/记忆港湾-用户版/` 内文件），旧 `桌面/记忆港湾-手机版.apk` 是开发版 v14 保持不动。
- `小任务` 卡片仅保留「请它指路」的 `tasks_only` 逻辑在 v15 源码已有，这次重新打包的新版 APK 才真正带上。

### 3. 手机滑动退出没有反馈窗口
- `_notification`：`NOTIFICATION_APPLICATION_PAUSED`（划掉最近任务 / 手势滑退）时 `_queue_swipe_exit_feedback()` —— 若正在港湾、教程结束、本模式未问过，则记 `_mark_feedback_asked` + `_write_feedback_ask`。
- `_on_back_request()` 港湾内回码头改为 `call_deferred("_leave_harbor")`，避免通知回调里同步重载被打断。
- `_ready()` 末尾：普通启动且不在码头、存在 `feedback_ask.json` 时 `_maybe_show_pending_feedback_anywhere()` 补弹反馈卡；正常从码头离开港湾仍走原 `_maybe_show_return_feedback()`。

## 二、后端 v14（已上线）
- 看板 `/`：
  - 新增「增长趋势」两卡：`每日新增用户（近 14 天）` / `每日写入笔记（近 14 天）`，内联 SVG 折线图（面积 + 折线 + 数据点 title + 纵轴刻度 + 首/中/末日期 + 合计）；无数据时 0 轴不报错。
  - 每日新增用户：`members` 中每个独立名字最早 `joined` 与 `cloud_accounts`（若存在）每个名字/手机号最早 `created` 合并去重按本地日期计数。
  - 每日写入笔记：`notes` 中 `deleted=0` 按 `ts` 本地日期计数。
  - `/stats.json` 新增 `daily` 字段。
- 反馈区改为横向滑动板块：`.fbtrack` 横向滚动 + `scroll-snap-type:x mandatory`，每张卡 `.fbslide` 占 ~82% 宽；左右按钮 `‹ ›` + `# 第 x / N 条 · 左右滑动查看` 计数，含小段内联 JS（无外部依赖），空反馈仍有空态。
- 反馈 `kind=roadshow` 显示为「路演体验反馈」。
- 线上 `memory-harbor-sync.app.workbuddy.host` 已升级，`/health` 返回 `version:"14"`，原 4 城 / 9 条心事数据保留。

## 三、放置卡顿与建筑/居民/任务体验
- **装饰/铺地卡顿**：新增 `_rebuild_decor_only()`（只清建 `_decor_root`、重置引用、`Decor.build` / story / 活动灯旗 / 飞艇 / `_cars.build` / `_xmas_after_rebuild`，不重建房屋网格与 Scenery）；`_place_here` 装饰落位改走它，铺地（paint）标记脏并在 `_process` 中合并重建（间隔 60ms，连续点很多格路不再每格全城重建）。
- **新建筑落成**：`_on_generate` 先关闭写字页/刷新状态/居民，整城 `_rebuild(g)` 延后到 `_full_rebuild_cd=0.025` 的下一拍执行，落成点击立即响应。
- **公共建筑门檐/柱子**（`src/scripts/rendering/town_mesher.gd`）：`_civic_door` 重写为统一雨棚 + 两根落地柱子（石墩、柱身、柱头、横托，柱位与雨棚外沿对齐）；警察局旧柱子灯移除（由新柱廊替代）；医院也装同款柱廊雨棚并接受 `lit`。
- **公共建筑窗户**：`_civic_l` 在正面高处左右、背面三扇、两端山墙各两扇补上 `_civic_panel_window` 木框窗（木框 + 中梃 + 玻璃，按 `lit` 亮暖光），四栋不再是无窗盒子。
- **居民穿模**（`src/scripts/world/resident.gd`）：`_blocked` 增加 `city.is_porch` / `city.is_annex`；`_cell_point` 格内随机偏移 0.16 格 → 0.045 格，避免相邻格连线斜切墙脚/柱子。
- **五猪任务提醒**：`PIGS_REMIND_LINES` 四句 + `_tick_pigs_remind`（挂 `_tick_decor_life`）：`quest_pig=false` 且有圆桌时，无气泡状态下每 28~52 秒在圆桌上方弹 4.8 秒气泡提醒还差一头猪。

## 四、路演体验二维码（按用户 12-24 晚澄清修正）
- 用户澄清「体验版 = 像网页版那样空白记录 + 新手指引，不如直接用网页版链接做二维码」：不再使用种子演示镇体验版，**直接将用户版网页链接生成二维码**。
- 二维码内容：`https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI`（QR v5-M，520px）。
- 文件：`dist-user/路演体验二维码.png`；桌面 `记忆港湾-路演体验二维码.png` 与 `桌面/记忆港湾-用户版/记忆港湾-路演体验二维码.png` 均已替换。
- 网页新访客在各自浏览器里是空白本地存档，首次进入按正常流程走隐私守则 / 登录 / 新手指引；反馈通过个人页提交后照常进入后端反馈列表。
- 原独立体验站点「记忆港湾路演体验版」（`memory-harbor-demo.app.workbuddy.host`）已取消发布、链接失效；`dist-demo/` 已清理。
- 旧开发版：`dist/`、桌面旧文件、`https://memory-harbor.app.workbuddy.host/?sharecode=QQ54GYUQOV` 保持不变。

## 五、关于「反馈页加 ¥1 捐赠到个人微信零钱」
不合法/不合规风险较高，本次没有实现收款入口：
- 微信个人收款码用于公开应用内「捐赠」可能违反微信支付个人收款用途规范，容易被限制收款；
- 面向公众募捐需相应资质，个人长期收款也可能涉及经营/税务问题；
- 建议：保持纯反馈；若确需赞赏，用正规微信支付商户号/合规赞赏渠道并咨询财务/法务，不做个人零钱直收。

## 六、验收记录
- `--tasktest bad=[]`；`--coachtest`、`--tourtest`、`--festivaltest`、`--welcometest` 均 ok；`--storytest` ok；`--xmastest` ok（PATHTEST 输出无穿模）。
- 服务端 `srvtest14.py`（临时库）：v14 health、owner 编辑 accepted 且保留作者、非发起人 skipped、`daily` 14 天数组、看板两张 SVG 曲线、反馈滑动容器/按钮、HTML 转义通过（仅 `/?k=wrong` 返回 200 口令页为既有行为）。
- 新版产物：`dist-user/记忆港湾-手机版.apk`（versionCode 2 / 1.0.1）、`dist-user/记忆港湾-电脑版.exe`；桌面 `记忆港湾-用户版-手机版.apk` / `记忆港湾-用户版-电脑版.exe`。
