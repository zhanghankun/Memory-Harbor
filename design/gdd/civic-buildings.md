# 公共建筑 GDD：邮局 / 警察局 / 医院 / 消防局（三格 L 形 + 车辆 + 大型标识）

> 版本：v1.0（可直接指导 `building_catalog.gd` / `grid_city.gd` / `town_mesher.gd` / `main.gd` 的改动）
> 阶段：System GDD（占格系统 + 外观系统 + 数据条目）
> 作者：文策渊（design-strategist）
> 引擎：Godot 4.7.2 · GDScript · 低多边形 + 手绘纸艺（对齐 `design/art-bible/art-bible.md`）
> 关联：`design/gdd/post-race-side-scroll-v2.md`（邮局玩法入口与分流）
> 涉及数据：`src/scripts/world/building_catalog.gd`、`src/scripts/world/grid_city.gd`、`src/scripts/rendering/town_mesher.gd`、`src/scripts/ui/main.gd`、`src/scripts/world/community.gd`

---

## 0. 需求原文与范围

用户原话（必须逐条满足）：

> 邮局，警察局，医院，再增加一个消防局的设计细化：都做成三格（L形），连续的那两格是整体建筑，多的那一格停放汽车：邮局：绿色的卡车；警察局；蓝色小轿车，车顶有红蓝光；医院：白色卡车，车顶有明显红十字；消防局：红色消防卡车。邮局的标识板改成一个大的信封作为标识；警察局用大的警徽放在倾斜的屋檐上面；医院：巨大的红十字在屋顶。

拆成硬需求：

| # | 需求 | 落点 |
| --- | --- | --- |
| N1 | 邮局 / 警察局 / 医院 / **新增消防局** 都改成三格 L 形 | §2 占格模型（含与现有单格/学校 4 格/翻页/联机/拆除的兼容） |
| N2 | 连续两格 = 整体建筑，多出的一格 = 车位 | §2.1 语义、§2.3 派生规则 |
| N3 | 车位停对应车辆（绿卡车 / 蓝轿车红蓝顶灯 / 白卡车红十字 / 红消防车） | §3 对照表、§4 外观规格 |
| N4 | 标识：邮局大信封、警局倾斜屋檐大警徽、医院屋顶巨大红十字（消防局未指定 → §3 提案） | §3、§4 |
| N5 | 新增消防局 | §5 数据条目（id `fire`、POP_REQ、words、blurb、玩法现状） |
| N6 | 不脱离现有代码能力 | 每一处"要改哪里"都点到文件 + 函数 + 现有先例（学校 2×2） |

**不做**：不新增美术贴图（全部用 `_draw`/BoxMesh/CylinderMesh 图元拼）、不新增服务器字段（三格是客户端派生）、不改 `harbor.db` 结构、不改每日次数与经济。

---

## 1. 现状（读代码的结论，作为设计边界）

### 1.1 `building_catalog.gd`

- 目录条目字段：`id / name / sign / wall / roof / dark / words / blurb`（另可选 `water: true` → 必须挨湖）。
- 现有公共建筑（非 `home`）共 **18** 种，`POP_REQ` 也正好覆盖这 18 种（`pop_req(id)` 用 `.get(id, 0)`，**漏写就变 0 户门槛** → 新增条目必须同时进 `POP_REQ`，见 §13 验收）。
- 现有三个相关条目：`post`（sign `envelope`，words 寄/信/邮/明信片/包裹/快递/邮票，POP 5）、`police`（sign `shield`，POP 6）、`hospital`（sign `cross`，POP 8）。
- `sign` 只被 `town_mesher._signboard()` 的 `match` 消费（`"cross" / "envelope" / "shield" / "bowl"` …），新增 sign 值必须同时给它一个 `match` 分支，否则牌子空白。
- `palette(id)` 返回 `main/light/dark`，**只被 UI 用作色点**（`main.gd:15731` 玩法面板圆点、`main.gd:15922` 玩法列表圆点）。**场景里房子的墙/顶颜色来自 `MoodPalette.get_colors(mood)`（玩家心情色）**，见 `town_mesher.gd:63-75`。→ 这是 §3.3「识别度」问题的根源。

### 1.2 `grid_city.gd`

| 机制 | 现状 | 对我们的意义 |
| --- | --- | --- |
| `cells: {g → {mood, layers, notes, seed, kind}}` | 一栋建筑只在**锚点那一格**有一条记录；`layers` 按"写了几条"叠 | 三格楼的另外两格不进 `cells`（不产户数、不产生第二条存档） |
| `facing: {g → Vector2i}` | 门朝哪边（4 向，默认 `(0,-1)` 朝镜头），存档有 `face` 字段 | **直接复用来定 L 形的摆放朝向**，零 schema 变更 |
| `porches: {棚子格 → 店格}` | 由 `rebuild_porches()` 派生：非住宅且 `layers≥1` 的店，在 `g + facing` 那格生成棚子 | 与"车位"位置冲突 → 见 §2.4 |
| `annex: {附属格 → 本体格}` | 由 `rebuild_annex()` 派生：**只有 `kind == "school"`** 时把 2×2 的另外三格标成附属 | 三格楼要做的正是"把 annex 从正方形推广到 L 形" |
| `is_free(g)` | 已排除 `cells / decors / porches / annex / 靠湖` | 派生进 `annex` 后，**不必改** `is_free / add_decor / Decor` 等调用方 |
| `block_cells(g, n)` / `has_block_room(g, n)` / `nearest_free_square(g, n)` | 全部按 n×n 正方形写死，只给学校用 | 需要一套 L 形的对应函数（§2.5） |
| `homes()` | 住宅按 `layers` 户、功能建筑 `layers-1` 户 | 三格楼 `layers=1` → 0 户；不会因多占两格涨人口 |
| `count_kind(id)` | 数 `cells` 里的锚点条目 | 一栋算一家 ✓（累加限额不会被三格算成三家） |
| `build_blocks()` | 非住宅一律返回"单格一块"`cells:[g]` | mesher 按 block 分派，school 是特例分支（`town_mesher.gd:87-91`） |
| `top_planes()` | 按 `layers` 分层连通块 | 三格楼不走常规屋顶管线，不受影响 |
| 翻页 | 一页一座 `GridCity`：`_load_page_into_city()` 里 `cells.clear(); decors.clear()`，重放本页笔记，再 `community.apply_to` → `_rebuild` → `rebuild_porches()` + `rebuild_annex()`（`main.gd:5666-5668`） | 派生式 = 翻页自动恢复，**不存盘**（前提：翻页时 `facing` 也要干净，见 §9 风险 R2） |
| 联机 | 服务器 `notes` 表存 `gx/gz/kind/face/...`（`harbor_server.py:1975`）；别的客户端读同一份数据在本地重建 | 三格在每个人机器上派生结果一致 ✓；`kind` 是 `TEXT(24)` 无枚举校验 → 加 `fire` 不需要改服务器 |

### 1.3 `town_mesher.gd`

- `build()`：`if kind == "school": _school(...)` → 走专门的"四格一个院子"建模；其余走 `_build_shell → _build_roofs → _add_facade → _extras → _add_shopfront/_porch`（单格管线）。
- 招牌：`_signboard(node, rect, layer, nrm, kind, porch_anchor)`，牌子立在棚顶/墙上，图案用 `_sign_piece(holder, u, v, w, h, depth, color)` 一块块小方片拼（信封=深色矩形+两道白折线；盾=盾身+底座+十字；十字=两片红）。
- 学校有独立的夜间灯光开关：`_school_glass` 材质 + `_school_halos` 数组 + `set_school_lights(on)` / `school_lights_on()`（`town_mesher.gd:3087-3110`），由 `main.gd:6721` 每帧按 `hour` 调。→ **警局红蓝灯/医院顶灯照这个模式做**。
- 测试钩子：`TownMesher.force_extra = "annex"` + `--annexshot`（`main.gd:1848,3892`）。

### 1.4 `main.gd`（与公共建筑有关的入口）

| 位置 | 事实 |
| --- | --- |
| `GAMES`（`main.gd:95-113`） | 有 `post → 邮车大冒险 (MG_RACE2)`、`police → 合作拼图 (MG_PUZZLE)`、`school → 双人五子棋`；**没有** `hospital` / `fire` |
| `_fill_play()`（`main.gd:15882` 起） | 遍历 `BuildingCatalog.KINDS` 分三摊：`有玩法且已建` → ready、`有玩法未建` → locked、`无玩法但已建` → **idle**（显示"小游戏筹备中 · 点建筑可以「办一场活动」"）。→ **新增 `fire` 不加 `GAMES` 条目就自动落进 idle，玩法面板不用改一行** |
| `用法`：`_open_game(id)` | 直接用 `GAMES[id]["script"]` → 所以**没有小游戏就不要塞进 `GAMES`**（会空指针） |
| `_build_block_reason(kind, g, ...)` | 有 `school` 专门分支（"学校只能有一栋"、"要占四格"、"只能一层"由 `_build_block_reason` 的 `no_more`/`一层` 文案体现）；**L 形三格要在这里加分支** |
| 放置弹窗 | 选 `school` 时会 `nearest_free_square(_modal_grid, 2)` 自动挪位并改提示文案（`main.gd:11379-11386`）→ L 形照这个模式做 |
| `_maybe_warn_porch()`（`main.gd:11547`） | 写"（门前空着 · 会在这儿搭一个棚子）"之类 → 三格楼要单列一句"门前那格是车位，不搭棚子" |
| `_is_big_building(g)`（`main.gd:12771`） | `school` / `annex` 返回 true → 详情里的「调整/转门」箭头变灰（`main.gd:12790,12839,12977`），提示"连成一整栋的大建筑，门不能单独转" → **三格楼必须也算 big** |
| 点附属格 | `main.gd:6437-6438` `if city.is_annex(g): 打开 annex_at(g)`；`main.gd:6518-6519` 同 → 点车位=点主楼，**已有先例，照抄即可** |
| 拆房 / 搬家 / 调整 | 详情里的操作都作用于锚点格；删掉锚点后 `remove_cell → rebuild_annex()` 会清空派生 → 三格同时释放 ✓（需确认「搬家」落位时用 L 校验，见 §2.7） |
| 社区许愿池 | `community._spawn()`（`community.gd:495-511`）遍历 `BuildingCatalog.civic_ids()`，按 `cost_for(id, count)` 决定要不要许愿 → **加了 `fire` 就自动开始许愿**（见 §9 R4） |
| 成就 | 公共建筑相关成就按"建成 N 种"阈值（`civic_4` / `civic_8`）→ 18 → 19 种只会更容易达成，不破坏 |

---

## 2. 占格模型：三格 L 形（核心系统设计）

### 2.1 语义定义

设玩家写入的那一格（`cells` 里的锚点）为 **a**，门朝向为 **d = facing_at(a)**（4 向之一，默认 `(0,-1)` 朝镜头）。

```
r = Vector2i(-d.y, d.x)        # d 顺时针旋转 90° = 主楼的"右端"方向
主楼两格（整体建筑）:  a        与  a + r
车位一格:             p = a + r + d     （"车库端"的正前方）
```

默认朝向 `d = (0,-1)` → `r = (1,0)` → 三格 = `(0,0)  (1,0)  (1,-1)`：

```
            ┌──────┬──────────┐
  朝街道 →   │ 主楼 │ 主楼     │        ← gz = 0：a 与 a+r 连续两格（门开在 a 这一端）
 (d=(0,-1))  │ 门   │（车库端）│
            └──────┴────┬─────┘
                        │ 车位           ← gz = -1：p = a + r + d（停在车库端门前）
                        └────────
                        gx: a.x      a.x+1
```

- **「连续的那两格是整体建筑」**：由 `_civic_l()` 一次性把 `a` 与 `a+r` 画成**一栋**（一片坡顶、一扇贯通两格的立面、中间没有墙）——与学校 `_school()` 的"主楼横跨两格"同一手法。
- **「多的那一格停放汽车」**：`p` 格只画地坪 + 车辆 + 轮挡线，**不盖房、不能加层、不能放装饰、不能当空地再盖房**（进 `annex` → `is_free` 自动为假）。
- 朝向语义：`d` 同时是"这栋楼面向哪条街"和"车位突向哪边"。玩家在写心事的弹窗里点箭头选朝向 = 选 L 形的摆向；**建好之后不能再转**（`_is_big_building` 拦住，沿用既有规则："L 形一转，车位会转到别人的房子/装饰上"）。
- 为什么车位放"车库端门前"而不是"两格中间的正前方"：
  1. 主楼两端功能不同（一端是门/大厅，一端是车库卷帘门），车位贴着车库端读起来才像消防局/邮局；
  2. 放在 `a+d`（门那一端）会和现有 `porch`（棚子位）抢同一个格子，衍生一堆特例；
  3. 现有 `_is_big_building`、点击附属格打开本体、`is_free` 的调用都不必改。

**没有镜像选项**：`r` 只取 `d` 顺时针这一侧（不做"放不下就镜像"）。理由：记住"主楼永远在门向的右手边"就行；要换边就换个朝向，玩家点两下箭头的事。

### 2.2 单一真源（放哪里）

`BuildingCatalog` 加：

```gdscript
## 三格 L 形的公共建筑（主楼两格 + 车位一格）。单一时点：占格、校验、渲染都问这里。
const CIVIC_L := ["post", "police", "hospital", "fire"]

static func is_civic_l(id: String) -> bool:
	return CIVIC_L.has(id)
```

（放 catalog 而不是 `grid_city`，因为"哪几种楼是三格"是建筑知识，不是网格知识；`grid_city` / `town_mesher` / `main.gd` 都调它。现有的 `BuildingCatalog.needs_lake(id)` 是同一风格先例。）

### 2.3 派生规则（`GridCity.rebuild_annex()` 扩展）

现有：

```gdscript
func rebuild_annex() -> void:
	annex.clear()
	for g in cells:
		if kind_at(g) != "school": continue
		for c in block_cells(g, 2):
			if c != gv: annex[c] = gv
```

改成（伪码，示意要改的地方）：

```gdscript
func rebuild_annex() -> void:
	annex.clear()
	civic_l.clear()                     # 新增：anchor → {"d":d, "main":a+r, "lot":p}
	for g in cells:
		var kind := kind_at(g)
		if kind == "school":
			for c in block_cells(g, 2):
				if c != g: annex[c] = g
		elif BuildingCatalog.is_civic_l(kind):
			var d := facing_at(g)
			var r := Vector2i(-d.y, d.x)
			var m: Vector2i = g + r
			var p: Vector2i = g + r + d
			# 派生前置条件：两格都在格线内，且不被别的东西占着（不把"自己"算占用）
			if in_bounds(m) and in_bounds(p) \
					and not cells.has(m) and not cells.has(p) \
					and not decors.has(m) and not decors.has(p) \
					and not porches.has(m) and not porches.has(p) \
					and not annex.has(m) and not annex.has(p) \
					and not touched_by_lake(m, 0.42) and not touched_by_lake(p, 0.42):
				annex[m] = g
				annex[p] = g
				civic_l[g] = {"d": d, "main": m, "lot": p}
```

新增查询（给 mesher / main / 校验用）：

```gdscript
var civic_l := {}                                # anchor → {d, main, lot}

func civic_l_of(g: Vector2i) -> Vector2i:         # 这一格属于哪栋三格楼（主楼第二格 / 车位 / 锚点自己）
	if civic_l.has(g): return g
	if annex.has(g): return annex.get(g, NO_GRID)
	return NO_GRID

func civic_part(g: Vector2i) -> String:           # "anchor" / "main" / "lot" / ""
	if civic_l.has(g): return "anchor"
	for a in civic_l:
		var info: Dictionary = civic_l[a]
		if info["main"] == g: return "main"
		if info["lot"] == g: return "lot"
	return ""
```

**要点**

- 这三格是**派生**的，不进 `cells`、不进存档、不进服务器：和 `porches` / `annex`(school) 同一个设计口径（"从哪一格是店、门朝哪边推出来"，见 `grid_city.gd:421,498` 的注释）。所以不存在"存档里的车位和主楼对不上"。
- 派生是**自愈**的：万一它俩被占（老存档里本来就有邻居，或翻页时算错），这次就不派生 → 那栋楼退回"单格旧形态"（§2.6），不报错、不崩、不丢数据。
- 迭代顺序无关：`cells` 里两个 civic_l 锚点互斥（放置校验挡住），不可能抢同一格。

### 2.4 `porches`（棚子）必须让位给车位

现状 `rebuild_porches()`（`grid_city.gd:423`）会给**所有**非住宅且 `layers≥1` 的店在 `g + facing` 冒出一格棚子。三格楼的 `p` 在"车库端"，`a + d` 在"门那端"——**不冲突**，但会出现"邮局门口一顶小布篷 + 旁边一个大车位"的混乱组合。

**规则**：`is_civic_l(kind)` 的楼**一律不生成棚子**（它们的大标识在屋顶/屋檐，不靠布篷立牌子）。

- 改 `rebuild_porches()`：`if BuildingCatalog.is_civic_l(kind_at(gv)): continue`。
- 连带要改的提示：`_maybe_warn_porch()` 加一条：
  - `is_civic_l(_modal_kind)` → `_facing_lbl.text = "（三格公共建筑：门前那格是车位，不搭棚子）"`。
- 影响面检查：`porch_at / porch_of / is_porch` 的调用点不用改（少一栋有棚子而已）；`_signboard(..., porch_anchor)` 的 `_porch_anchor(city, gv)` 对没有棚子的店本来就会回落"贴墙挂"（`town_mesher.gd:1398-1412` 的注释说明"返回 {} 表示这面前没有棚子"）→ **老单格旧形态的邮局/警局/医院仍能挂小牌，不会消失**。

### 2.5 放置校验与自动挪位（跟学校 2×2 一个套路）

`GridCity` 新增（和 `has_block_room / nearest_free_square` 成对）：

```gdscript
## 以 a 为锚点、朝向 d，放一栋三格 L 楼行不行（放置阶段用：a 本身也得空）
func has_civic_room(a: Vector2i, d: Vector2i) -> bool:
	var r := Vector2i(-d.y, d.x)
	for c in [a, a + r, a + r + d]:
		if not in_bounds(c) or not is_free(c):
			return false
	return true

## 离 origin 最近的、该朝向下放得下的锚点；找不到回 NO_GRID
func nearest_free_civic(origin: Vector2i, d: Vector2i) -> Vector2i:
	# 与 nearest_free_square 同一份遍历骨架（19×23 全扫，437 格，无所谓性能）
```

`main.gd` 的落点（照 `main.gd:11379-11386` 的学校先例）：

| 时机 | 行为 |
| --- | --- |
| 弹窗里选了 `is_civic_l` 的类型 | 若 `not has_civic_room(_modal_grid, _facing)`：`nearest_free_civic(_modal_grid, _facing)` → 找到就挪过去，`_modal_hint.text = _grid_label(格) + "　（已经挪到能放下三格的地方）"`；找不到就**不挪**并让 `_build_block_reason` 拦下提交 |
| 弹窗里点箭头换朝向 | `_facing` 一变就重新跑上面的检查（现在是"棚子提示"刷新，多一段 L 校验刷新） |
| 提交时 | `_build_block_reason` 加分支：`若 is_civic_l(kind) 且 not city.has_civic_room(g, facing) → "「邮局」要占三格（主楼两格 + 车位一格）——这一带放不下，换个地方或换个朝向"` |
| 找不到任何位置 | 明确一句："这一页放不下三格的%s —— 翻到下一页，或先拆掉一间挡住它的房子"，**绝不退化单格**（同一 kind 两种语义会毁掉识别度与后续维护） |
| 建筑已是三格楼，玩家又写了一层 | 见 §2.6「限一层」 |

**注意 `_build_block_reason` 里的 `g` 是锚点格、`facing` 取的是"这一次提交要用的朝向"**（弹窗里 `_facing`），不是 `city.facing_at(g)`（旧楼那才是建好时的朝向）。提交前的 `city` 里还没有这栋新楼，所以 `is_free` 对新楼三格都成立 ✓。

### 2.6 层数与旧形态

| 情形 | 规则 |
| --- | --- |
| 新建三格楼 | **只允许 1 层**（和学校一致）。`layers > 1` 的再加一条心事 → `_build_block_reason` 拦下："公共建筑只有一层 —— 想多写，写进同一层的记事里"。文案由工程定，重点是**必须拦**（`_civic_l()` 是按固定高度建模的，硬叠层会出现"屋顶里长屋顶"） |
| 老存档里已经是 2 层的 `post/police/hospital` | 不动它。它几乎必然 `has_civic_room` 为假（多层楼通常挨着邻居）→ 走 §2.6 的"旧形态"：保持单格外观 + 现有 `_signboard` 小牌；**不能**再加层（提示"公共建筑只有一层"） |
| 老存档里是 1 层、且旁边两格刚好都空 | 会自动升级成三格（因为派生成立）→ 见 §9 R3（建议首次出现时 toast 一句） |

### 2.7 拆除 / 搬家 / 调整

| 操作 | 行为 | 依据/要改的地方 |
| --- | --- | --- |
| 点主楼第二格 / 车位 | 打开**锚点**那栋的详情（`is_annex(g) → annex_at(g)`，`main.gd:6437,6518` 已有） | 不用改 |
| 拆掉 | 删锚点那一格 → `remove_cell → rebuild_annex()` 清空派生 → 三格同时释放 | 不用改（前提是拆房入口只对 `cells` 的 key 操作，现状如此） |
| 搬家 | 以「锚点 + 朝向」为整体校验落点：`has_civic_room(new_a, facing_at(old_a))`；不通过就整栋不动并提示"这里放不下三格" | **要改**：`main.gd` 的搬家落位处（现在只按单格 `is_free` 判）。找到 `_sync_local_moves` / 搬家确认那一段，把 `is_civic_l` 加到校验上 |
| 调整（就近挪一格） / 转门 | `_is_big_building` 返回 true → 四个箭头变灰、点击被拦（现有提示文案"连成一整栋的大建筑，门不能单独转"可复用；建议对 civic_l 改成"三格的公共建筑不能单独转门 —— 要换朝向就拆了重建"） | **要改**：`_is_big_building()` 开头加 `if BuildingCatalog.is_civic_l(city.kind_at(g)): return true` |
| 装饰 | `add_decor` 已排除 `annex` → 车位与主楼第二格放不了装饰 ✓ | 不用改（**需回归验证**，见 §13） |
| 铺地 / 斑马线 | `decors` 走同一路径，同样被 `annex` 挡住 ✓ | 不用改 |
| 翻页 | 派生式 → 自动恢复 | **要改**：`_load_page_into_city()` 里补 `city.facing.clear()`（现在只清了 `cells/decors`，见 §9 R2） |
| 联机 | 服务器只存锚点那条（`gx/gz/kind/face`），所有客户端本地派生一致；`kind` 列无枚举校验 | 不改服务器 |
| 户数 / 人口门槛 | `homes()` 只数 `cells` 的 `layers` → 不涨人口；`count_kind` 只数锚点 → 累加限额算一家 | 不用改（回归验证） |

---

## 3. 四栋楼对照表

### 3.1 总表（按用户原话逐项对齐）

| id | 名称 | 形态 | 主楼（两格整体） | 车位车辆 | 主标识（屋顶/屋檐） | 辅标识 | POP_REQ | 玩法入口（现状） |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `post` | 邮局 | L 三格 | 米绿墙 + 绿坡顶（`#3f7a55`）+ 报刊窗 + 门旁两个绿邮筒 | **绿色小卡车**（车斗装着几只信袋） | **一个大的信封**（挂在门楣/山墙正面，白底深色信封折线） | 门口红/绿邮筒、门灯 | 5 | 邮车大冒险（共享横板）/ 邮车夜路（私人俯视） |
| `police` | 警察局 | L 三格 | 灰蓝墙 + 深蓝顶（`#232d45`）+ 探照灯 + 蓝白条纹门柱 | **蓝色小轿车**，**车顶红蓝两色警灯（交替闪）** | **大警徽立在倾斜的屋檐上**（前倾挑檐 + 盾形徽章 + 金边星） | 门口蓝灯、门前短栏杆 | 6 | 合作拼图（拼成落永久地标） |
| `hospital` | 医院 | L 三格 | 米白墙 + 淡红顶（`#cf6a63`）+ 双开门 + 雨棚 | **白色卡车**，**车顶明显红十字** | **屋顶正中的巨大红十字**（`#ce4b42`，高出屋脊一点） | 门楣小十字牌 | 8 | 无小游戏（"筹备中"，可办一场活动） |
| `fire` | 消防局（新） | L 三格 | 暖红墙 + 砖红顶 + **高卷帘门**（车库端整面）+ 水带架/警铃 | **红色消防卡车**（云梯 + 水枪 + 顶灯） | 屋顶**大消防徽**（盾 + 火焰；用户未指定 → 本文件提案，见 §3.2） | 卷帘门警示条、警铃 | 7（建议） | 无（"筹备中"），可办活动；§5.3 给一句活动设想 |

### 3.2 需要拍板的两个点（先说清）

**① 消防局的标识（用户只明确了三栋）**

- 提案 **A（推荐）**：屋顶大**消防徽** —— 盾形底 + 盾心一团火焰（`#F7C96B` 金黄的三角/水滴组），盾底 `#8e3f3a`、金边 `#d6a84a`。它在形状上与"警徽（盾+星）"区分明显（火焰 vs 星），又能和警察局共用"盾"的语汇（都是徽章、都是制服机构）。
- 提案 B：屋顶一顶**红色消防头盔**轮廓（更像"帽子"、更童趣，但和纸艺小镇的建筑体块混在一起不好认）。
- 提案 C：屋顶**大黄铜警铃 + 卷帘门上方红白斜条**（不挂"徽"，靠门识楼）。
- 我推荐 A；三者都零贴图、纯 BoxMesh/CylinderMesh/三角面拼。

**② 「绿色卡车 / 蓝色小轿车 / 白色卡车 / 红色消防车」会不会被"心情色"冲掉？**

这是本需求最大的隐性冲突，必须摆在明面上：

- **代码事实**：场景里房子的墙与顶用的是**玩家写下那段心事时的心情色**（`town_mesher.build` → `MoodPalette.get_colors(mood)`）。`building_catalog` 里的 `wall/roof/dark` 只用于 UI 色点。
- 所以"邮局是绿色的"这件事，在现有系统里**并不成立**——玩家心情若是「忧伤」，邮局的墙就偏蓝灰。
- 方案 **A（推荐，不动支柱）**：**墙/顶继续跟随心情色**（守住 `game-concept` 支柱二「情绪有颜色」），把"一眼认出"交给三样东西：**① 三格 L 形轮廓 ② 固定行业色的车辆 ③ 屋顶/屋檐的大型标识（形状，非颜色）**。车辆与标识是**固定色**（不随心情），它们是这栋楼的"制服"。
- 方案 **B（更直白，但碰支柱）**：四栋楼的墙/顶**固定成行业色**（绿/蓝/白红/红），不跟心情。识别度最高、最贴用户描述的"邮局是绿的"，但破例破坏"所有房子按心情上色"的统一规则，也会让"我的邮局"不再是"我心情的颜色"。
- 建议：**先上 A**（改动小、不动地基），若用户实机看过仍觉得"不够一眼认出"，再评估 B（B 的改动只在 `build()` 里给 `is_civic_l` 的 block 换成 `BuildingCatalog.palette(kind)`，是一处 3 行的开关）。
- 无论 A/B：**标识与车辆永远是固定行业色**（这是识别的主力）。

### 3.3 颜色表（标识/车辆/辅标识 —— 固定，不跟心情）

| 用途 | 色值 | 说明 |
| --- | --- | --- |
| 标识牌面 | `#f8f2e3` | 沿用 `_signboard` 的 `plate` |
| 标识描边/深色 | `Color(0.32,0.26,0.20)` | 沿用现有手绘描边 |
| 邮局绿（车/标识边） | `#3f7a55`（深 `#265039`） | catalog post |
| 警局深蓝（车/徽） | `#232d45`（中 `#3c4a6b`） | catalog police |
| 警徽金 | `#d6a84a` | 新增（金色点缀，art-bible 属暖黄系） |
| 警灯红/蓝 | `#d84a42` / `#3f6fd0` | 红蓝双色，交替亮 |
| 医院白（车身） | `#f7f0e2` | art-bible Wall White |
| 红十字 | `#ce4b42` | 沿用 `_signboard` 的 cross 色 |
| 消防红（车/顶） | `#b8503c`（深 `#7c3226`） | catalog fire（新） |
| 火焰金 | `#F7C96B` | art-bible Joy |
| 车轮/底盘 | `Color(0.20,0.19,0.18)` | 沿用 v1 邮车的轮色 |

---

## 4. 外观规格（`TownMesher._civic_l()`）

### 4.1 分派（要改的地方）

`town_mesher.gd:87` 附近，在 `if kind == "school":` 之后加一个 `elif`：

```gdscript
	if kind == "school":
		_school(node, city, cells[0] as Vector2i, pal, vit)
		_add_ground_shadow(node, city, city.block_cells(cells[0] as Vector2i, 2))
		blocks.append(...); continue

	if BuildingCatalog.is_civic_l(kind) and city.civic_l.has(cells[0] as Vector2i):
		_civic_l(node, city, cells[0] as Vector2i, kind, pal, vit)
		_add_ground_shadow(node, city, _civic_l_cells(city, cells[0] as Vector2i))
		blocks.append({"node": node, "cells": cells, "mood": mood, "kind": kind})
		continue
```

- `cells[0]` 就是锚点（`build_blocks` 对非住宅返回 `[g]`）。
- **必须带 `and city.civic_l.has(...)`**：老存档单格楼 / 放不下三格的老楼 → 继续走常规单格管线（有 `_signboard` 小牌、`_porch`、`_add_shopfront`），行为与今天一模一样，不炸。
- 三格楼**不走** `_add_facade / _extras / _add_shopfront / _porch / _signboard`（全都只服务单格 1.15 宽的体块）。招牌逻辑在 `_civic_l` 内自己画大号。

### 4.2 尺寸（世界单位，`GridCity.CELL = 1.15`）

以 `a` 为锚点、`d` 为朝：主楼中心 = `(world(a) + world(a+r)) / 2`，沿 `r` 方向长 `2×CELL - 0.10 = 2.20`，沿 `d` 深 `CELL - 0.10 = 1.05`（与学校 `_school` 主楼同一组数字，好复用同一套腰线/檐口/窗的画法）。

| 部件 | `post` | `police` | `hospital` | `fire` |
| --- | --- | --- | --- | --- |
| 墙高 `h` | 1.10 | 1.30 | 1.75 | 1.35 |
| 屋顶 | 双坡（山墙） | **前倾挑檐**（朝 `d` 那道檐向外探 0.26、下压 0.10，徽章就钉在这道斜面） | 缓坡双坡 | 双坡 + 车库端一段平顶 |
| 窗 | 两格各 2 扇（含报刊大窗） | 2 扇高窄窗 | 4 扇（上下两排） | 2 扇小窗 |
| 门 | 中门 0.42 宽 | 门 + 蓝白条门柱 | 双开门 0.52 | **卷帘门 0.60 宽 × 0.78 高**（车库端整面） |
| 烟囱/塔 | 屋脊小通风帽 | 挑檐两端小柱 | 屋顶小排气帽 | **消防水塔/晾水带杆**（一根细杆 + 两个圈，0.5 高） |

### 4.3 主标识（用户点名的三样，工具就用 `_sign_piece`）

| 楼 | 位置 | 尺寸（世界单位） | 画法 |
| --- | --- | --- | --- |
| 邮局 · **大信封** | 朝 `d` 的立面正上方（门楣上方、屋檐下），凸出墙面 0.03 | 牌 0.60 × 0.42；信封 0.50 × 0.32 | 米白牌 + 深色信封矩形 + 两道白折线（从左右上角收到中心：直接放大现有 `sign=="envelope"` 的写法，`_sign_piece` 的 u/v/宽高按 1.6× 放大）+ 偶尔换心情色盖一个"邮票"小方片 |
| 警察局 · **大警徽（倾斜屋檐上）** | 钉在朝 `d` 的**前倾挑檐斜面**上（法线朝上偏前），不能贴垂直墙 | 盾 0.46 宽 × 0.54 高，厚 0.035 | 深蓝盾身（`#232d45`）+ 盾下 0.10 宽金边 + 盾心金色五角星（用 5 个三角拼或用 `CylinderMesh` 压扁成星形，皆可）+ 盾底一条金横杠。徽章整体沿檐面法线向外凸 0.04，斜度说明"它是挂在斜檐上的"，不是飘在墙上 |
| 医院 · **巨大的红十字** | **屋顶正中最高处**（屋脊上），平放/微斜 | 横 0.62 × 0.20，竖 0.20 × 0.62，厚 0.04，高出屋脊 0.03 | 两块 `#ce4b42` 的 BoxMesh 叠十字（沿用 `sign=="cross"` 的比例放大）。十字外加一圈 0.03 的白边（`#f7f0e2`），白天夜里都跳得出来 |
| 消防局 · **大消防徽**（提案） | 屋脊正中，或前檐上方 | 盾 0.44 × 0.50；火焰 0.24 × 0.30 | 砖红盾（`#8e3f3a`）+ 金边 + 金色火焰（3 个细长三角叠一个水滴）= 与警徽"同语系、不同图" |

> 三块屋顶/立面标识的**可读性指标**：默认镜头距离（`CAM_START = 24`）下，标识的**短边 ≥ 0.18 世界单位**（≈ 屏幕 8~10px）→ 上面的尺寸都过线（最保守的是警徽的"星"，取 ≥ 0.14）；标识与背景的明度差 ≥ 30%（白底深图 / 深底金图）。

### 4.4 车位（`p` 格）与车辆

| 元素 | 规格 |
| --- | --- |
| 地坪 | `p` 格中心画 `0.94×0.94` 的浅色水泥板（`#DCD6E0` ~ 白色，比草地亮一档）+ 一格细描边。**不画围栏、不画棚顶**（棚顶会遮住车顶的灯/十字，尤其是俯视镜头） |
| 停车线 | 两条 0.05 宽白线（沿 `d` 方向，左右各一）+ 车头前一根轮挡条（0.30×0.05×0.05 的浅灰条） |
| 车 | 长 0.66（卡车 0.74）× 宽 0.36 × 车轮底 0；车身离地 0.03（两个轮子 `CylinderMesh` r=0.075，深色） |
| 车头朝向 | 朝 `d`（和主楼同向，停在"车库端"门前）；车头前有一块小挡风玻璃（浅色 `#cfe0e6`） |
| 车顶特征 | 邮局：车斗 3 个信袋（米白小方块 + 红绳）；警局：**车顶红蓝两灯 + 中间一条白灯条**（红蓝交替亮，见 §4.5）；医院：**车顶一个明显红十字**（0.20×0.06 的薄片十字，白底红字）+ 车头一条小红条；消防局：**云梯**（两根细长条叠在车顶，长 0.50）+ 卷盘水管（圆环）+ 车顶蓝红灯条 |
| 车位兜底 | 若 `p` 格因任何原因没派生（旧楼/被占）：**不画车位也不画车**（不要画一辆悬在空地上的车） |

### 4.5 白天 / 夜晚与动画（移动端性能约束）

| 灯 | 白天（`hour < 17.5`） | 夜晚（`hour ≥ 17.5`） | 实现 |
| --- | --- | --- | --- |
| 警局车顶红蓝灯 | 灭（红/蓝漆色仍可见） | **交替闪**：红 0.35s → 蓝 0.35s → 全灭 0.15s（≈1.2s 一循环） | 两个共享 `StandardMaterial3D`（红/蓝）的 `emission_energy_multiplier` 在 0 / 1.6 之间切 |
| 警局门口蓝灯 + 探照灯 | 灭 | 常亮（微蓝） | 复用 `_school_glass` 那套"共享材质 + 静态引用"模式 |
| 医院十字（屋顶 + 车顶） | 靠色彩反差（红在白墙/白车上） | 轻微自发光（`emission_energy = 0.8`），不刺眼 | 一个共享材质 |
| 邮局门灯 | 灭 | 常亮暖黄 | 同上 |
| 消防局卷帘门内灯 / 警铃 | 灭 | 内灯常亮 + 警铃红点慢闪（1.6s） | 共享材质 |
| 钟点变化 | 白天 → 夜晚时，在既有的 `main.gd:6721`（`TownMesher.set_school_lights(...)` 那一段）逐帧调用 `TownMesher.set_civic_lights(phase)` | — | `phase` = 0/1/2 三态枚举（灭 / 红亮 / 蓝亮），由 `main` 按 `hour` 和时间算好传入，**town_mesher 不做时间判断**（和 `set_school_lights(on)` 的职责边界一致） |

**性能红线**（都是"别那么做"）：

1. **不要**给每颗警灯加 `OmniLight3D`（4 栋 × 2~3 盏 = 8~12 个动态光 → 移动端必掉帧）。发光只用 `emission` + 现有 bloom。
2. **不要**每帧改 `Node3D.transform`/`rotation`（那会触发变换回写）。警灯闪烁用**材质 emission 的 3 态切换**（每帧最多 6~8 次 uniform 赋值，可接受）。
3. 车辆/标识全部是**静态 `MeshInstance3D`**（BoxMesh/CylinderMesh），面数量级：每栋 ≤ 40 个 mesh、每 mesh ≤ 24 面；**不生成新的贴图文件**。
4. 标识共用 1~2 个材质（米白 / 深色），**不要**每个牌子独立材质。
5. `set_civic_lights` 要用静态数组存引用（照 `_school_halos`），重开一眼就能清，避免节点销毁后的悬空引用。

---

## 5. 消防局：新增条目

### 5.1 `building_catalog.gd`

```gdscript
	{
		"id": "fire", "name": "消防局", "sign": "flame",
		"wall": "f0dccd", "roof": "b8503c", "dark": "7c3226",
		"words": ["消防", "着火", "火灾", "灭火", "救火", "火警", "119",
			"消防车", "消防员", "冒烟", "浓烟", "演习", "警报"],
		"blurb": "卷帘门一响，整条街的心都提了一下",
	},
```

**`words` 的取舍（重要，防误判）**：

- **不要**放单字 `"火"`：`火锅`（餐厅）、`火大/冒火`（愤怒心情词）都会命中 → 一篇写"今晚吃火锅"的日记会被猜成消防局；catalog 的 `guess()` 是"命中词数多者胜"，单字会拉平票数、把别的店挤掉。
- **不要**放单字 `"烟"`（抽烟、烟花的语境太多）；用 `"冒烟 / 浓烟"`。
- `"119"` 是中文语境下最强识别词，留。
- 与现有 18 个 kind 的词表**无重复**（已核：`火`/`烟` 相关词在现有词表里没有单字形式）。
- 另一个轻微风险：`"演习"` 可能与学校（`上课/考试`）撞；命中数相同时按 `KINDS` 顺序取前者（`guess()` 用 `>` 严格大于，先到先得）—— 建议把 `fire` 排在 `school` **之后**（即加在表尾），让有"演习"但没"消防"的句子留在学校。

### 5.2 `POP_REQ` 与累加限额

```gdscript
	# 消防局：镇子有一定规模才养得起（比警察局晚、比医院早）
	"fire": 7,
```

- 放在 `POP_REQ` 字典里（**必须放**，`pop_req` 默认 0 → 漏了就是 0 户门槛，免费开张）。
- 累加口径沿用 `cost_for(id, already) = pop_req × (already+1)`：第 1 家 7 户、第 2 家 14 户。
- **是否限"一镇一栋"**：学校是"只能有一栋"（`_build_block_reason` 里 `count_kind("school") > 0` → 拦）。建议消防局**同样限一栋**（镇级设施 + 三格占地，且它是"镇子够大了才设"的语义）。⇒ 在 `_build_block_reason` 里加一段：`if kind == "fire" and city.count_kind("fire") > 0: return "消防局一镇一座 —— 镇上已经有一个了"`。**待用户拍板**（不限也行，只是第 2 家要 14 户且再占三格）。
- 在 `POP_REQ` 里的位置不影响逻辑（字典无序），但要加注释说明它在这条阶梯的哪一档（现状：post 5 → police 6 → school 7 → hospital 8 → observatory 9）。

### 5.3 玩法入口

- **不写进 `GAMES`**（否则 `_open_game("fire")` 会取 `GAMES["fire"]["script"]` 崩）。`_fill_play()` 会自动把它放进 "另外建成的…暂时还没有小游戏" 那一摊，面板文案"小游戏筹备中 · 点建筑可以「办一场活动」"——**零改动**。
- 可玩性保底：**「办一场活动」是通用功能**（`main.gd:13222,13537`，任何功能建筑都能办，花 5 点港湾货币抬全镇人气几天）→ 消防局一建成就已经有互动价值，不是"死楼"。
- **1 句话活动设想（未立项，不承诺）**：

  > **消防疏散演练**：给消防车让出一条路 —— 把三个冒烟的纸箱在 20 秒内一一浇灭（点准烟点即可，无失败惩罚）。

  这句话只是"以后要做的话大致是个什么"，不进任何排期；真要做时另开 GDD + 走 `GAMES["fire"]` 注册 + 复用"每天 3 次"的 quota（`community` 的 `wins_left` 按 kind 自动支持新 kind，不用改常量）。
- **每日次数 / 奖励**：消防局当前**不产生任何每日额度**（它没有小游戏）。新增 `fire` 不会影响 `post/police/...` 的每日 3 次。
- 社区许愿池：`community._spawn` 会自动把 `fire` 加入"许愿"候选（只要 `homes ≥ cost_for("fire", 已有数)`）。⇒ 见 §9 R4。

---

## 6. 与现有玩法入口的关系（汇总，别写错）

| 建筑 | 玩法现状（代码事实） | 本轮要不要动 |
| --- | --- | --- |
| 邮局 `post` | `GAMES["post"] = 邮车大冒险 / MG_RACE2`（当前**私人港湾也进了横板**，工程侧将在 Task #3 恢复分流：私人→`mg_race` 俯视三车道，共建共享→`mg_race2` 横板）。服每日 3 次（`kind="post"`） | 只动分流（工程侧）。本文件的邮局三格外观不影响入口 |
| 警察局 `police` | `GAMES["police"] = 合作拼图 / MG_PUZZLE`（4×4 双人合作，拼完落永久地标：雕塑 / 大榕树，`game_reward_landmark`） | 不动 |
| 医院 `hospital` | **没有小游戏**（不在 `GAMES`）→ 玩法面板显示"小游戏筹备中"，可办活动 | 不动（不要编造"医院有玩法"） |
| 消防局 `fire`（新） | **没有小游戏**（不进 `GAMES`），可办活动 | 仅加数据条目 |

---

## 7. 分阶段实装建议（每阶段可独立上线、可回滚）

| 阶段 | 内容 | 可见变化 | 验收（节选） |
| --- | --- | --- | --- |
| **P0 数据**（0.5 天） | catalog 加 `fire` 条目 + `POP_REQ["fire"]=7`；`CIVIC_L` 常量 + `is_civic_l()`；`_signboard` 给 `"flame"` 一个小火焰分支（防旧形态空白牌） | 消防局可以被写出来、单格、有小牌；玩法面板出现"消防局 · 筹备中"；许愿池开始许愿 | 写"着火"日记 → 建出消防局；`count_kind` 正常；成就 `civic_8` 不受影响 |
| **P1 占格**（1.5 天） | `grid_city`：`civic_l` 缓存、`civic_l_of/civic_part`、`rebuild_annex` 扩展、`has_civic_room`、`nearest_free_civic`、`rebuild_porches` 排除 civic_l；`main.gd`：`_build_block_reason`（三格/一层/一栋）、放置弹窗挪位、换朝向重校验、`_maybe_warn_porch` 提示、`_is_big_building`、搬家落位校验、`_load_page_into_city` 清 `facing` | 四栋楼变成"一格房 + 两格不能用的空地"（中间态，1~2 天）；不能再往那两格盖房/放装饰；能拆、能翻页、联机同步 | §13 的 A/B 组全过 |
| **P2 外观**（2~3 天） | `town_mesher._civic_l()`：两格整体主楼 + 车位地坪 + 车辆 + 大标识；`build()` 分派；旧形态回退 | 用户看得见的那一步：三格 L 形、四辆车、三个大标识 | §13 的 C 组 |
| **P3 灯与动画**（0.5~1 天） | `set_civic_lights(phase)` + `main.gd:6721` 处接入 | 夜里警灯闪烁、医院的十字微微发光 | §13 的 D 组 + 帧率回归 |
| **P4 可选**（按用户拍板） | ① 老单格公共建筑"自动升级"时的提示 toast；② 老楼"迁到三格新址"的搬家向导；③ 消防局活动立项；④ "出勤中"空车位彩蛋 | — | 不阻塞前三阶段 |

> 建议顺序的理由：P1 的占格语义是后面所有东西的地基，而且它**在视觉上还看不到**的那两天里，最容易把兼容问题（翻页/联机/拆除/许愿池）一次性测完；P2 只做"画"，风险最小、也最容易被用户验收。

---

## 8. 验收清单

### A. 占格（三格 L 形）

- [ ] A1 在空地上写一条"寄了一封信"，类型选「邮局」→ 落成后可看到：锚点格有楼、`a+r` 格有楼（整体）、`p = a+r+d` 格是车位。
- [ ] A2 换 4 个朝向各建一次：三格始终是 L（`a`、`a+r`、`a+r+d`），车位永远在"车库端前方"。
- [ ] A3 主楼第二格与车位**不能**再被写入新建筑、不能放装饰/铺地（`is_free` 为假）。
- [ ] A4 点主楼第二格 / 点车位 → 打开的是**同一栋**的详情（锚点那栋），详情标题是「邮局」。
- [ ] A5 拆掉锚点 → 三格同时空出来，立刻可以在那两格盖别的。
- [ ] A6 翻到第 2 页再翻回第 1 页 → 三格与车都还在（派生恢复）；不会留空格、不会多楼。
- [ ] A7 联机：A 建一栋三格邮局，B 的屏幕上看到一模一样的三格（服务器只多了一条 note，没有额外记录：`notes` 行数 +1，不是 +3）。
- [ ] A8 人口：建三格邮局后 `city.homes()` 不变（公共建筑 `layers=1` → 0 户）；`count_kind("post")` +1（不是 +3 → 累加限额不会跳到第 2 家 10 户）。
- [ ] A9 三格楼**不能**再写第二层（`_build_block_reason` 拦下并给文案）。
- [ ] A10 三格楼**不能**转门（`_is_big_building` 为真，四个箭头变灰）。
- [ ] A11 搬家：把三格邮局搬到放不下三格的地方 → 整栋不动 + 明确提示（不会只挪锚点、留下孤儿车位）。
- [ ] A12 斜靠边 / 靠湖 / 靠别的房子：`nearest_free_civic` 会把它挪到能放下的地方并改提示文案；整页都放不下时给"翻页或先拆"的文案，**不**静默退化单格。

### B. 兼容（老存档 / 默认行为不回归）

- [ ] B1 老存档（三栋都是单格）载入不报错；它们仍是单格外观 + 现有的小招牌；仍可点开详情、拆掉、搬家。
- [ ] B2 老存档里单格邮局旁边恰好空出两格时：自动变三格（派生成立）；且**不会**吃掉任何已有建筑/装饰（派生前置条件挡住了）。
- [ ] B3 学校（2×2 四格）行为完全不变（`_school`、`rebuild_annex` 的 school 分支、`has_school_room`、`--annexshot` 自检仍过）。
- [ ] B4 其它 15 种功能建筑（餐厅/花店/…）的棚子、招牌、门口小摊、加层全部不变。
- [ ] B5 `--mgfit`、`--annexshot` 等既有自检全过；`building_catalog` 里每个非 home 的 kind 都在 `POP_REQ` 里（可写一条自检）。
- [ ] B6 `fire` 出现在玩法面板的"筹备中"那一摊，**不**出现在 ready/locked；点它不崩（不调 `_open_game`）。
- [ ] B7 消防局可以用「办一场活动」。

### C. 外观（用户要看的那一步）

- [ ] C1 四栋楼在默认镜头距离下都能一眼认出是"三格 L、两格里是房子"。
- [ ] C2 邮局：车位上是一辆**绿色卡车**；楼正面有一个**大的信封**标识（明显大于以前的棚顶小牌）。
- [ ] C3 警察局：车位上是一辆**蓝色小轿车**，**车顶有红蓝两色灯**；徽章在**倾斜的屋檐**面上（从正面俯视看得见徽章，不是贴在垂直墙面）。
- [ ] C4 医院：车位上是一辆**白色卡车**，**车顶有明显红十字**；**屋顶正中有巨大的红十字**。
- [ ] C5 消防局：车位上是一辆**红色消防卡车**（云梯可辨）；屋顶有消防徽（若采纳提案 A）。
- [ ] C6 车位：画了地坪线 + 轮挡，**没有**棚顶遮住车顶的灯/十字；旧形态（没派生车位）的楼不画车。
- [ ] C7 四辆车的颜色**不随心情色变化**（把心情改成"忧伤"再来看：墙/顶变了，车与标识不变）。
- [ ] C8 三格楼的墙/顶仍跟随心情色（若采纳方案 A）；且三种情绪下都不糊成一团（标识与车始终跳得出来）。

### D. 灯与性能

- [ ] D1 白天：警灯不亮；夜里（`hour ≥ 17.5`）：红蓝交替闪（0.35s 一档），医院十字微亮，邮局门灯亮。
- [ ] D2 移动端目标机型上：四栋楼全建起来 + 夜景，帧率不低于加之前（±2 fps）；没有新增 `OmniLight3D`；`--raceself`/性能日志里 draw call 与 mesh 数在预算内（每栋 ≤ 40 mesh）。
- [ ] D3 反复翻页 20 次、拆建 10 次，`set_civic_lights` 不产生悬空引用（无 "previously freed instance" 报错）。

---

## 9. 风险与缓解

| # | 风险 | 影响 | 缓解 |
| --- | --- | --- | --- |
| **R1** | **场景墙/顶用心情色，不是 catalog 的行业色** —— 用户说"邮局：绿色的卡车"、"警察局蓝色小轿车"，但楼本身不一定是绿的/蓝的（`town_mesher.gd:63-75`） | 用户可能觉得"没做出来" | 车辆与标识**固定行业色**（主力识别）；§3.2 给 A/B 两方案让用户拍板；先上 A（不动支柱），实机不满意再切 B |
| **R2** | `_load_page_into_city()` 只 `cells.clear(); decors.clear()`，**没清 `facing`** —— 上一页的朝向可能污染这一页，而 L 形恰好依赖 `facing` | 翻页后车位朝反方向、三格错位 | P1 里补 `city.facing.clear()`（顺带修掉旧隐患）；派生前的 `has-civic-room` 前置校验本身也是一层保险 |
| **R3** | 老存档单格公共建筑"自动升级"成三格后，会占了玩家原本打算盖房/放装饰的两格 | 玩家困惑"我的空地怎么没了" | 只在"两格全空"时才派生；建议首次出现时 toast 一句"「邮局」扩建成了三格（主楼两格 + 车位）"；不提供全局开关（P4 可给"迁回单格"的搬家向导） |
| **R4** | `community._spawn()` 自动开始许 "build fire"，但许愿时**不检查有没有一块空的三格地** | 玩家许了愿却做不到（镇子太挤） | ① POP_REQ 设 7（晚解锁，那时通常还有空地）；② P4 可选：给 `_spawn` 加"本页存在可放 L 的空位"才许愿（需在 community 里访问 city 的 `nearest_free_civic`，是跨模块改动，先记着） |
| **R5** | 新增 kind 漏进 `POP_REQ` → 门槛 0 户，直接免费 | 经济/进度崩 | §8-B5 的自检；`POP_REQ["fire"]=7` 与条目同批提交 |
| **R6** | `fire` 的 `words` 误伤（单字"火"/"烟"） | 日记被猜成消防局 | 词表只用≥2字的词；`fire` 放 `KINDS` 表尾 |
| **R7** | 三格楼与既有 `_build_block_reason` 文案、`_maybe_warn_porch` 提示打架 | 提示自相矛盾（"门前会搭棚子" + "车位"） | §2.4 的 `_maybe_warn_porch` 分支；文案统一口径"三格公共建筑：门前那格是车位，不搭棚子" |
| **R8** | 移动端性能：发光灯/车辆 mesh 过多 | 掉帧 | §4.5 五条红线（不新增动态光、材质 3 态切换、静态 mesh、共享材质、静态引用数组） |
| **R9** | `_civic_l` 按固定高度建模，与"功能建筑能加层"的旧规则冲突 | 屋顶里长屋顶 | 一层限制（§2.6）；老的多层楼走旧形态，不重画 |
| **R10** | 旧单格楼的 `_porch` 因为"不生成棚子"而消失（civic_l 楼的棚子被排除） | 旧楼看起来"少了块布" | 只会发生在"已是三格"的楼（它不画棚子是因为有车位）；旧单格楼不进 civic_l 分支 → 棚子照旧；回归验证 §8-B1 |

---

## 10. 代码改动点清单（给工程侧照抄）

| 文件 | 函数/常量 | 改动 |
| --- | --- | --- |
| `world/building_catalog.gd` | `KINDS` | 加 `fire` 条目（§5.1，放表尾） |
| | `POP_REQ` | 加 `"fire": 7` |
| | 新增 `CIVIC_L` / `is_civic_l(id)` | 单一真源（§2.2） |
| `world/grid_city.gd` | 新增 `var civic_l := {}` | `rebuild_annex()` 里维护（§2.3） |
| | `rebuild_annex()` | 加 civic_l 分支；保留 school 分支 |
| | `rebuild_porches()` | 跳过 `is_civic_l(kind_at(gv))` |
| | 新增 `civic_l_of(g)` / `civic_part(g)` | 查询 |
| | 新增 `has_civic_room(a, d)` / `nearest_free_civic(origin, d)` | 放置/搬家校验 |
| `rendering/town_mesher.gd` | `build()` | `if kind == "school"` 之后加 civic_l 分支 |
| | 新增 `_civic_l(node, city, anchor, kind, pal, vit)`、`_civic_l_cells(city, anchor)` | 主楼两格 + 车位 + 车辆 + 大标识（§4） |
| | `_signboard()` 的 `match` | 加 `"flame"`（小火焰，给旧形态兜底） |
| | 新增 `set_civic_lights(phase)` + 静态材质/节点数组 | 与 `set_school_lights` 同款（§4.5） |
| `ui/main.gd` | `_build_block_reason()` | 加 civic_l 的"三格 / 一层 / 消防局一镇一座"分支；**保留** school 分支 |
| | 放置弹窗（`main.gd:11379` 附近） | 选 civic_l 时 `nearest_free_civic` 挪位 + 文案；换朝向时重校验 |
| | `_maybe_warn_porch()` | civic_l → "门前那格是车位，不搭棚子" |
| | `_is_big_building()` | civic_l → true（并给"三格的公共建筑不能单独转门"文案） |
| | 搬家落位校验 | civic_l 用 `has_civic_room(new_a, facing_at(old))` |
| | `_load_page_into_city()` | 补 `city.facing.clear()`（R2） |
| | `main.gd:6721`（夜灯 tick） | 加一行 `TownMesher.set_civic_lights(phase)` |
| `world/community.gd` | — | **不改**（`civic_ids()` / `_spawn` / 成就 自动覆盖新 kind） |
| `server/harbor_server.py` | — | **不改**（`notes.kind` 是自由文本，三格是客户端派生） |

---

## 11. 待主理人 / 用户拍板项

1. **§3.2 ②**：公共建筑的墙/顶要不要改成固定行业色？**推荐 A（保持心情色 + 固定行业色的车与标识）**；B 是"更直白、但破支柱二"的备选。
2. **§3.2 ①**：消防局的屋顶标识选 A（盾+火焰，推荐）/ B（消防头盔）/ C（警铃+卷帘门斜条+不挂徽）。
3. **消防局 POP_REQ = 7** 是否合适；是否**限一镇一栋**（推荐：限）。
4. **三格公共建筑限一层**（推荐：限；老存档的多层楼保持旧形态不动）。
5. **老存档单格楼自动升级成三格**（推荐：自动 + 首次 toast）；若要更保守，可改为"只在玩家再写一条时升级/或提供手动迁址"。
6. **车位永远有车**（推荐：是）；"出勤中 / 空车位"的夜间彩蛋要不要做（P4，不建议现在做——会带来"我的车去哪了"的困惑）。
7. **消防局活动设想**（§5.3 那一句）是否立项（现在只写"筹备中 + 办活动"，不排期）。
8. 医院 / 消防局的标识要不要**文字**（如「急诊」「119」）？建议**不要**（中文字体块在 3D 里容易糊、要额外贴图资源）；全靠形状+颜色，信息在详情面板里给。
