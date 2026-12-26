# v18c · 新手教程后半段接不上修复（去共建港湾 → 回私人港湾 → 欢迎页）

日期：2026-12-25
版本：Android `versionCode 6 / versionName 1.0.5`、Windows `file_version / product_version 1.0.5.0`
产物：`dist-user/记忆港湾-手机版.apk`、`dist-user/记忆港湾-电脑版.exe`、`dist-user/web/`（`pack-202612251609.pck`）

## 一、用户报告

「新手教程好像还是缺少指引用户去点击共建港湾，了解多人模式，然后回到私人港湾，然后欢迎页面，然后开始私人港湾游戏」

## 二、复现

无头 Edge 393×852 打开 `https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI&demo=1`（v18b / 1.0.4 包），按真实点击走完私人港湾十步（写心事 → 色块 → 功能建筑 → 落成一栋房子 → 详情 → 书本 → 免费花园 → 安放+四句话 → 港湾货币 → 小游戏）→ 点「下一条」：

- 第 1 步「点右上角纸条回选港湾页」、第 2 步「点共建港湾」、第 3 步「＋新建一座」、第 4 步「建好，给我代号」、第 5 步「现在进去」都正常；
- **点「现在进去」进入共建港湾后，教程气泡变成了「新手引导 · 1 / 10：点下面这颗『写一条心事』」** —— 私人港湾十步在共建城里从头重开，参观段（聊天 / 花束礼物 / 书页示例笔记点赞留言）完全没出现；
- 即使勉强走完参观，第 7 步（聊天抽屉开着、气泡压在抽屉上）点「下一条 →」也点不动，停在「去共建港湾看看 7/8」；
- 回到私人港湾时读到的还是进共建城那一刻的旧 `tut_shared`（6），`tut_shared == 11` 才弹的「最后细则 → 欢迎页」永远等不到。

## 三、根因

1. **教程进度存在「港湾存档槽」里，而不是「人」身上**
   - `Community.save_path()` = `ACC.store_dir() + "memory_harbor_profile.json"`：私人港湾 = `user://accounts/<uid>/` 一人一份，共建港湾 = `user://shared/<id>/` 全城共用一份。
   - 而 `guide / tut_shared / welcome_seen` 写在这份档案里。教程却要跨 **私人港湾 → 选港湾页 → 共建港湾 → 回私人港湾** 连着重载好几次：
     - 进共建城重载：`community.load()` 读的是那座空城的档案 → `tut_shared = 0`、`guide = -1` → `_first_run_ui()` 把教程按"新号"重新推到第 1 步；
     - 参观完回私人港湾重载：读的是私人槽（里面是点「现在进去」时存的 `tut_shared = 6`）→ 进不了 `tut_shared == 11` 的「最后细则 → 欢迎页」分支。
   - 同一个洞还让**没走过教程的人进别人的共建城**时读到全城共用档案里别人留下的 `guide / tut_shared`（突然弹细则 / 欢迎页，或教程从头开始）。
2. **参观第 7 步的「下一条 →」被身后的聊天面板吃掉**
   - 点击判定按 `_ui` 里兄弟节点的先后（后加的在上），不看 `z_index`。`_build_guide()` 在 `_build_chat_drawer()` / `_build_sticky_col()` **之前**建；
   - `_coach_show()` 每步都 `_guide.move_to_front()`，但 `_tour_show()`（参观 1..10 步）没提上去 —— 第 7 步聊天抽屉开着，气泡卡片正好压在聊天面板上，「下一条 →」的点击先被聊天面板接走，点不动。
3. **桌面路演访客号会撞上旧访客账号**：随机 6 位访客号若本机以前体验/验收留下过同名账号，`ACCOUNT.enter()` 会以 `created=false` 落回旧记录（旧心事、旧进度）→ 路演体验不是空白记录（`--roadshowtest` 偶发 `not blank notes=1`）。

## 四、修复

### 1. 账号级教程进度文件（`src/scripts/world/community.gd`）
- 新增 `tut_state_path()`：登录时 `user://accounts/<uid>/tutorial_state.json`，未登录 `user://tutorial_state.json`（跟着人走，与港湾槽无关）。
- `_save_tut_state()`：写 `guide / tut_shared / welcome_seen`（`no_save` 不写）；`save()` 末尾调用。
- `_load_tut_state()`：有文件就盖到三个字段上，返回 `true`。
- `load()`：
  - 开头 `has_tut = _load_tut_state()`；档案文件不存在时直接用它（原本空档案会把进度清成默认值）；
  - 读完槽里的档案后，**若 `has_tut` 再盖一次**（槽里的旧值不能压过账号级进度——第一版漏了这步，回私人港湾仍读到旧 `tut_shared=6`）；
  - 还没有教程文件的老存档：非共建槽（私人）里的三项就是本人的 → 顺手落一份账号级文件（老玩家升级无缝）；共建槽（全城共用，可能是别人留下的）→ `_drop_slot_tut_state()` 一律不认（`guide=-1, tut_shared=0, welcome_seen=false`）。

### 2. 参观气泡提到兄弟队列最后（`src/scripts/ui/main.gd`）
- `_tour_show()` 加 `_guide.move_to_front()`（与 `_coach_show()` 一致），第 7 步的「下一条 →」不再被聊天抽屉吃掉。

### 3. 十步气泡只在非共建模式显示（`main.gd` `_refresh_guide()`）
- `ACCOUNT.mode == "shared"` 时不再走 `_coach_show` 分支（共建城里只跑 `tut_shared` 6..10 的参观引导，且已在前面接走）；避免谁首进别人城把私人港湾十步教程重开。

### 4. 路演访客号保证新账号（`main.gd` `_roadshow_prepare_account()`）
- 桌面端随机 `体验######`（6 位）后按 `ACCOUNT.enter(...).created` 检查：撞上旧账号就换号重试（最多 8 次）；网页端沿用 `window.__mhRoadshowGuest`（同一页面会话内重载仍是同一访客，教程才能接上；整页刷新才是新空白访客）。

## 五、验收

- 新增 `--tutpersisttest`（`TUTPERSISTTEST ok []`）：模拟「私人 5 → 现在进去 6 → 共建重载 → 推进 10 → 回私人 11」两次换槽重载，进度不丢；删掉本人的教程文件后以共建槽加载，不继承别人档案里的教程字段；测完清理临时文件并还原现场。
- 回归：`--coachtest ok []`、`--tourtest ok []`、`--welcometest ok []`、`--roadshow --roadshowtest ok []`。
- 无头 Edge 393×852 用最终 `pack-202612251609.pck` 全程点击走通：
  - 选择页 → 私人港湾 → 起名 → 写一条心事 → 色块 → 功能建筑 → 落成一栋房子 → 调整页「收起」→ 详情页 → 书本 →「免费兑换」花园 → 安放 + 四句听完 → 港湾货币 → 小游戏「下一条」；
  - 共建参观 1/8 点右上角纸条 → 2/8 点「共建港湾」→ 3/8「＋新建一座」→ 4/8 填名「建好，给我代号」→ 5/8 演示代号 +「现在进去」；
  - **进共建港湾后气泡接上 6/8（聊天）→ 点「聊天」7/8（花束/礼物盒）→「下一条」→ 8/8（书本）→ 点书本 9/8 示例笔记 → 点示例笔记 10「♡赞」→「下一条」**；
  - 回私人港湾弹「港湾使用说明（最后细则）」→「知道了」→ 欢迎页「欢迎来到你的港湾 / 开始建造港湾」→ 点完进入正常游戏（「今天的小事出现啦」正常冒出、教程气泡不再出现）。
  - 备注：随机心愿的庆祝卡（如「想要一座花园 +23 分」）可能在花园那几步弹出、临时盖住引导，点「好耶」后引导继续（既有设计）。
- 线上核对：`mainPack: "pack-202612251609.pck"`、`"virtualKeyboard":true`，线上包与本地逐字节一致（带浏览器 UA 访问）。
- 产物版本：APK `versionCode='6' versionName='1.0.5'`；EXE `FileVersion / ProductVersion = 1.0.5.0`；桌面同步文件哈希一致。

## 六、交付

- 用户版网页已重新发布：`https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI`（路演体验链接加 `&demo=1`，二维码 URL 未变）。
- 桌面同步：`记忆港湾-用户版-手机版.apk`、`记忆港湾-用户版-电脑版.exe`、`记忆港湾-路演体验二维码.png`、`桌面/记忆港湾-用户版/` 内同名文件。
- `dist-user/web/` 只留 `index.*` 与 `pack-202612251609.pck`。
