# v14（12-24）：个人页减法、报纸风周报、完整新手教程、节日祝福卡片

## 一、改了什么

### 1. 个人页：删「切换用户」、底部重新排版
- `_start_profile_page()`：删除名为 `SwitchUserBtn` 的「切换用户」按钮（「👥 管理用户」里点「切换」已能直接换人，同一页重复）。
- 底部改为三行：
  1. `☁ 云同步 · 绑定手机号` ｜ `✉ 给作者反馈`（两格等宽）；
  2. `试一条提醒` ｜ `导出诊断日志`（两格等宽）；
  3. `‹ 回上一步`（居中单独一行）。
- 顶部仍是头像、`👥 管理用户`、资料行。

### 2. 周报明信片：报纸风（选项仍是蓝色纸条）
- `_weekly_panel_root()` + `_news_masthead()` / `_news_rule()` / `_news_section()`：旧报纸底 `NEWS_PAPER`、双线墨框、报头「记 忆 港 湾 · 城 市 周 报」+ 英文副标 + 期号 / 日期。
- `_show_weekly_panel()`：头条标题「「城名」的一周」+ 日期范围、`本报讯` 导语写一周统计、`■ 本周头条`（最受喜欢的一条心事 / 最近写下的）、`最新留言`、`本周最活跃`、全城累计、收藏数、署名；`收藏这张明信片 / 看收藏 / 关闭` 全部保持 `_blue_note_btn`（蓝纸条）。
- `_weekly_show_archive()` 同步换成报纸视觉（报头 + 旧报条目 + 蓝纸条「关闭」）。
- 数据字段与收藏文件（`user://accounts/<我>/weekly_postcards.json`）不变。

### 3. 新手教程重排（v14）
存档新字段（`src/scripts/world/community.gd`）：`tut_shared`（0 = 不在参观；1..11 见下）、`festival_seen`（当天已弹过的节日 key）。

流程与入口：
- **选港湾页提示**：新账号在认人页登录（`ACCOUNT.enter` 返回 `created=true`）→ `_pre_tour_flag = true` → `_show_start_page(1)` → `_refresh_guide()` → `_tour_show()` 用同一套气泡 / 橙圈（`_guide.z_index` 临时升到 13，压在码头 12 之上）圈住「私人港湾」行，无「下一条」，必须点它。`--firstrun` 之外的 `--*test` / 出图不会触发（`_first_run_ui` 提前 return）。
- **命名**：点私人港湾 → `_enter_private()` 重载 → `_first_run_ui()` → `_open_city_name()`，命名框多一行「新手引导 · 第 2 步：给你的港湾起个名字」；`_commit_city_name()` 后 `guide=1`，进入原来的十步（`COACH_STEPS` 未改，所有旧断言与步骤下标不变）。
- **十步结束**：`_coach_next()` 最后一步 → `_begin_shared_tour()`（不再直接 `_show_welcome()`）。未登录（随便看看）→ 直接 `_help` 细则 → 欢迎页。
- **共建港湾参观**（每一步都由真实动作推进，无「下一条」可跳，只有聊天框 / 示例笔记两步有「下一条」）：
  | tut_shared | 位置 | 目标 / 推进条件 |
  | --- | --- | --- |
  | 1 | 私人港湾 | 圈右上角 `_who_btn`；点它 `_leave_harbor()` → 2 |
  | 2 | 选港湾页 | 圈「共建港湾」行；点它 `_open_shared_page()` → 3 |
  | 3 | 共建港湾页 | 圈「＋ 新建一座」；点它 `_open_new_shared_form()` → 4 |
  | 4 | 新建表单 | 圈「建好，给我代号」；`_joint_do_create()` 通过前置检查 → 5（失败退回 4） |
  | 5 | 代号结果页 | 圈「现在进去」；`_enter_shared()` → 6 |
  | 6 | 共建城 | 圈右边 `_chat_tab`；`_chat_set_open(true)` → 7 |
  | 7 | 聊天抽屉 | 圈「花束 / 礼物盒」两格的并集；点「下一条」→ 8（顺带收起抽屉） |
  | 8 | 共建城 | 圈右下角书；`_toggle_nb_book_menu()` 打开书页 → 9 |
  | 9 | 书页 | 圈「示例笔记」卡片；点它 `_open_demo_note()` → 10 |
  | 10 | 示例笔记详情 | 圈「♡ 赞」；可本地点赞 / 留言；点「下一条」→ `_finish_shared_tour()` |
  | 11 | 私人港湾 | `ACCOUNT.use_private()` 重载 → `_first_run_ui()` → `_tour_after_private_reload()` 摊开 `_help` 细则 |
- **示例笔记**：`_nb_page_refresh()` 在 `ACCOUNT.mode=="shared"` 且 `tut_shared` 为 9 / 10 时，把 `_demo_note()`（`id="demo_tut_note"`、`demo=true`、作者「示例好友」、文案 `DEMO_NOTE_TEXT`）作为第一张卡片挂进书页；`_make_note_card()` 对它去掉收藏按钮、标「示例笔记 · 不生成房子 · 不代表任何好友 / 仅演示」，点击走 `_open_demo_note()`。示例详情 `_demo_panel` 独立于真实 `_detail`，点赞 / 留言只改 `_demo_liked / _demo_likes_n / _demo_comments`，不写存档、不发请求、不生成房子。
- **收尾**：`_finish_shared_tour()` 清掉面板 → `tut_shared=11` → `ACCOUNT.use_private()` 重载 → 私人港湾摊开「港湾使用说明」（`_help`），`_onboard_chain=true`；点「知道了」`_close_help()` → `_show_welcome()`；欢迎页新增 `_welcome.gui_input` 与提示「点任意位置开始」（除按钮外子控件全部 `MOUSE_FILTER_IGNORE`），点任意处 → `_close_welcome()`：`welcome_seen=true`、`guide=3`、`tut_shared=0`。
- **跳过 / 再看一遍**：气泡上的「跳过」仍走 `_skip_guide()` → `_dismiss_guide()`，会一并把 `tut_shared` 归零；细则页的「再看一遍引导」仍从第 1 步（写心事）重来。

### 4. 节日祝福卡片
- 数据：`FESTIVAL_SOLAR`（元旦 1/1、情人节 2/14、儿童节 6/1、国庆节 10/1、圣诞节 12/25）+ `FESTIVAL_LUNAR`（2025~2030 春节 / 元宵 / 端午 / 七夕 / 中秋公历日期表）。`_festival_today()` 读系统本地日期（`--festival=<key>` 可钉一个，`--festival=none` 关掉，供验收 / 出图）。
- 触发：`_ready` 末尾 `call_deferred("_maybe_festival_card")`（仅普通启动、非 `no_save`）；教程未结束（`guide < 2` 或 `tut_shared != 0`）不弹；`community.festival_seen` 记 `YYYY-MM-DD:<key>`，同一节日一天只弹一次。
- 面板 `_show_festival_card()`：纯装饰（`memory_harbor` 无新素材）—— 顶部节日色带 + 大 emoji + 祝福标题 + 「今天是 X」+ 祝福语 + 署名；「收下祝福」为蓝纸条按钮。
- 共建港湾多一栏：列出城里其他成员（`_sync_members` / `ACCOUNT.shared_members`，最多 12 个蓝纸条可选）→ 写 ≤60 字祝福 → 「送出节日卡片」→ `_sync_node.send_chat(text, "card", to)`；未连上服务器时只在面板里提示「还没连上这座城」，不会崩、不发请求。聊天抽屉页眉在节日当天多一颗「节日卡片」可随时重开面板。
- 渲染：聊天消息 `kind="card"`，`_chat_rebuild()` 显示「🎴 某人 送你的节日卡片：祝福语 / 你送给 某人 的节日卡片：… / 某人 送给 某人 的节日卡片」；`_on_chat_msg()` 对收件人（未开抽屉时）给 toast。服务端无需改动：`/chat` 的 `kind` 直接入库（`q(kind,16)`）、`to_name` 随 `row_to_chat` 返回，`/pull` 原样带回。

## 二、测试
| 命令 | 覆盖 | 结果 |
| --- | --- | --- |
| `--tasktest` | 总回归（含个人页按钮：不再有「切换用户 / 换一个人」，管理用户仍可切换） | `bad=[]` |
| `--coachtest` | 原十步教程；第 10 步后进入共建参观 `tut_shared=1` | `ok []` |
| `--welcometest` | 欢迎页内容 / 礼花 / 收起状态 | `ok []` |
| `--tourtest`（新增） | 选港湾页提示 → 共建参观 2..10 → 书页示例笔记 → 本地点赞 / 留言 → 回私人港湾细则 → 知道了 → 欢迎页 → 点任意位置结束 | `ok []` |
| `--festivaltest`（新增） | 节日表、私人卡片、自动弹一次、共建写祝福选人送出、聊天框收发卡片消息 | `ok []` |

## 三、产物（12-24 09:31 重新打包）
- `dist/记忆港湾-手机版.apk`（98.8 MB）、`dist/记忆港湾-电脑版.exe`（126.8 MB），并已复制到桌面覆盖旧文件。
- `dist/web/` → 已重新发布：`https://memory-harbor.app.workbuddy.host/?sharecode=QQ54GYUQOV`（`mainPack = pack-202612240932.pck`，实际取包 200 / 23.8 MB）。
- 服务端保持 v13（`memory-harbor-sync.app.workbuddy.host`，`/health` 返回 version 13、4 城 / 9 条心事），无接口变动。
