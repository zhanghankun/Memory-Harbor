# 港湾的日常与故事（HarborLife）

这一套把"写心事 / 盖房子"接成了有头有尾的几件事：居民心愿的故事线、每天跟着天气变的小事、装饰套装与图鉴、共建大地标的灯塔、居民好感、黄昏/深夜时刻，以及把小镇拍成一张明信片。

- 逻辑层：`src/scripts/world/harbor_life.gd`（`class_name HarborLife`，纯数据/规则，不碰界面与 3D）
- 主场景接线：`src/scripts/ui/main.gd`（`_life`、`_check_chains` / `_check_sets` / `_tick_daily` / `_fill_community_life` / `_fill_codex` / `_open_postcard` …）
- 限定装饰模型与灯光：`src/scripts/rendering/decor.gd`（`mailbox` 红邮筒、`night_lamp` 夜灯、`flower_arch` 花环拱门、`lighthouse` 共建灯塔）
- 存档：`ACC.store_dir() + "memory_harbor_life.json"`（跟港湾槽走；老存档没有这个文件就从默认值开始，不影响已有玩法）
- 自检：`godot --headless --path src -- --lifetest`（会自己 `quit()`，不写盘）

---

## 1. 居民心愿链 / 小镇故事线

三条线各三步。步骤条件都是**单调计数**（建成、办过活动、计数增长），走到一步时记下当时的计数值（`bases`），所以老存档里早就攒够的旧计数不会让故事线一开就自动通关。

| 故事线 | 第 1 步 | 第 2 步 | 第 3 步 | 奖励 |
| --- | --- | --- | --- | --- |
| 邮差的信 | 建成邮局（`post`） | 在邮局办一场活动 | 再完成 2 个居民心愿（`wishes`） | 红邮筒 `mailbox` + 20 分 |
| 面包房的夜灯 | 建成面包房（`bakery`） | 在面包房办一场活动 | 镇上新住进 10 户人家（`homes`） | 夜灯 `night_lamp` + 20 分 |
| 花店的一束花 | 建成花店（`flower`） | 再摆下 4 件装饰（`decor`） | 和 2 位居民成为朋友（`friends`） | 花环拱门 `flower_arch` + 20 分 |

- 每次 `_check_ach()` 末尾都会调 `_check_chains()`（盖房、办活动、完成心愿、居民好感升级后都会走到）。
- 收尾时：加积分、把限定装饰放到离镇中心最近的空格（`_grant_decor`，无空地会提示腾一格）、弹出「故事收尾」庆祝卡，并把社区页刷一遍。
- 社区页「小镇故事线」每张卡右边是 `已完成` 或 `当前步 / 3`，下面写着下一步做什么、去哪做。
- `note_hosted(kind)` 在 `_host_event` 里记下"这栋楼办过活动"，即使活动已过期也算。

## 2. 每日小事（天气 + 时刻联动）

| 天气 / 时刻 | 这件小事 | 结算 |
| --- | --- | --- |
| 雨天 | 雨后蘑菇 | +2 分，收进手账 |
| 雪天 | 雪地脚印（带雪人） | +2 分 |
| 晴天夜里（≥20:00 或 <5:00） | 今晚的流星 | +2 分 |
| 晴天白天 | 断线的风筝（65%）/ 陌生人的纸条（35%，当天固定） | 风筝 +2 分；纸条 +1 分并把陌生人的话收进手账 |

- 每天一次，**点了才收下**（`_try_tap_daily`）；收下后当天不再生成，第二天按当时天气/时刻重新决定。
- 同一天天气变了（上午雨、下午晴）地上的小事会换种类，但「今天已收过」不会重置（`roll_daily`）。
- 生成在空地上（蘑菇优先湖边），气泡是常驻的（从 `SAY_BUBBLE.live` 里摘掉，点别处不会顺手关掉），点它本体或气泡都能收。
- 陌生人的话按 `DeterministicRNG.hash_text("stranger_<day>")` 从 `STRANGER_LINES` 里挑，同一天所有人看到同一句。
- 社区页第一张卡「今天的小事 · 名字」显示状态（还在镇上 / 已收下）与提示；收下后提示语换成 `DAILY_GONE_TEXT`。

### 2.1 2026-12-21 增强：红点、2D 气泡、自动照片

- **社区红点**：抽屉里的「社区」按钮左上角加了带数字的红点（28px、白边、轻微脉动），数字 = 居民心愿数 + 今天还没收的小事（`_community_badge_count` / `_refresh_community_dot`）；「社区」两个字变红，但**不再在字后写次数**（只保留红点上的数字）。抽屉收起时顶部只写「▲ 点这里打开」，抽屉打开时只写「▼ 收起」。
- **2D 说话气泡**：小事在镇上冒出来时，社区按钮上方会弹出一个米色 2D 气泡（`_show_community_tip`）：「今天的小事出现啦：断线的风筝 / 点『社区』看看它在哪儿～」，约 9 秒后自动消失，点气泡直接打开社区页；若当时正在登录页 / 欢迎页，或开着任意面板、正在玩小游戏，则不弹。
- **小事真的落在地图上**：3D 标记放大到 1.45 倍，脚下加一圈暖色光池（`GhibliStyle.glow_patch`），远一点也能看见；社区页卡片下方新增「在地图上找找看」按钮（`_go_to_daily`），点了会收起面板并把镜头拉到那一格。**指引只负责找到它**：`_go_to_daily` 会设 `_click_grace = 0.5` 并清掉按下记录，收起面板那一下的点击不会穿透到小事上把它收走；要收下仍需自己再点小事。
- **自动截图进卡片**：小事冒出来时 `_snap_daily()` 会把镜头临时移到事件正上方（约 3 帧）抓一张 720×432 的 3D 画面（拍照时藏起那只大说话气泡），存到 `user://daily/daily_<日期>_<种类>.png`，路径记在 `daily.shot` 里；社区页「今天的小事」卡直接显示这张照片（高 178、圆角相框）。天气/时刻导致小事换种类时 `roll_daily` 会清掉旧 `shot` 并重拍。
- **登录页 / 欢迎页不冒小事**：`_tick_daily` 在 `_start_panel`（登录页）或 `_welcome`（欢迎页）可见时直接返回，不摆 3D 小事、不弹 2D 气泡；进港后下一拍才出现。

## 3. 主题装饰套装 & 收藏图鉴

| 套装 | 三件 | 奖励 |
| --- | --- | --- |
| 湖畔茶会 | 全知但不全能的花园 / 公园 / 喷泉 | +15 分 |
| 灯火节 | 圣诞树 / 小月球 / 蘑菇小屋 | +20 分 |
| 游乐场 | 摩天轮 / 热气球 / 风车 | +25 分 |
| 远方来客 | 巨人 / 吃彩虹的长颈鹿 / 飞艇 | +25 分 |
| 铺路三件 | 小山路 / 人行道 / 柏油路 | +10 分 |

- "拥有"指当前这座港湾的 `community.decor` 里摆过（不要求同页/同时在摆）。
- `_check_ach()` → `_check_sets()`：新凑齐的套装只发一次奖励，弹「套装集齐」庆祝卡。
- **图鉴**：商店底部左边「📖 图鉴」按钮（`_toggle_codex`）。顶部显示「已收集 n / 31 种装饰 · 套装 x / 5 套」；每套一张卡（描述 + 每件 `✓` / `·` + 集齐奖励）；下面「全部装饰」两列：已有绿色 `✓ 名字`，限定未得灰色 `· 名字（限定）`，铺地标「铺地·免费」，其余标价格。
- 四件限定装饰（红邮筒 / 夜灯 / 花环拱门 / 共建灯塔）**不在商店出售**（`Decor.is_limited`，`_fill_shop` 跳过），只能从故事线 / 共建地标拿到，来源写在图鉴副标题里。

## 4. 合作大地标（共建模式）

- 装饰 `lighthouse`（共建灯塔）：全港所有人写的**非空心事 ≥ 6 条**且**参与人数 ≥ 2**（按 `by` 去重；没署名的本地心事算「我」）之后，社区页「共建大地标」卡里会出现「点亮灯塔」按钮（仅共建模式）。
- `_claim_coop_lm("lighthouse")`：`claim_coop` 记下已领 → `_grant_decor("lighthouse")` 把灯塔放到你镇上 → 弹「共建大地标」庆祝卡。只能领一次。
- 私人港湾只显示进度与提示（"去「共建港湾」连上服务器…"），不会出现按钮。

## 5. 相册 / 明信片模式

- 右下便签列第 5 颗 **✉**（`_post_btn`，`_toggle_peek` 里一并隐藏/显示）→ 打开「明信片」面板。
- `_open_postcard()`：打开面板，先选明信片上写什么，再点 **生成明信片**（`_generate_postcard` → `_make_postcard`）。三种写法（`_postcard_set_mode`，当前选项红字高亮）；面板顶部不再放多余的说明文字（原来的「选好一句话…」与随机模式的「让港湾替你挑一句…」都已删掉）：
  - **我的笔记**：一个**可滑动翻阅、点选的心情色卡片页**（参考「书」页设计，`PostcardNotePage` = 方格纸底 `NB_STRIP_GRID` + `ScrollContainer`（`_make_touch_scroll`，按钮拖拽也能滚）+ `VBoxContainer`）：
    - `_postcard_notes_list()` 按新 → 旧给出全部心事，每项带 `text / ts / mood`；
    - `_postcard_fill_notes()` 重建 `_postcard_note_items` 与卡片 `_postcard_note_cards`；没有笔记时放一句占位提示；保留上次选中的那条（`_postcard_note_sel_text`）；
    - `_postcard_note_card(it, width, order)`：每张卡 `PanelContainer`，底色 `Color(1,1,1,0.82).lerp(mood_col, 0.20)`、默认 1px 描边 `mood_col.darkened(0.10)`（`mood_col = MoodPalette.get_colors(mood)["main"]`），整卡叠一个透明 tap Button；上行「日期 · 心情名」+ 选中的右上角红字「✓ 印这张」，下行 15 号全文自动换行；
    - 点卡片 → `_postcard_pick_note(text)` 改 `_postcard_note_sel / _postcard_note_sel_text` → `_postcard_refresh_note_cards()`：选中卡底色加深到 `lerp(mood_col, 0.46)`、描边 2px 且更深，并亮出「✓ 印这张」；
    - `_postcard_chosen_line()` 在模式 0 直接取 `_postcard_note_items[_postcard_note_sel].text`（列表空时回落随机句）。
  - **自己写一句**：`LineEdit`，最多 46 字（`POSTCARD_LINE_MAX`）；空着点生成会提示先写一句，不会生成。
  - **随机暖心话**：从 `POSTCARD_WARM_LINES`（14 句暖心话）里随机取一句，点「换一句」（`_postcard_reroll`）可换；这一句居中、22 号字、行距 8、占一块 76 高的区域（`_postcard_rand_lbl`），左边留 92 宽占位让「换一句」按钮（92×46）不挤字。
- `_make_postcard(line)`：先把 UI 和 3D 常驻小事气泡藏起来，拍当前 3D 画面（headless 下会直接提示"没拍到"而不是报错），再把画面合成一张 **720×960** 的明信片：
  - 上方是照片（圆角卡纸 + 细边框）；
  - 城名 · 日期（`_city_title()`，缺省「记忆港湾」）；
  - 「一句话」用上面选中的那一句（`_postcard_clip` 截 46 字）；`_postcard_chosen_line` 取当前模式的话；
  - 右上红色邮戳「记忆港湾 / 明信片」；底部「—— 记忆港湾 · 写于纸上的小镇」。
- 面板里没生成时显示占位框；生成后换成明信片预览（`_show_postcard`），再点「存到相册 / 分享」。
- 合成结果存到 `user://postcards/postcard_<yyyyMMdd_HHmmss>.png`（`_postcard_dir()`），并在面板里显示。
- 面板按钮 **存到相册 / 分享**（`_share_postcard`）：
  - **Android**：`HarborDiag.savePostcardAndShare(srcPath, fileName)` —— Android 10+ 用 MediaStore 写进「图片/记忆港湾明信片/」并弹系统分享（`ACTION_SEND image/png`）；Android 9 及以下拷到应用外部图片目录（无需存储权限）。返回 `ok:…` / `err:…`。
  - **桌面**：复制到系统「图片」文件夹下的 `记忆港湾明信片/`（`OS.SYSTEM_DIR_PICTURES`）。
  - **网页版**：提示明信片已存在游戏存档里，可直接截图带走。

## 7. 居民成长与好感

- 每位居民（`Resident.rid` / `rname`：普通居民按 `res_<i>` 与 `RESIDENT_NAMES` 轮名，矮人按 `dwarf_<x>_<y>_<k>`）单独记好感。
- 点居民气泡：照旧 +2 分；同时调 `affinity_tap`：**每天前 3 次**互动各 +1 好感（第 4 次起当天不再涨，但 +2 分照给）。
- 累计互动次数 → 等级与升级奖励（各发一次）：

| 等级 | 累计次数 | 称号 | 升级奖励 |
| --- | --- | --- | --- |
| 0 | 0 | 陌生 | — |
| 1 | 3 | 点头之交 | +2 分 |
| 2 | 10 | 熟人 | +5 分 |
| 3 | 24 | 朋友 | +10 分 |

- 升级时 toast「+2 分 · 和<名字>成了「<称号>」 +N」并立刻 `_check_chains(false)`（所以「花店的一束花」的"和 2 位居民成为朋友"会在这时推进）；朋友数只算 3 级及以上。
- 成为朋友后，居民气泡里的台词有一半概率换成 `FRIEND_LINES`（"上次你帮我寄的信到了…"这类记得你的话）。
- 好感存档在 `memory_harbor_life.json` 的 `affinity` 里（`{rid: {n, day, taps, name}}`）。

## 9. 黄昏 / 深夜双模式

- 天气面板（点右上「天气」）里，五档天气下面新增一小组「时刻 · 只换光」：**跟随时间 / 黄昏 / 深夜**（`HarborLife.TIME_MODES`，存进 `time_mode`；当前那项带 `✓`，点完自动收起面板）。
- 对应 `_set_time_mode()`：改 `time_mode` → `_set_sky(DayNight.palette_at(_current_hour()))` → 刷城卡小字 + toast。只换光，不动天气、不动粒子。
- `_current_hour()` 末尾在 `--day` 之后接上：`HarborLife.time_hour(time_mode)`，黄昏固定 **18.4**、深夜固定 **22.4**，返回 `-1.0` 时仍走原来的真实时刻。
- 选了固定时刻：启动第一帧的 `_set_sky` 就按那个时刻的色板铺光（不会先白闪一下再变暗）；切换时走原来的 `_set_sky` 流程。

---

## 存档结构（`memory_harbor_life.json`）

```json
{
  "version": 1,
  "chains": {"post": 0, "bakery": 0, "flower": 0},
  "bases": {"post:2": 12},
  "hosted_seen": ["post"],
  "sets_claimed": ["tea"],
  "daily": {"day": 20261220, "kind": "kite", "got": false, "line": "不知谁家的风筝…"},
  "affinity": {"res_3": {"n": 12, "day": 20261220, "taps": 2, "name": "豆豆"}},
  "coop_claimed": ["lighthouse"],
  "collected_lines": ["等风的人，也会被风等到。"],
  "time_mode": 0
}
```

- `day` / `day_key` 形如 `YYYYMMDD`。
- `daily.shot`：今天小事自动截图的 `user://daily/…png` 路径（没有拍过就没有这个字段；换种类/换天会清掉）。
- 测试（`--*test`）与 `--shot` 一律 `no_save = true`：只读玩家存档、不改磁盘。

## 验收

```bash
# 新增：故事线 / 每日小事 / 套装图鉴 / 共建灯塔 / 好感 / 时刻 / 明信片
godot --headless --path src -- --lifetest
# 真渲染下还会真实生成一张明信片（headless 空渲染器会跳过拍摄）
godot --path src -- --lifetest

# 相关回归
godot --headless --path src -- --uitest --uxtest --decortest --coachtest --rultest \
  --storytest --newtest --welcometest --gametest --pagetest --synctest --harbortest \
  --jointest --mgfit --gatetest --mt2026test --favtest --playtest --caretest --notetest
```

出图参数（`--shot` 系列）：

- `--codex`：打开图鉴面板；`--community`：社区面板（含今天的小事 / 故事线 / 共建大地标）；`--weathermenu`：展开天气 + 时刻菜单；`--postcard`：打开明信片面板（三种写法），后接 `--postcardmode=0|1|2` 可直接停在「我的笔记 / 自己写一句 / 随机暖心话」某一档（出图用）。
- `--nocele`：不弹庆祝卡（拍面板时不想被"成就达成"压住）。
- `--item=mailbox|night_lamp|flower_arch|lighthouse`：四件限定装饰的特写机位（lighthouse 用退远的机位）。
- `--shotwait`：按快门前等小事冒出来、自动照片拍完（拍社区页「今天的小事」照片时加）。

`--lifetest` 覆盖：`HarborLife` 纯逻辑（时刻、每日小事映射/重置、故事线与 bases、套装、共建进度、好感升级与每日上限）、`_check_chains` 收尾/去重/送红邮筒/加分、`_grant_decor`、`_check_sets`、`_claim_coop_lm`（含人数不足不给）、图鉴/社区/商店列表文案、天气面板三项时刻与勾选/宽度/不出屏、`_tick_daily` 的 `DailyEvent_*` 节点与常驻气泡、点中收下/点空不收、登录页不摆小事不弹气泡、`_go_to_daily` 后紧跟的点击不会收走小事、社区标签只写「社区」且抽屉提示不带数量、明信片三种写法（笔记列表 / 自写 / 随机句与换一句 / 模式控件切换 / 空输入不生成）以及真渲染下的明信片生成（headless 自动跳过拍摄）。
