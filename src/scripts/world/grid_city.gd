# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name GridCity
extends RefCounted

## 口袋城市的格子模型。
##
## 三条规则（也是玩家能感知的全部规则）：
##   1. 一个作文格子 = 一个房位。一栋房子只占一格，位置由玩家挑。
##   2. 同一个格子里再写一条，房子就往上长高一层。
##   3. 相邻格子里心情相同的两栋房，会连成一座大房子（中间那堵墙不存在）。
##
## 第 3 条不是"把两个模型拼近一点"，而是靠**体素面剔除**实现：
## 相邻同色的面直接不生成，于是墙体与屋顶天然连续。
##
## v0.4 的两处变化：
##   - 纸面放大到 19×23 = 437 格（一张够写很久的稿纸）。
##   - 房子不再填满格子：只有**朝外的面**向内缩进 5%，占地约 90%。
##     被邻居遮住的那一侧完全不缩，所以相邻同色的房子仍然是同一块实体，
##     合体效果一点不丢；缩进的只是建筑外轮廓。

## 湖：纸面上的水面。圆心用格子坐标（可以是小数），半径也按格算。
## 湖占住的格子不能建房 —— 但湖不挡路，纸面上还有四百多个空格。
## 摆位刻意避开演示城镇与装饰，落在四角，从全景看才有"水"。
##
## **第一张纸固定用这一组**：老存档的房子是按这四口湖挑的位置，
## 湖要是挪了，房子就泡进水里了。第 2 页起每页用自己的种子随机长（见 make_page）。
const LAKES := [
	{"c": Vector2(-6.0, -8.0), "r": 2.05},
	{"c": Vector2(7.0, 8.6), "r": 1.95},
	{"c": Vector2(-8.0, 9.2), "r": 1.55},
	{"c": Vector2(5.0, -10.0), "r": 1.45},
]

const NO_GRID := Vector2i(9999, 9999)    # "没有这一格"的哨兵（和 main.gd 里的同名常量一致）
const CELL := 1.15                       # 一格的世界边长（正方形）
const HALF_W := 9                        # 横向 gx ∈ [-9, 9]
const HALF_H := 11                       # 纵向 gz ∈ [-11, 11]
const GRID_W := HALF_W * 2 + 1           # 19 列
const GRID_H := HALF_H * 2 + 1           # 23 行
const CELL_COUNT := GRID_W * GRID_H      # 437
const FLOOR_H := 0.95                    # 一层的高度
const PAGE_MARGIN := 1.75                # 页边留白（比格线更宽，留白里放池塘与草木）
const FOOT := 0.90                       # 房子占地 ≈ 格子的 90%
const INSET := CELL * (1.0 - FOOT) * 0.5 # 每侧内缩 0.0575

# 房位：Vector2i(gx, gz) -> { mood:int, layers:int, notes:Array, seed:int, kind:String }
var cells := {}
# 装饰占位：Vector2i(gx, gz) -> 装饰 id（"windmill" / "fountain" …）
var decors := {}
# 门朝哪边：Vector2i(gx, gz) -> 单位向量（四选一，默认 (0,-1) —— 朝镜头这一面）
#
# 一栋楼的门朝哪边由玩家在写第一条心事的时候定；老存档没有这一项，
# 读出来就是默认的 (0,-1)，和以前一模一样。
var facing := {}
# 店面门前的棚子：棚子格 -> 店面本体所在的格。
#
# 功能建筑"独占两格"：一格本体、一格棚子。棚子格不进 cells（它没有楼层），
# 只占位 —— 所以它不能建房、不能摆装饰、也长不高。
# 二楼往上只叠在本体那一格上，"棚子上方留空"是自然的。
var porches := {}
# 附属格：给"一栋占好几格"的功能建筑用（现在只有学校 —— 2×2 四格）。
# 附属格 -> 本体格。本体那一格在 cells 里，其余三格只占位：不能建房、不能摆装饰、
# 也不能长高，但会挡住别的东西盖进来。
var annex := {}
# 三格 L 形公共建筑（邮局 / 警察局 / 医院 / 消防局，见 BuildingCatalog.CIVIC_L）：
# 锚点格 -> {"d": 门朝向, "main": 主楼第二格 a+r, "lot": 车位格 a+d}
# 和棚子、学校附属格一样是**派生**的：不进 cells、不进存档，rebuild_annex() 重算。
var civic_l := {}
# 斑马线：Vector2i(gx, gz) -> 行人穿越方向（单位向量，只沿 x 或 z）
#
# 只有**路口旁边那一格路面**算斑马线，行人只能踩着它过马路。
# 值是"行人该沿哪个轴走"，所以它同时是"可以踩上柏油路"的许可证：
# 没有它，柏油路对行人就是墙。
var crosswalks := {}

# 这一页的地面种子。0 = 第一张纸（沿用上面那四口固定的湖）。
#
# 为什么要种子：每张纸的草木与湖泊都该是"另一块地"，不能翻到第 2 页
# 还是一模一样的风景。种子在新建页时随机取一次、写进存档，
# 之后每次载入都还原成同一块地 —— 否则湖会挪位，房子就泡水里了。
var seed_i := 0
# 这一页的湖（圆心格坐标 + 半径，按格算）
var lakes: Array = LAKES.duplicate(true)


## 把这页换成"seed_value 那块地"。0 就是第一张纸那四口固定的湖。
func make_page(seed_value: int) -> void:
	seed_i = seed_value
	if seed_value == 0:
		lakes = LAKES.duplicate(true)
	else:
		lakes = _gen_lakes(seed_value)


## 按种子随机长几口湖。
## 三条约束，都是为了"能住人"：
##   1. 离纸心远一点 —— 镇子总是从中间长出来，湖压在中心就没地方盖房；
##   2. 两口湖别黏在一起（中间至少留一格多草地，不然读起来是一片沼泽）；
##   3. 圆心收在纸内，半径别顶到页边。
static func _gen_lakes(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	var want := rng.randi_range(3, 5)
	var guard := 0
	while out.size() < want and guard < 400:
		guard += 1
		var c := Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-10.0, 10.0))
		var r := rng.randf_range(1.30, 2.30)
		if c.length() < 4.4 + r:
			continue
		var ok := true
		for l in out:
			if c.distance_to(l["c"] as Vector2) < r + float(l["r"]) + 1.2:
				ok = false
				break
		if ok:
			out.append({"c": c, "r": r})
	if out.is_empty():
		# 极小概率一口湖都没挑出来：给一个保底的，免得这张纸上一滴水都没有
		out.append({"c": Vector2(-6.5, -8.5), "r": 1.6})
	return out


# --------------------------------------------------------------------------
# 路网：路口与斑马线
# --------------------------------------------------------------------------

func is_road(g: Vector2i) -> bool:
	return decor_at(g) == "path_road"


## 重算斑马线。装饰（尤其是铺地）一变就要重算一次。
##
## 规则：只有**三岔及以上的路口**才算"需要过街"的地方。直路和拐角不放斑马线 ——
## 一条直路上凭空冒出一条斑马线，读起来像"这里出过事"。
## 每个路口朝着每条支路，把相邻那一格路面标成斑马线，
## 行人过街的方向就是**垂直于那条支路**的方向。
func rebuild_crosswalks() -> void:
	crosswalks.clear()
	var roads := {}
	for g in decors:
		if str(decors[g]) == "path_road":
			roads[g] = true
	if roads.size() < 3:
		return
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for g in roads:
		var arms: Array = []
		for d in dirs:
			if roads.has(g + d):
				arms.append(d)
		if arms.size() < 3:
			continue
		for d in arms:
			var n: Vector2i = g + d
			if not roads.has(n) or crosswalks.has(n):
				continue
			# 断头路不放斑马线：那格路是个圆头收口，白条铺上去会悬在路口外
			var ndeg := 0
			for dd in dirs:
				if roads.has(n + dd):
					ndeg += 1
			if ndeg <= 1:
				continue
			# 行人沿支路的垂线穿过：支路是 (1,0) 就沿 z 走
			crosswalks[n] = Vector2i(d.y, d.x)


func is_crosswalk(g: Vector2i) -> bool:
	return crosswalks.has(g)


func cross_axis(g: Vector2i) -> Vector2i:
	return crosswalks.get(g, Vector2i.ZERO)


# --------------------------------------------------------------------------
# 坐标
# --------------------------------------------------------------------------

func in_bounds(g: Vector2i) -> bool:
	return absi(g.x) <= HALF_W and absi(g.y) <= HALF_H


func is_free(g: Vector2i) -> bool:
	return in_bounds(g) and not cells.has(g) and not decors.has(g) \
		and not porches.has(g) and not annex.has(g) and not touched_by_lake(g, 0.42)


## 这一格是不是水面（湖）
func in_lake(g: Vector2i) -> bool:
	var p := Vector2(float(g.x), float(g.y))
	for l in lakes:
		if p.distance_to(l["c"] as Vector2) < float(l["r"]) * 0.96:
			return true
	return false


## 这一格连边角是不是压在水面上。
##
## `in_lake` 只问"格心在不在水里"，于是紧贴水边那一圈的格心还在岸上、
## 但整块地面有一半泡在水里 —— 菜地会长到湖面上，路也能铺上去，
## 看起来像浮在水面的木板。pad 是"离水边还得再留多远"（按格算）：
## 半格 0.575 太狠（沿湖一圈全空掉），0.42 刚好把肉眼可见的压边挡掉。
func touched_by_lake(g: Vector2i, pad: float = 0.0) -> bool:
	var p := Vector2(float(g.x), float(g.y))
	for l in lakes:
		if p.distance_to(l["c"] as Vector2) < float(l["r"]) + pad:
			return true
	return false


## 这一格上下左右有几面挨着水（0 = 不靠湖）
func lake_sides(g: Vector2i) -> int:
	var n := 0
	if in_lake(g + Vector2i(1, 0)):
		n += 1
	if in_lake(g + Vector2i(-1, 0)):
		n += 1
	if in_lake(g + Vector2i(0, 1)):
		n += 1
	if in_lake(g + Vector2i(0, -1)):
		n += 1
	return n


## 离 origin 最近的、空着的、靠水的格子 —— 捕鱼小屋要落在这种地方。
## 一格都找不着就退回 nearest_free，免得调用方拿到一个不能盖的坐标。
func nearest_free_beside_lake(origin: Vector2i = Vector2i.ZERO) -> Vector2i:
	var best := NO_GRID
	var best_d := 1 << 30
	for gx in range(-HALF_W, HALF_W + 1):
		for gz in range(-HALF_H, HALF_H + 1):
			var g := Vector2i(gx, gz)
			if not is_free(g) or lake_sides(g) <= 0:
				continue
			var d: int = absi(g.x - origin.x) + absi(g.y - origin.y)
			if d < best_d:
				best_d = d
				best = g
	if best == NO_GRID:
		return nearest_free(origin)
	return best


## 湖心的世界坐标（给渲染用）
func lake_world(i: int) -> Vector3:
	if i < 0 or i >= lakes.size():
		return Vector3.ZERO
	var c: Vector2 = lakes[i]["c"]
	return Vector3(c.x * CELL, 0.0, c.y * CELL)


func lake_radius(i: int) -> float:
	if i < 0 or i >= lakes.size():
		return 0.0
	return float(lakes[i]["r"]) * CELL


func is_built(g: Vector2i) -> bool:
	return cells.has(g)


func has_decor(g: Vector2i) -> bool:
	return decors.has(g)


func decor_at(g: Vector2i) -> String:
	return str(decors.get(g, ""))


func add_decor(g: Vector2i, id: String) -> void:
	# 水面上什么也不铺：路、菜地、树都算。老存档里已经压在水上的那几件
	# 由 Community.apply_to 在载入时清掉（见那边的注释）。
	if in_bounds(g) and not cells.has(g) and not porches.has(g) \
			and not touched_by_lake(g, 0.40):
		decors[g] = id
		rebuild_crosswalks()


func remove_decor(g: Vector2i) -> void:
	decors.erase(g)
	rebuild_crosswalks()


func world_pos(g: Vector2i) -> Vector3:
	return Vector3(float(g.x) * CELL, 0.0, float(g.y) * CELL)


func world_to_grid(p: Vector3) -> Vector2i:
	# 格子中心在 gx*CELL，所以直接四舍五入
	return Vector2i(int(roundf(p.x / CELL)), int(roundf(p.z / CELL)))


## 格线区的半宽 / 半深（不含页边留白）
func grid_half_x() -> float:
	return (float(HALF_W) + 0.5) * CELL


func grid_half_z() -> float:
	return (float(HALF_H) + 0.5) * CELL


## 整张纸的半宽 / 半深（含留白）
func paper_half_x() -> float:
	return grid_half_x() + PAGE_MARGIN


func paper_half_z() -> float:
	return grid_half_z() + PAGE_MARGIN


func paper_half() -> float:
	return maxf(paper_half_x(), paper_half_z())


# --------------------------------------------------------------------------
# 房位数据
# --------------------------------------------------------------------------

func add_note(g: Vector2i, note: Dictionary, mood: int, seed_value: int,
		kind: String = "home") -> void:
	if cells.has(g):
		var c: Dictionary = cells[g]
		c["layers"] = int(c["layers"]) + 1
		(c["notes"] as Array).append(note)
		# 在已有房子上再加一层时换了类型 → 整栋改名，招牌跟着换
		if kind != "" and kind != "home":
			c["kind"] = kind
	else:
		cells[g] = {
			"mood": mood,
			"layers": 1,
			"notes": [note],
			"seed": seed_value,
			"kind": kind,
		}
		# 门朝哪边：新房子才定，之后再加层不改 —— 门不会因为写第二条心事就转个向
		var f: Variant = note.get("face", null)
		if typeof(f) == TYPE_ARRAY and (f as Array).size() == 2:
			facing[g] = Vector2i(int(f[0]), int(f[1]))
	# 学校一落成，另外三格立刻变成操场 / 主楼的一部分（附属格）
	rebuild_annex()


## 这一页上有几家这种店（住宅不算）。累加限额要用。
func count_kind(id: String) -> int:
	if id == "" or id == "home":
		return 0
	var n := 0
	for g in cells:
		if str(cells[g].get("kind", "home")) == id:
			n += 1
	return n


func kind_at(g: Vector2i) -> String:
	if not cells.has(g):
		return ""
	return str(cells[g].get("kind", "home"))


func set_kind(g: Vector2i, kind: String) -> void:
	if cells.has(g):
		cells[g]["kind"] = kind


func mood_at(g: Vector2i) -> int:
	if not cells.has(g):
		return -1
	return int(cells[g]["mood"])


func layers_at(g: Vector2i) -> int:
	if not cells.has(g):
		return 0
	return int(cells[g]["layers"])


func set_mood(g: Vector2i, mood: int) -> void:
	if cells.has(g):
		cells[g]["mood"] = mood


# ---- 朝向 ----

const FACES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

## 这一格的门朝哪边（老存档 / 非法值一律回默认的"朝镜头"）
func facing_at(g: Vector2i) -> Vector2i:
	var f: Vector2i = facing.get(g, Vector2i(0, -1))
	for c in FACES:
		if c == f:
			return c
	return Vector2i(0, -1)


func set_facing(g: Vector2i, d: Vector2i) -> void:
	if cells.has(g):
		facing[g] = d


## 这一格门前那一格（店面要在这儿搭棚子）
func porch_cell(g: Vector2i) -> Vector2i:
	return g + facing_at(g)


func is_porch(g: Vector2i) -> bool:
	return porches.has(g)


## 棚子格属于哪一栋（不是棚子就 NO_GRID）
func porch_at(g: Vector2i) -> Vector2i:
	return porches.get(g, NO_GRID)


## 这栋店门前有没有棚子（棚子格坐标；没有就 NO_GRID）
func porch_of(g: Vector2i) -> Vector2i:
	for k in porches:
		if porches[k] == g:
			return k
	return NO_GRID


## 重算所有棚子。每次改完房子调一次 —— 它是由"哪一格是店、门朝哪边"推出来的，
## 不单独存盘，所以不存在"存档里的棚子和房子对不上"这种事。
func rebuild_porches() -> void:
	porches.clear()
	for g in cells:
		var gv: Vector2i = g
		if BuildingCatalog.is_home(kind_at(gv)) or layers_at(gv) < 1:
			continue
		var d := facing_at(gv)
		var p: Vector2i = gv + d
		if not in_bounds(p):
			continue
		if cells.has(p):
			continue
		if decors.has(p) or porches.has(p) or touched_by_lake(p, 0.42):
			continue
		# 三格公共建筑不搭布篷（它们的大标识在屋顶/屋檐，门前那格另有安排）
		if BuildingCatalog.is_civic_l(kind_at(gv)):
			continue
		# 别的房子（学校 / 三格公共建筑）的附属格上也不能长棚子
		if annex.has(p):
			continue
		porches[p] = gv


func remove_cell(g: Vector2i) -> void:
	cells.erase(g)
	facing.erase(g)
	rebuild_annex()
	rebuild_porches()


# --------------------------------------------------------------------------
# 占好几格的功能建筑（现在只有学校：2×2 四格）
# --------------------------------------------------------------------------

## 一个 n×n 方块的格子，锚点取左上角（x、z 都最小那一格）
func block_cells(g: Vector2i, n: int = 2) -> Array:
	var out: Array = []
	for dx in n:
		for dz in n:
			out.append(g + Vector2i(dx, dz))
	return out


func is_annex(g: Vector2i) -> bool:
	return annex.has(g)


func annex_at(g: Vector2i) -> Vector2i:
	return annex.get(g, NO_GRID)


## 这一格当锚点、放一栋占 n×n 的建筑，行不行：方块里每一格都得空着。
func has_block_room(g: Vector2i, n: int = 2) -> bool:
	for c in block_cells(g, n):
		if not in_bounds(c) or not is_free(c):
			return false
	return true


func has_school_room(g: Vector2i) -> bool:
	return has_block_room(g, 2)


## 离 origin 最近的、能放下 n×n 的锚点。一格都找不着就回 NO_GRID。
func nearest_free_square(origin: Vector2i, n: int = 2) -> Vector2i:
	var best := NO_GRID
	var best_d := 1 << 30
	for gx in range(-HALF_W, HALF_W + 1):
		for gz in range(-HALF_H, HALF_H + 1):
			if gx + n - 1 > HALF_W or gz + n - 1 > HALF_H:
				continue
			var g := Vector2i(gx, gz)
			if not has_block_room(g, n):
				continue
			var d: int = absi(g.x - origin.x) + absi(g.y - origin.y)
			if d < best_d:
				best_d = d
				best = g
	return best


## 重算附属格：学校 2×2 的另外三格，以及三格公共建筑的主楼第二格 + 车位格。
## 跟棚子一样是"从哪一格是学校 / 哪一格是公共建筑、门朝哪边"推出来的，不单独存盘，
## 所以不会出现"存档里的操场和车位对不上"。
##
## 三格公共建筑的派生前置条件不满足（旁边被别的房子 / 装饰 / 湖占着，或出了纸边）
## 时**不派生** → 那栋楼退回单格旧外观，不报错、不丢数据（老存档自愈）。
func rebuild_annex() -> void:
	annex.clear()
	civic_l.clear()
	for g in cells:
		var gv: Vector2i = g
		var k := kind_at(gv)
		if k == "school":
			for c in block_cells(gv, 2):
				if c != gv:
					annex[c] = gv
			continue
		if not BuildingCatalog.is_civic_l(k):
			continue
		var d := facing_at(gv)
		var r := Vector2i(-d.y, d.x)
		var m: Vector2i = gv + r
		var p: Vector2i = gv + d
		if not in_bounds(m) or not in_bounds(p):
			continue
		if cells.has(m) or cells.has(p):
			continue
		if m == gv or p == gv or m == p:
			continue
		if decors.has(m) or decors.has(p):
			continue
		if annex.has(m) or annex.has(p):
			continue
		if touched_by_lake(m, 0.42) or touched_by_lake(p, 0.42):
			continue
		annex[m] = gv
		annex[p] = gv
		civic_l[gv] = {"d": d, "main": m, "lot": p}


## 这一格属于哪栋三格公共建筑（锚点自己 / 主楼第二格 / 车位格 → 锚点；不是就 NO_GRID）
func civic_l_of(g: Vector2i) -> Vector2i:
	if civic_l.has(g):
		return g
	if annex.has(g):
		return annex.get(g, NO_GRID)
	return NO_GRID


## 这一格在三格公共建筑里是哪一部分："anchor" / "main" / "lot" / ""（不属于）
func civic_part(g: Vector2i) -> String:
	if civic_l.has(g):
		return "anchor"
	for a in civic_l:
		var info: Dictionary = civic_l[a]
		if info["main"] == g:
			return "main"
		if info["lot"] == g:
			return "lot"
	return ""


## 这栋三格公共建筑占的三格（锚点 / 主楼第二格 / 车位格）；不是三格楼就返回 [g]
func civic_cells(g: Vector2i) -> Array:
	if civic_l.has(g):
		var info: Dictionary = civic_l[g]
		return [g, info["main"], info["lot"]]
	return [g]


## 以 a 为锚点、朝向 d 放一栋三格 L 楼行不行（放置阶段用：三格都得空着）
func has_civic_room(a: Vector2i, d: Vector2i) -> bool:
	var r := Vector2i(-d.y, d.x)
	for c in [a, a + r, a + d]:
		if not in_bounds(c) or not is_free(c):
			return false
	return true


## 已有一栋三格楼从 old_a 搬到 new_a 行不行（自己原来的三格不算占用）
func can_move_civic(old_a: Vector2i, new_a: Vector2i, d: Vector2i) -> bool:
	if not civic_l.has(old_a):
		return false
	var r := Vector2i(-d.y, d.x)
	var old_cells: Array = civic_cells(old_a)
	for c in [new_a, new_a + r, new_a + d]:
		if not in_bounds(c):
			return false
		if c in old_cells:
			continue
		if not is_free(c):
			return false
	return true


## 离 origin 最近的、该朝向下放得下的三格楼锚点；一格都找不着回 NO_GRID
func nearest_free_civic(origin: Vector2i, d: Vector2i) -> Vector2i:
	var best := NO_GRID
	var best_d := 1 << 30
	for gx in range(-HALF_W, HALF_W + 1):
		for gz in range(-HALF_H, HALF_H + 1):
			var g := Vector2i(gx, gz)
			if not has_civic_room(g, d):
				continue
			var dist: int = absi(g.x - origin.x) + absi(g.y - origin.y)
			if dist < best_d:
				best_d = dist
				best = g
	return best


func count() -> int:
	return cells.size()


## 居民户数 = **住人的楼层数**，不是建筑的栋数。
##
## 一开始这里是"一格住宅算一户"，于是出现一件很别扭的事：
## 一栋盖到五层的高楼，和一间只写了半页的平房，都算一户 ——
## 高层建筑在"人口"这件事上完全白盖了。用户原话：
## "高楼只算一户人家……几户人家是通过多少篇笔记来决定的"。
##
## 现在的口径：
##   · 住宅：**每层一户**（每加一条住人的心事，就多一户搬进来）；
##   · 功能建筑：一楼是店，二楼往上才是住家，所以算 layers − 1 户；
##   · 学校只有一层，不产住户。
## 于是"户数"实际上等于"写了几条住人的心事"，功能建筑的门槛也跟着这个数走。
func homes() -> int:
	var n := 0
	for g in cells:
		var l: int = int(cells[g]["layers"])
		if kind_at(g) == "home":
			n += l
		else:
			n += maxi(0, l - 1)
	return n


func total_floors() -> int:
	var n := 0
	for g in cells:
		n += int(cells[g]["layers"])
	return n


func newest_ts() -> int:
	var t := 0
	for g in cells:
		for n in cells[g]["notes"]:
			t = maxi(t, int(n.get("ts", 0)))
	return t


# --------------------------------------------------------------------------
# 体素可见性（融合的核心）
# --------------------------------------------------------------------------

## (g, layer) 这一层朝 (dx, dz) 方向的邻居是否把该面遮住了。
## 遮住 = 邻居存在、心情相同、且邻居在该层有实体。
func side_covered(g: Vector2i, layer: int, dx: int, dz: int) -> bool:
	if not cells.has(g):
		return false
	# 功能建筑（餐厅/邮局/医院…）永远独立成栋：
	# 招牌必须只属于这一家，合体之后长屋中间会冒出三块招牌。
	if kind_at(g) != "home":
		return false
	var nb := g + Vector2i(dx, dz)
	if not cells.has(nb):
		return false
	if kind_at(nb) != "home":
		return false
	if int(cells[nb]["mood"]) != int(cells[g]["mood"]):
		return false
	return int(cells[nb]["layers"]) > layer


## 这一格这一层真正的占地矩形（世界坐标 x/z）。
## 只有朝外的边向内缩 INSET；被同色邻居接住的那一侧贴到格子边界，
## 于是两栋房子之间没有缝、也没有双墙。
func rect_at(g: Vector2i, layer: int) -> Rect2:
	var c := world_pos(g)
	var h := CELL * 0.5
	var x0 := c.x - h
	var x1 := c.x + h
	var z0 := c.z - h
	var z1 := c.z + h
	if not side_covered(g, layer, -1, 0):
		x0 += INSET
	if not side_covered(g, layer, 1, 0):
		x1 -= INSET
	if not side_covered(g, layer, 0, -1):
		z0 += INSET
	if not side_covered(g, layer, 0, 1):
		z1 -= INSET
	return Rect2(Vector2(x0, z0), Vector2(x1 - x0, z1 - z0))


## 地面占地（用第一层算，给阴影、草木避让、悬停框用）
func foot_rect(g: Vector2i) -> Rect2:
	return rect_at(g, 0)


# --------------------------------------------------------------------------
# 顶部平台分组：同一高度的连续顶面才共用一片屋顶
# --------------------------------------------------------------------------

## 返回 [{ top:int, cells:Array[Vector2i], mood:int }]
## top 为该平台的层数（顶面高度 = top * FLOOR_H）。
## 同一连通块内若层数不同，会拆成多片屋顶（矮的部分有自己的屋顶）。
func top_planes() -> Array:
	var by_top := {}   # layers -> Array[Vector2i]
	for g in cells:
		var l: int = int(cells[g]["layers"])
		if not by_top.has(l):
			by_top[l] = []
		(by_top[l] as Array).append(g)

	var planes: Array = []
	for l in by_top:
		var group: Array = by_top[l]
		var seen := {}
		for g in group:
			if seen.has(g):
				continue
			# 在这个高度平面内做四邻接 BFS
			var comp: Array = []
			var queue: Array = [g]
			seen[g] = true
			while not queue.is_empty():
				var cur: Vector2i = queue.pop_back()
				comp.append(cur)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nb: Vector2i = cur + d
					if seen.has(nb):
						continue
					if cells.has(nb) and int(cells[nb]["layers"]) == l:
						seen[nb] = true
						queue.append(nb)
			planes.append({
				"top": l,
				"cells": comp,
				"mood": int(cells[comp[0]]["mood"]),
			})
	return planes


## 整块连通建筑（不限层数），用于统一挂门窗与做生长动画。
## 住宅按心情连通；功能建筑每格单独一块（每栋都有自己的招牌）。
## 返回 [{ kind:String, mood:int, cells:Array[Vector2i] }]
func build_blocks() -> Array:
	var seen := {}
	var blocks: Array = []
	for g in cells:
		if seen.has(g):
			continue
		var kind := kind_at(g)
		var mood: int = int(cells[g]["mood"])
		seen[g] = true

		if kind != "home":
			blocks.append({"kind": kind, "mood": mood, "cells": [g]})
			continue

		var comp: Array = []
		var queue: Array = [g]
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_back()
			comp.append(cur)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb: Vector2i = cur + d
				if seen.has(nb) or not cells.has(nb):
					continue
				if kind_at(nb) != "home":
					continue
				if int(cells[nb]["mood"]) != mood:
					continue
				seen[nb] = true
				queue.append(nb)
		blocks.append({"kind": "home", "mood": mood, "cells": comp})
	return blocks


## 空闲格子（给"推荐落位"用：优先贴已有城镇，避免孤零零）
func nearest_free(origin: Vector2i) -> Vector2i:
	if is_free(origin):
		return origin
	for r in range(1, maxi(HALF_W, HALF_H) * 2):
		for gx in range(-r, r + 1):
			for gz in range(-r, r + 1):
				if absi(gx) != r and absi(gz) != r:
					continue
				var g := origin + Vector2i(gx, gz)
				if is_free(g):
					return g
	return origin
