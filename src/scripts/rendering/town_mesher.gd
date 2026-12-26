# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name TownMesher
extends RefCounted

## 把 GridCity 的体素烧成建筑网格。
##
## 融合是怎么来的（关键设计）：
##   每个格子每一层有一块真实占地矩形（约格子的 90%），生成时对四个侧面做
##   **面剔除**——邻居心情相同且该层存在，这一面就根本不生成。
##   于是两栋相邻的同色房子之间没有墙、没有缝、没有双重描边，它们本来就是
##   同一个网格。这就是"连成一个大房子"。
##
##   缩进只发生在**朝外**的那一侧（见 GridCity.rect_at）。所以房子看起来
##   站得比格子小一圈、四边留出纸色，但合体时接缝照样严丝合缝。
##
## 屋顶按"顶部平台"分组：同一高度的连续顶面共用一片屋顶，所以
##   1×1 → 尖顶小屋；1×N / M×N → 一条连续长屋脊的大房子。
##
## 风格取向（吉卜力而非绘本）：
##   不用黑色墨线勾边。轮廓靠"暖主光 + 冷天光"的双色光照、地面接触阴影、
##   大面积色块的明度差来分层；细节密度靠木筋、瓦楞、窗台花箱、老虎窗、
##   外挂木楼梯、爬藤、晾衣杆撑起来。
##
## v0.4 新增的反塑料感三件套：
##   - 每格墙面明度微抖动（手绘上色不会一模一样）
##   - 竖向水彩晕染（着色器里的 AO + 噪声）
##   - 屋顶在 1×1 时随机转向，屋顶高度也微抖动（不再千屋一面）

const FLOOR_H := GridCity.FLOOR_H
const CELL := GridCity.CELL
const ROOF_OVER := 0.058
const PORCH_DECK_Y := 0.055            # 店面门前木台的高度（台面顶就在这里）
const PORCH_AWN_BACK := 1.00          # 布篷贴墙那一侧的高度
const PORCH_AWN_FRONT := 0.86         # 布篷外沿的高度（招牌就立在这一点上）
const SIGN_SCALE := 1.14              # 招牌整体放大倍数（中景要认得出）
const SIGN_BASE_Y := 0.572            # 牌底：牌心 0.70 往下 0.128（半个牌框）
const SIGN_LEAN := 0.34               # 立在棚顶的牌子朝街后仰的角度（弧度）

## 验收开关：--dormer 时强制每栋单格房都长老虎窗，方便凑近看形体
static var force_dormer := false
## 验收开关：--extras=balcony 之类，强制每户都长出这一件，方便对形体
static var force_extra := ""

# 吉卜力常用底色
const WOOD := Color("8d6a4b")
const WOOD_DARK := Color("6f5138")
const STONE := Color("bfb3a0")
const GLASS := Color("f0dda6")
const SOIL := Color("6b5b46")
const NO_CELL := Vector2i(-9999, -9999)
const WALL_LEAN := Color("ded1b6")     # 墙面往这个暖灰靠，避免和纸一个白
const FADED := Color("b6b0a2")         # 久无人住的房子往这个灰靠
## 积雪的白：不是纯白 —— 纯白在暖纸上像一块贴纸；带一点点蓝，才像雪。
const COLOR_SNOW := Color("f2f7fd")

## 会转的小风车用这个脚本（和装饰风车共用一套自转）
const DecorSpin := preload("res://scripts/rendering/decor_spin.gd")


# --------------------------------------------------------------------------
# 入口
# --------------------------------------------------------------------------

static func build(city: GridCity, parent: Node3D, state: TownState = null) -> Array:
	var blocks: Array = []
	for b in city.build_blocks():
		var kind: String = str(b.get("kind", BuildingCatalog.HOME))
		var mood: int = int(b["mood"])
		var cells: Array = b["cells"]
		# 墙和屋顶一律用玩家挑的那个心情色 ——
		# "我选了雾蓝色，盖出来的餐厅就该是雾蓝色"。
		# 功能建筑的行业身份交给招牌和门口小摊去说（见 _signboard / _add_shopfront），
		# 颜色不再替它说话。
		var pal: Dictionary = MoodPalette.get_colors(mood)

		var vit := 1.0
		if state != null:
			var sum := 0.0
			for g in cells:
				sum += state.vit_at(g)
			vit = sum / float(cells.size())

		var node := Node3D.new()
		node.name = "Block_%s_%d_%d" % [kind, mood, randi()]
		parent.add_child(node)

		# 学校占四格（主楼两格 + 操场两格），整块一起画才有"一个院子"的样子
		if kind == "school":
			_school(node, city, cells[0] as Vector2i, pal, vit)
			_add_ground_shadow(node, city, city.block_cells(cells[0] as Vector2i, 2))
			_merge_block(node)
			blocks.append({"node": node, "cells": cells, "mood": mood, "kind": kind})
			continue

		# 三格 L 形公共建筑（邮局 / 警察局 / 医院 / 消防局）：主楼两格一起画 + 车位格
		if BuildingCatalog.is_civic_l(kind) and city.civic_l.has(cells[0] as Vector2i):
			var ca: Vector2i = cells[0] as Vector2i
			_civic_l(node, city, ca, kind, pal, vit)
			_add_ground_shadow(node, city, city.civic_cells(ca))
			_merge_block(node)
			blocks.append({"node": node, "cells": cells, "mood": mood, "kind": kind})
			continue

		_build_shell(city, node, cells, mood, pal, vit)
		_build_roofs(city, node, cells, mood, pal, vit, kind)
		# 小隔间先定位置，再立面、再附加物 —— 立面要知道"这面墙被隔间占了"，
		# 否则隔间糊在墙上，墙里还开着一扇被它吞掉的窗
		var annex: Dictionary = _plan_annex(city, cells, kind)
		_add_facade(city, node, cells, mood, pal, vit, kind, annex)
		_extras(node, city, cells, pal, vit, kind, annex)
		if not BuildingCatalog.is_home(kind):
			_add_shopfront(node, city, cells, kind, pal, vit)
			for g in cells:
				_porch(node, city, g as Vector2i, kind, pal)
		# 捕鱼小屋：朝湖那一侧钉一个能站人的小木台
		if kind == "fishing":
			for g in cells:
				_fishing_deck(node, city, g as Vector2i)
		_add_ground_shadow(node, city, cells)
		_merge_block(node)

		blocks.append({"node": node, "cells": cells, "mood": mood, "kind": kind})
	return blocks


## 静态合批：一栋楼里成百上千个小 MeshInstance3D（一扇窗、一条木筋、一块花箱都是
## 单独的 draw call）按**材质 + 阴影设置**合进同一张 ArrayMesh。
##
## 一栋 70~290 份 → 十几份；顶点用变换矩阵直接烘进去（节点位置/朝向不再影响结果）。
## 只合"叶子、可见、没挂脚本、名字不以 SNOW_ 开头、没标 no_merge"的普通网格 ——
## 天气要开关的雪片、会自转的风车、学校要单独熄灯的窗光晕都原样留着。
static func _merge_block(root: Node3D) -> void:
	var buckets := {}
	var todo: Array = []
	for c in root.get_children():
		if c is Node3D:
			todo.append([c, (c as Node3D).transform])
	while not todo.is_empty():
		var it: Array = todo.pop_back()
		var n: Node3D = it[0]
		var pxf: Transform3D = it[1]
		var mi := n as MeshInstance3D
		if mi != null and mi.get_child_count() == 0:
			if mi.get_script() != null or mi.has_meta("no_merge") \
					or str(mi.name).begins_with("SNOW_") or not mi.visible \
					or mi.mesh == null or mi.material_override == null \
					or mi.transparency > 0.0:
				continue
			var m: Mesh = mi.mesh
			if not (m is ArrayMesh or m is PrimitiveMesh):
				continue
			var mat: Material = mi.material_override
			var key := "%d|%d" % [mat.get_instance_id(), int(mi.cast_shadow)]
			var b: Dictionary = buckets.get(key, {})
			if b.is_empty():
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				b = {"mat": mat, "cast": int(mi.cast_shadow), "st": st, "nodes": []}
				buckets[key] = b
			var st2: SurfaceTool = b["st"]
			if m is ArrayMesh:
				for si in m.get_surface_count():
					st2.append_from(m, si, pxf)
			else:
				st2.append_from(m, 0, pxf)
			(b["nodes"] as Array).append(mi)
			continue
		for c in n.get_children():
			if c is Node3D:
				todo.append([c, pxf * (c as Node3D).transform])
	for k in buckets.keys():
		var b2: Dictionary = buckets[k]
		var nodes: Array = b2["nodes"]
		if nodes.size() < 2:
			continue
		var mm: ArrayMesh = (b2["st"] as SurfaceTool).commit()
		if mm == null or mm.get_surface_count() == 0:
			continue
		var out := MeshInstance3D.new()
		out.name = "Merged"
		out.mesh = mm
		out.material_override = b2["mat"]
		out.cast_shadow = int(b2["cast"])
		root.add_child(out)
		for v in nodes:
			var vn: Node = v
			if vn.get_parent() != null:
				vn.get_parent().remove_child(vn)
			vn.free()


static func _wall_base(pal: Dictionary, vit: float) -> Color:
	var c: Color = (pal["light"] as Color).lerp(WALL_LEAN, 0.44)
	if vit < 0.995:
		c = c.lerp(FADED, (1.0 - vit) * 0.60)
	return c


static func _roof_base(pal: Dictionary, vit: float) -> Color:
	var c: Color = (pal["main"] as Color).lerp(pal["dark"] as Color, 0.42)
	c = c.lerp(Color("f2e9d8"), 0.04)
	if vit < 0.995:
		c = c.lerp(FADED.darkened(0.06), (1.0 - vit) * 0.55)
	return c


# --------------------------------------------------------------------------
# 壳体：逐体素做四面剔除，合成一张网格
# --------------------------------------------------------------------------

static func _build_shell(city: GridCity, node: Node3D, cells: Array, _mood: int,
		pal: Dictionary, vit: float) -> void:
	var wall_c: Color = _wall_base(pal, vit)
	var wall_lo: Color = wall_c.darkened(0.10)
	var top_c: Color = (pal["dark"] as Color).lerp(SOIL, 0.30)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rng := DeterministicRNG.new(DeterministicRNG.hash_text("shell_%d" % cells.size()))

	for g in cells:
		var gv: Vector2i = g
		var layers: int = int(city.cells[gv]["layers"])
		var jitter := rng.range_float(-0.022, 0.022)
		var wc: Color = Color(
			clampf(wall_c.r + jitter, 0.0, 1.0),
			clampf(wall_c.g + jitter, 0.0, 1.0),
			clampf(wall_c.b + jitter * 0.9, 0.0, 1.0))
		var wl: Color = wc.darkened(0.10)

		for layer in layers:
			var r: Rect2 = city.rect_at(gv, layer)
			var x0: float = r.position.x
			var x1: float = x0 + r.size.x
			var z0: float = r.position.y
			var z1: float = z0 + r.size.y
			var y0: float = float(layer) * FLOOR_H
			var y1: float = y0 + FLOOR_H

			# 四个侧面：被同色邻居遮住就不生成（这一步让相邻房子连成一体）
			if not city.side_covered(gv, layer, 0, -1):
				_quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0),
					Vector3(x1, y1, z0), Vector3(x0, y1, z0),
					Vector3(0, 0, -1), wc)
			if not city.side_covered(gv, layer, 0, 1):
				_quad(st, Vector3(x1, y0, z1), Vector3(x0, y0, z1),
					Vector3(x0, y1, z1), Vector3(x1, y1, z1),
					Vector3(0, 0, 1), wc)
			if not city.side_covered(gv, layer, -1, 0):
				_quad(st, Vector3(x0, y0, z1), Vector3(x0, y0, z0),
					Vector3(x0, y1, z0), Vector3(x0, y1, z1),
					Vector3(-1, 0, 0), wl)
			if not city.side_covered(gv, layer, 1, 0):
				_quad(st, Vector3(x1, y0, z0), Vector3(x1, y0, z1),
					Vector3(x1, y1, z1), Vector3(x1, y1, z0),
					Vector3(1, 0, 0), wl)

			# 勒脚：只给第一层的可见侧面加一圈深色基座带
			if layer == 0:
				var plinth: Color = wc.darkened(0.32)
				var ph := 0.10
				if not city.side_covered(gv, layer, 0, -1):
					_quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0),
						Vector3(x1, y0 + ph, z0), Vector3(x0, y0 + ph, z0),
						Vector3(0, 0, -1), plinth)
				if not city.side_covered(gv, layer, 0, 1):
					_quad(st, Vector3(x1, y0, z1), Vector3(x0, y0, z1),
						Vector3(x0, y0 + ph, z1), Vector3(x1, y0 + ph, z1),
						Vector3(0, 0, 1), plinth)
				if not city.side_covered(gv, layer, -1, 0):
					_quad(st, Vector3(x0, y0, z1), Vector3(x0, y0, z0),
						Vector3(x0, y0 + ph, z0), Vector3(x0, y0 + ph, z1),
						Vector3(-1, 0, 0), plinth)
				if not city.side_covered(gv, layer, 1, 0):
					_quad(st, Vector3(x1, y0, z0), Vector3(x1, y0, z1),
						Vector3(x1, y0 + ph, z1), Vector3(x1, y0 + ph, z0),
						Vector3(1, 0, 0), plinth)

			# 顶层顶面：屋顶盖住大部分，但留着不露内壁
			if layer == layers - 1:
				_quad(st, Vector3(x0, y1, z0), Vector3(x0, y1, z1),
					Vector3(x1, y1, z1), Vector3(x1, y1, z0),
					Vector3(0, 1, 0), top_c)

	var mi := MeshInstance3D.new()
	mi.name = "Shell"
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.surface_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.add_child(mi)


# --------------------------------------------------------------------------
# 屋顶：按顶部平台分组，1×1 单栋 / 长条连脊
# --------------------------------------------------------------------------

static func _build_roofs(city: GridCity, node: Node3D, cells: Array, mood: int,
		pal: Dictionary, vit: float, bkind: String = BuildingCatalog.HOME) -> void:
	var planes: Array = city.top_planes()
	for p in planes:
		var pcells: Array = p["cells"]
		# 只处理属于本 mood block 的格子
		var mine: Array = []
		for g in pcells:
			if cells.has(g):
				mine.append(g)
		if mine.is_empty():
			continue
		_roof_plane(node, city, mine, int(p["top"]), mood, pal, vit, bkind)


static func _roof_plane(node: Node3D, city: GridCity, cells: Array, top: int,
		mood: int, pal: Dictionary, vit: float,
		bkind: String = BuildingCatalog.HOME) -> void:
	# 用每格在顶层的真实占地求并集 → 屋顶正好压在墙体轮廓上，
	# 合体时是连续的一片瓦，分开时各自收边。
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for g in cells:
		var r: Rect2 = city.rect_at(g, maxi(top - 1, 0))
		min_x = minf(min_x, r.position.x)
		max_x = maxf(max_x, r.position.x + r.size.x)
		min_z = minf(min_z, r.position.y)
		max_z = maxf(max_z, r.position.y + r.size.y)

	var w: float = max_x - min_x
	var d: float = max_z - min_z
	var cxm: float = (min_x + max_x) * 0.5
	var czm: float = (min_z + max_z) * 0.5
	var y: float = float(top) * FLOOR_H

	var root := Node3D.new()
	root.name = "Roof"
	root.position = Vector3(cxm, y, czm)
	node.add_child(root)

	var main_c: Color = _roof_base(pal, vit)
	var light_c: Color = main_c.lerp(Color("f6ecd6"), 0.34)
	var dark_c: Color = main_c.darkened(0.18)

	var single: bool = w <= CELL * 1.02 and d <= CELL * 1.02
	var seed_g: Vector2i = cells[0]
	var rng := DeterministicRNG.new(DeterministicRNG.hash_text("roof_%d_%d_%d" % [
		seed_g.x, seed_g.y, int(city.cells[seed_g].get("seed", 0))]))

	var along_x: bool = w >= d
	if single and rng.next_float() < 0.45:
		along_x = not along_x

	var span: float = (w if along_x else d) + 2.0 * ROOF_OVER
	var depth: float = (d if along_x else w) + 2.0 * ROOF_OVER
	if "--roofdebug" in OS.get_cmdline_user_args():
		print("ROOFDBG n=%d w=%.2f d=%.2f single=%s along_x=%s span=%.2f depth=%.2f c=(%.2f,%.2f)" % [
			cells.size(), w, d, str(single), str(along_x), span, depth, cxm, czm])

	# 功能建筑一律坡顶：穹顶会把招牌挤没，而且一条街上五顶帽子太闹。
	# 只有天文台例外 —— 半球顶就是它的招牌，层数再多，顶上也还是这个球。
	var kind: int = _roof_kind(mood)
	if bkind == "observatory":
		kind = HouseGenerator.RoofType.DOME
	elif not BuildingCatalog.is_home(bkind):
		kind = HouseGenerator.RoofType.GABLE
	var h: float
	if single:
		h = _roof_height(kind, mood) * rng.range_float(0.90, 1.12)
	else:
		# 连体大房子：长屋脊，脊高按进深给，读作一整片大屋顶
		kind = HouseGenerator.RoofType.GABLE
		h = clampf(depth * 0.44, 0.34, 0.78)

	# 平顶/穹顶只出现在单格房（长宽相等），但仍按 along_x 摆正朝向
	var rx: float = span if along_x else depth
	var rz: float = depth if along_x else span
	if kind == HouseGenerator.RoofType.DOME and single:
		_build_dome(root, rx, rz, h, main_c, light_c, dark_c,
			bkind == "observatory", bkind == "observatory")
	elif kind == HouseGenerator.RoofType.FLAT and single:
		_build_flat(root, rx, rz, h, main_c, light_c, dark_c)
	else:
		_build_gable(root, span, depth, h, along_x, main_c, light_c, dark_c)
		# 老虎窗交给屋顶自己摆：只有屋顶知道坡面在哪、坡多陡
		_dormers(root, span, depth, h, along_x, single, pal, rng)
		# 烟囱长在**屋脊**上，并在脊上偏到一端。老虎窗永远开在坡面中段
		# （脊往檐口 36% 那一条），屋脊上碰不到它 —— 于是不会再有
		# "烟囱从小窗里穿出来、帽盖卡在窗台上"这种穿模。
		if rng.next_float() < 0.78:
			var off: float = clampf(span * 0.30, 0.14, 0.60)
			if rng.next_float() < 0.5:
				off = -off
			if along_x:
				_chimney(root, off, h - 0.03, 0.0, pal)
			else:
				_chimney(root, 0.0, h - 0.03, off, pal)


static func _roof_kind(mood: int) -> int:
	match mood:
		MoodPalette.Mood.LONGING:
			return HouseGenerator.RoofType.DOME
		MoodPalette.Mood.LONELINESS:
			return HouseGenerator.RoofType.FLAT
		_:
			return HouseGenerator.RoofType.GABLE


static func _roof_height(kind: int, mood: int) -> float:
	if kind == HouseGenerator.RoofType.FLAT:
		return 0.14
	if kind == HouseGenerator.RoofType.DOME:
		return CELL * 0.46
	match mood:
		MoodPalette.Mood.JOY:
			return 0.50
		MoodPalette.Mood.ANGER:
			return 0.56
		MoodPalette.Mood.SADNESS:
			return 0.40
	return 0.46


## 坡屋顶 = 两个斜面 + 逐片瓦 + 两端山墙 + 檐底板 + 椽头。
static func _build_gable(root: Node3D, span: float, depth: float, h: float, along_x: bool,
		main_c: Color, light_c: Color, dark_c: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hs: float = span * 0.5
	var hd: float = depth * 0.5
	var slope_len: float = sqrt(hd * hd + h * h)

	# 瓦片分格：沿脊按 TILE_S 排，沿坡按 TILE_T 排
	# 屋脊长度恒为 span（调用方已保证 span = 沿脊方向的长度、depth = 坡向的进深）。
	# 早先这里写成 "span if along_x else depth"，屋脊沿 Z 时把进深当成了脊长，
	# 结果长房子只盖到中间一段，两端光秃秃地露出墙顶 —— 就是"阁楼只建了半边"。
	var along_len: float = span
	if "--roofdebug" in OS.get_cmdline_user_args():
		print("GABLEDBG along_x=%s span=%.2f depth=%.2f along_len=%.2f" % [
			str(along_x), span, depth, along_len])
	var cols: int = maxi(3, int(round(along_len / 0.105)))
	var rows: int = maxi(2, int(round(slope_len / 0.135)))

	# 底衬：瓦是单面片，片与片之间一旦有缝，透过去就是白纸 —— 用户看到的
	# "屋顶镂空"就是这么来的。先垫一层暗色实心底板，缝里露出来的也是屋顶。
	for side in [-1.0, 1.0]:
		var nvy2: float = hd / slope_len
		var nd2: float = h / slope_len
		var off := Vector3(0, nvy2, side * nd2) * -0.016
		var e0: Vector3
		var e1: Vector3
		var r0: Vector3
		var r1: Vector3
		var nrm_u: Vector3
		if along_x:
			e0 = Vector3(-along_len * 0.5, 0, side * hd) + off
			e1 = Vector3(along_len * 0.5, 0, side * hd) + off
			r1 = Vector3(along_len * 0.5, h, 0) + off
			r0 = Vector3(-along_len * 0.5, h, 0) + off
			nrm_u = Vector3(0, nvy2, side * nd2)
		else:
			e0 = Vector3(side * hd, 0, -along_len * 0.5) + off
			e1 = Vector3(side * hd, 0, along_len * 0.5) + off
			r1 = Vector3(0, h, along_len * 0.5) + off
			r0 = Vector3(0, h, -along_len * 0.5) + off
			nrm_u = Vector3(side * nd2, nvy2, 0)
		_quad(st, e0, e1, r1, r0, nrm_u, dark_c.darkened(0.26))

	for side in [-1.0, 1.0]:
		for ci in cols:
			var s0: float = -along_len * 0.5 + along_len * float(ci) / float(cols)
			var s1: float = -along_len * 0.5 + along_len * float(ci + 1) / float(cols)
			for ri in rows:
				# 错缝：奇数行沿脊方向偏移半片，读作真正的瓦
				var t_off: float = 0.0
				if ri % 2 == 1:
					t_off = (s1 - s0) * 0.5
				var a0: float = clampf(s0 + t_off, -along_len * 0.5, along_len * 0.5)
				var a1: float = clampf(s1 + t_off, -along_len * 0.5, along_len * 0.5)
				if a1 - a0 < 0.001:
					continue

				var t0: float = float(ri) / float(rows)
				var t1: float = float(ri + 1) / float(rows)

				# 坡面参数化：t=0 檐口，t=1 屋脊
				var y0: float = h * t0
				var y1: float = h * t1
				var d0: float = side * hd * (1.0 - t0)
				var d1: float = side * hd * (1.0 - t1)

				var nvy: float = hd / slope_len
				var nd: float = h / slope_len
				var col := _tile_color(main_c, light_c, ci, ri, side)

				if along_x:
					var p00 := Vector3(a0, y0, d0)
					var p01 := Vector3(a1, y0, d0)
					var p11 := Vector3(a1, y1, d1)
					var p10 := Vector3(a0, y1, d1)
					_quad(st, p00, p01, p11, p10, Vector3(0, nvy, side * nd), col)
				else:
					var q00 := Vector3(d0, y0, a0)
					var q01 := Vector3(d0, y0, a1)
					var q11 := Vector3(d1, y1, a1)
					var q10 := Vector3(d1, y1, a0)
					_quad(st, q00, q01, q11, q10, Vector3(side * nd, nvy, 0), col)

	# 两端山墙三角（用墙面色收口，避免透视看到屋顶内壁）
	# 山墙必须坐落在**屋脊两端**：沿脊方向偏移 ±span/2，横向展开 ±depth/2。
	if along_x:
		_tri(st, Vector3(hs, 0, -hd), Vector3(hs, 0, hd), Vector3(hs, h, 0),
			Vector3(1, 0, 0), dark_c)
		_tri(st, Vector3(-hs, 0, hd), Vector3(-hs, 0, -hd), Vector3(-hs, h, 0),
			Vector3(-1, 0, 0), dark_c)
	else:
		_tri(st, Vector3(-hd, 0, hs), Vector3(hd, 0, hs), Vector3(0, h, hs),
			Vector3(0, 0, 1), dark_c)
		_tri(st, Vector3(hd, 0, -hs), Vector3(-hd, 0, -hs), Vector3(0, h, -hs),
			Vector3(0, 0, -1), dark_c)

	# 屋脊瓦 + 两端脊头
	if along_x:
		_quad_box(st, Vector3(0, h, 0), Vector3(span, 0.05, 0.085), light_c)
		_quad_box(st, Vector3(-hs + 0.03, h - 0.01, 0), Vector3(0.09, 0.10, 0.13), light_c)
		_quad_box(st, Vector3(hs - 0.03, h - 0.01, 0), Vector3(0.09, 0.10, 0.13), light_c)
	else:
		_quad_box(st, Vector3(0, h, 0), Vector3(0.085, 0.05, span), light_c)
		_quad_box(st, Vector3(0, h - 0.01, -hs + 0.03), Vector3(0.13, 0.10, 0.09), light_c)
		_quad_box(st, Vector3(0, h - 0.01, hs - 0.03), Vector3(0.13, 0.10, 0.09), light_c)

	var mi := MeshInstance3D.new()
	mi.name = "RoofPlanes"
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.surface_material()
	root.add_child(mi)
	if "--roofdebug" in OS.get_cmdline_user_args():
		var bb: AABB = mi.mesh.get_aabb()
		print("ROOFAABB along_x=%s span=%.2f depth=%.2f aabb=(%.2f,%.2f,%.2f)" % [
			str(along_x), span, depth, bb.size.x, bb.size.y, bb.size.z])

	# 檐底板：屋面是单面片，没有它从俯视看会从出檐下沿直接看到天空。
	# 顺带成为吉卜力那种"屋檐下有一片沉下去的暗部"。
	var soffit := BoxMesh.new()
	if along_x:
		soffit.size = Vector3(span - 0.02, 0.05, depth - 0.02)
	else:
		soffit.size = Vector3(depth - 0.02, 0.05, span - 0.02)
	var si := MeshInstance3D.new()
	si.mesh = soffit
	si.position = Vector3(0, -0.028, 0)
	si.material_override = GhibliStyle.flat(dark_c.darkened(0.34))
	root.add_child(si)

	# 檐板 + 椽头：一圈薄板压出"屋檐"的厚度，下面一排小方头读作椽子
	_eave_boards(root, span, depth, along_x, dark_c)

	# 积雪：两侧坡面各压一整片白（只在雪天显示，由 Weather.apply_snow 开关）。
	#
	# 为什么不直接把瓦染白：屋面是"顶点色 + 水彩着色"的一次性合并网格，
	# 改色要重建整栋房子；这里单独一张片，切换天气只是 visible = true/false，
	# 一帧就完事，安卓上也不掉帧。
	# 檐口留 3% 不盖：底下那条深色檐板露一线，雪才"压在屋顶上"，
	# 不是"屋顶刷成了白色"。
	var snst := SurfaceTool.new()
	snst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var nvy: float = hd / slope_len
		var nd: float = h / slope_len
		var nrm_u: Vector3 = Vector3(0, nvy, side * nd) if along_x \
			else Vector3(side * nd, nvy, 0)
		var off: Vector3 = nrm_u * 0.024
		var t0 := 0.030
		var y0: float = h * t0
		var d0: float = side * hd * (1.0 - t0)
		if along_x:
			_quad(snst, Vector3(-along_len * 0.5, y0, d0) + off,
				Vector3(along_len * 0.5, y0, d0) + off,
				Vector3(along_len * 0.5, h, 0) + off,
				Vector3(-along_len * 0.5, h, 0) + off, nrm_u, COLOR_SNOW)
		else:
			_quad(snst, Vector3(d0, y0, -along_len * 0.5) + off,
				Vector3(d0, y0, along_len * 0.5) + off,
				Vector3(0, h, along_len * 0.5) + off,
				Vector3(0, h, -along_len * 0.5) + off, nrm_u, COLOR_SNOW)
	var snow_mi := MeshInstance3D.new()
	snow_mi.name = "SNOW_roof"
	snow_mi.mesh = snst.commit()
	snow_mi.material_override = GhibliStyle.flat(COLOR_SNOW)
	snow_mi.visible = false
	snow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(snow_mi)


## 单片瓦的颜色：在深/主/浅之间做确定性的微小抖动，读作手绘上色的不均。
static func _tile_color(main_c: Color, light_c: Color, ci: int, ri: int, side: float) -> Color:
	var hsh: int = absi((ci * 73856093) ^ (ri * 19349663) ^ int(side * 83492791)) % 1000
	var t: float = float(hsh) / 1000.0
	# 主纹理是"一行行瓦"（沿坡向的横缝），竖缝只是很弱的错缝
	var base: Color = main_c
	if ci % 2 == 0:
		base = base.lightened(0.018)
	if ri % 2 == 0:
		base = base.lerp(light_c, 0.16 + 0.04 * t)
	else:
		base = base.darkened(0.115 + 0.03 * t)
	return base


static func _eave_boards(root: Node3D, span: float, depth: float, along_x: bool,
		dark_c: Color) -> void:
	var th := 0.07
	var board := BoxMesh.new()
	# 檐板沿屋脊方向铺开、贴在 ±depth/2 的檐口上（span=脊长、depth=进深）
	if along_x:
		board.size = Vector3(span, th, 0.055)
	else:
		board.size = Vector3(0.055, th, span)
	var mat := GhibliStyle.flat(dark_c.darkened(0.12))

	# 两条檐口上的积雪（雪天才显示）。檐口是整栋房子最先"白"的地方 ——
	# 雪压在出檐上、挂出去一点点，这个形比"屋顶变白"更像下过雪。
	var snow_h := Node3D.new()
	snow_h.name = "SNOW_eave"
	snow_h.visible = false
	root.add_child(snow_h)

	for s in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = board
		mi.material_override = mat
		if along_x:
			mi.position = Vector3(0, -th * 0.5, s * depth * 0.5)
		else:
			mi.position = Vector3(s * depth * 0.5, -th * 0.5, 0)
		root.add_child(mi)
		# 檐板顶上的雪条：比檐板宽 2cm、往外多伸 1cm，读作"雪挂住了"
		var cap := BoxMesh.new()
		if along_x:
			cap.size = Vector3(span + 0.02, 0.035, 0.075)
		else:
			cap.size = Vector3(0.075, 0.035, span + 0.02)
		var cm := MeshInstance3D.new()
		cm.mesh = cap
		cm.material_override = GhibliStyle.flat(COLOR_SNOW)
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if along_x:
			cm.position = Vector3(0, 0.014, s * (depth * 0.5 + 0.008))
		else:
			cm.position = Vector3(s * (depth * 0.5 + 0.008), 0.014, 0)
		snow_h.add_child(cm)

	# 椽头：檐下每隔一段一个小方头，吉卜力的屋檐几乎都有
	var rafter := BoxMesh.new()
	rafter.size = Vector3(0.05, 0.035, 0.05)
	var rmat := GhibliStyle.flat(dark_c.darkened(0.30))
	var length: float = span
	var count := maxi(2, int(round(length / 0.34)))
	for s in [-1.0, 1.0]:
		for i in count:
			var t: float = (float(i) + 0.5) / float(count) - 0.5
			var mi := MeshInstance3D.new()
			mi.mesh = rafter
			mi.material_override = rmat
			if along_x:
				mi.position = Vector3(t * span * 0.92, -th - 0.014, s * (depth * 0.5 - 0.02))
			else:
				mi.position = Vector3(s * (depth * 0.5 - 0.02), -th - 0.014, t * span * 0.92)
			root.add_child(mi)


static func _build_flat(root: Node3D, w: float, d: float, h: float, _main_c: Color,
		light_c: Color, dark_c: Color) -> void:
	# 平顶：厚板 + 女儿墙压顶
	var slab := BoxMesh.new()
	slab.size = Vector3(w, h, d)
	var mi := MeshInstance3D.new()
	mi.mesh = slab
	mi.position = Vector3(0, h * 0.5, 0)
	# BoxMesh 没有顶点色，用 surface_material() 会被冲成纯白 → 用固定色的屋面料
	mi.material_override = GhibliStyle.roof_material(dark_c.lerp(Color("6b6357"), 0.45))
	root.add_child(mi)

	var hs: float = w * 0.5 - 0.035
	var hd: float = d * 0.5 - 0.035
	_box(root, Vector3(0, h + 0.03, -hd), Vector3(w, 0.06, 0.07), light_c)
	_box(root, Vector3(0, h + 0.03, hd), Vector3(w, 0.06, 0.07), light_c)
	_box(root, Vector3(-hs, h + 0.03, 0), Vector3(0.07, 0.06, d), light_c)
	_box(root, Vector3(hs, h + 0.03, 0), Vector3(0.07, 0.06, d), light_c)
	# 平顶的积雪：女儿墙里侧铺一层薄白（雪天显示）
	var snf := _box(root, Vector3(0, h + 0.038, 0),
		Vector3(w - 0.09, 0.035, d - 0.09), COLOR_SNOW, false)
	snf.name = "SNOW_flat"
	snf.visible = false
	# 屋顶上放两个小陶盆，平顶才有人住的样子
	for s in [-1.0, 1.0]:
		var pot := CylinderMesh.new()
		pot.top_radius = 0.052
		pot.bottom_radius = 0.038
		pot.height = 0.075
		var pi := MeshInstance3D.new()
		pi.mesh = pot
		pi.position = Vector3(s * w * 0.22, h + 0.075, d * 0.24)
		pi.material_override = GhibliStyle.flat(dark_c)
		root.add_child(pi)


## 铜绿穹顶：鼓座 + 半球 + 顶珠。
## 两条教训：① 半径必须吃满占地，否则四周留一圈平顶，像蛋糕上扣了个冰淇淋球；
## ② SphereMesh 没有顶点色，用它配 surface_material() 会渲染成纯白 —— 所以自己车半球。
static func _build_dome(root: Node3D, w: float, d: float, h: float, main_c: Color,
		light_c: Color, dark_c: Color, mood_tint := false, with_scope := false) -> void:
	var r: float = (minf(w, d) * 0.50 - ROOF_OVER * 0.66) * 0.96
	var lift := 0.045                       # 檐板厚度：鼓座往上一抬，墙顶就被封住了
	var drum_h: float = clampf(r * 0.34, 0.10, 0.17)
	var dome_h: float = maxf(h * 0.72, r * 0.62)
	# 铜绿是"城里的老天文台"那种绿；天文台自己那一颗跟着楼的心情色走
	# （用户："半球形屋顶可以随着心情色彩"）。
	var copper := Color("6f9d92")
	var copper_l := Color("8fbdae")
	if mood_tint:
		copper = (main_c as Color).lerp(Color("5c6a7c"), 0.34)
		copper_l = copper.lerp(Color(1, 1, 1), 0.24)

	# 顶层檐板：先在整个墙顶上铺一块石头檐口，把墙顶封住。
	# 少了这块，收进去的鼓座下面会露出一圈深色空腔（能看见屋面内壁）。
	var wall_half: float = minf(w, d) * 0.50 - ROOF_OVER
	var cornice := CylinderMesh.new()
	cornice.top_radius = wall_half
	cornice.bottom_radius = wall_half
	cornice.height = 0.045
	cornice.radial_segments = 28
	var coi := MeshInstance3D.new()
	coi.mesh = cornice
	coi.position = Vector3(0, 0.022, 0)
	coi.material_override = GhibliStyle.flat(Color("c3b79f"))
	root.add_child(coi)

	# 鼓座
	var drum := CylinderMesh.new()
	drum.top_radius = r * 0.99
	drum.bottom_radius = r * 1.0
	drum.height = drum_h
	drum.radial_segments = 24
	drum.rings = 1
	var di := MeshInstance3D.new()
	di.mesh = drum
	di.position = Vector3(0, lift + drum_h * 0.5, 0)
	di.material_override = GhibliStyle.flat(light_c.darkened(0.05))
	root.add_child(di)

	# 檐口：比鼓座略宽一圈，给顶一个"帽子边"
	var eave := CylinderMesh.new()
	eave.top_radius = r * 1.0
	eave.bottom_radius = r * 1.035
	eave.height = 0.058
	eave.radial_segments = 24
	var ei := MeshInstance3D.new()
	ei.mesh = eave
	ei.position = Vector3(0, lift + drum_h - 0.012, 0)
	ei.material_override = GhibliStyle.flat(dark_c)
	root.add_child(ei)

	# 穹顶本体：车一个顶点色半球，横向分瓦、纵向压暗，铜皮才有"片"的感觉
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 28
	var rings := 9
	var _top_hole_r := 0.0
	for ri in rings:
		var a0: float = (float(ri) / float(rings)) * 1.48
		var a1: float = (float(ri + 1) / float(rings)) * 1.48
		var rr0: float = r * cos(a0)
		var rr1: float = r * cos(a1)
		var y0: float = lift + drum_h + dome_h * sin(a0)
		var y1: float = lift + drum_h + dome_h * sin(a1)
		if ri == rings - 1:
			_top_hole_r = rr1
		var floor_c: Color = copper_l.lerp(copper, float(ri) / float(rings))
		var band: Color = floor_c if ri % 2 == 0 else floor_c.darkened(0.06)
		for s in seg:
			var th0: float = TAU * float(s) / float(seg)
			var th1: float = TAU * float(s + 1) / float(seg)
			# 每片的明暗按扇区错开，读作一块块铜瓦（别太大，否则像沙滩球）
			var tile: float = 1.0 + (0.020 if (s + ri) % 2 == 0 else -0.020)
			var cc: Color = Color(band.r * tile, band.g * tile, band.b * tile)
			var p00 := Vector3(cos(th0) * rr0, y0, sin(th0) * rr0)
			var p01 := Vector3(cos(th1) * rr0, y0, sin(th1) * rr0)
			var p11 := Vector3(cos(th1) * rr1, y1, sin(th1) * rr1)
			var p10 := Vector3(cos(th0) * rr1, y1, sin(th0) * rr1)
			_v(st, p00, _dome_normal(p00, r, dome_h, lift + drum_h), cc)
			_v(st, p01, _dome_normal(p01, r, dome_h, lift + drum_h), cc)
			_v(st, p11, _dome_normal(p11, r, dome_h, lift + drum_h), cc)
			_v(st, p00, _dome_normal(p00, r, dome_h, lift + drum_h), cc)
			_v(st, p11, _dome_normal(p11, r, dome_h, lift + drum_h), cc)
			_v(st, p10, _dome_normal(p10, r, dome_h, lift + drum_h), cc)
	var dmi := MeshInstance3D.new()
	dmi.mesh = st.commit()
	dmi.material_override = GhibliStyle.vcolor_material()
	root.add_child(dmi)

	# 顶珠：一颗小铜球，正好盖住顶上那个小洞（别做大，做大了像保温杯盖）
	var rod := CylinderMesh.new()
	rod.top_radius = 0.014
	rod.bottom_radius = 0.018
	rod.height = 0.06
	var ri_obj := MeshInstance3D.new()
	ri_obj.mesh = rod
	ri_obj.position = Vector3(0, lift + drum_h + dome_h + 0.020, 0)
	ri_obj.material_override = GhibliStyle.flat(copper.darkened(0.25))
	root.add_child(ri_obj)

	var cap := SphereMesh.new()
	cap.radius = maxf(_top_hole_r * 1.55, 0.034)
	cap.height = cap.radius * 1.9
	var ci := MeshInstance3D.new()
	ci.mesh = cap
	ci.position = Vector3(0, lift + drum_h + dome_h + 0.042, 0)
	ci.material_override = GhibliStyle.flat(copper.darkened(0.18))
	root.add_child(ci)

	# 望远镜：从穹顶正面顶上伸出来，斜斜指着天。
	# 天文台没有它就不像天文台 —— 一颗铜球只能读成"洋葱头"。
	if with_scope:
		_telescope(root, lift + drum_h, dome_h, r, copper, dark_c)


## 从穹顶里伸出来的那根望远镜。轴朝"上 + 朝镜头"，看的人一眼就知道这是干什么的。
static func _telescope(root: Node3D, base_y: float, dome_h: float, r: float,
		tube_c: Color, dark_c: Color) -> void:
	var dir := Vector3(0.22, sin(0.72), -cos(0.72)).normalized()
	var pivot := Vector3(0, base_y + dome_h * 0.46, 0)
	var q := Quaternion(Vector3.UP, dir)

	# 轴承：一颗小球坐在穹顶面上，管子从这里转出去
	var ball := SphereMesh.new()
	ball.radius = r * 0.26
	ball.height = ball.radius * 2.0
	var bi := MeshInstance3D.new()
	bi.mesh = ball
	bi.position = pivot
	bi.material_override = GhibliStyle.flat(dark_c)
	root.add_child(bi)

	# 镜筒：两节（粗的镜身 + 细一点的遮光罩），中间一道箍
	var tube := CylinderMesh.new()
	tube.top_radius = r * 0.20
	tube.bottom_radius = r * 0.24
	tube.height = 0.50
	tube.radial_segments = 14
	var ti := MeshInstance3D.new()
	ti.mesh = tube
	ti.transform = Transform3D(Basis(q), pivot + dir * 0.28)
	ti.material_override = GhibliStyle.flat(tube_c.darkened(0.10))
	root.add_child(ti)

	var hood := CylinderMesh.new()
	hood.top_radius = r * 0.26
	hood.bottom_radius = r * 0.21
	hood.height = 0.16
	hood.radial_segments = 14
	var hi := MeshInstance3D.new()
	hi.mesh = hood
	hi.transform = Transform3D(Basis(q), pivot + dir * 0.60)
	hi.material_override = GhibliStyle.flat(dark_c)
	root.add_child(hi)

	# 镜口：一片深色的"玻璃"，远看是一个洞
	var lens := CylinderMesh.new()
	lens.top_radius = r * 0.22
	lens.bottom_radius = r * 0.22
	lens.height = 0.012
	lens.radial_segments = 14
	var li := MeshInstance3D.new()
	li.mesh = lens
	li.transform = Transform3D(Basis(q), pivot + dir * 0.68)
	li.material_override = GhibliStyle.flat(Color("2a3140"))
	root.add_child(li)

	# 目镜：另一端一小截，专业感全在这一截上
	var eye := CylinderMesh.new()
	eye.top_radius = r * 0.10
	eye.bottom_radius = r * 0.13
	eye.height = 0.10
	eye.radial_segments = 12
	var ei := MeshInstance3D.new()
	ei.mesh = eye
	ei.transform = Transform3D(Basis(q), pivot - dir * 0.10)
	ei.material_override = GhibliStyle.flat(tube_c.darkened(0.22))
	root.add_child(ei)


static func _dome_normal(p: Vector3, r: float, hh: float, eq: float) -> Vector3:
	# 椭球的法线 ∝ (x/r², y/h², z/r²)；eq 是穹顶赤道面（鼓座顶）的高度
	var n := Vector3(p.x / (r * r), (p.y - eq) / (hh * hh), p.z / (r * r))
	if n.length() < 0.0001:
		return Vector3.UP
	return n.normalized()


# --------------------------------------------------------------------------
# 立面：门、窗、木筋、花箱、烟囱、老虎窗、外挂楼梯、爬藤、晾衣杆
# --------------------------------------------------------------------------

static func _add_facade(city: GridCity, node: Node3D, cells: Array, mood: int,
		pal: Dictionary, vit: float, kind: String = BuildingCatalog.HOME,
		annex: Dictionary = {}) -> void:
	# 门面：由玩家给每格定的朝向决定（默认朝 -Z，也就是朝镜头这一面）。
	# 连体长屋里只开一扇门 —— 取最靠前的那一格。
	var df: Dictionary = _door_face(city, cells)
	var front_g: Vector2i = df["g"]
	var door_nrm: Vector3 = df["nrm"]

	var seedv: int = int(city.cells[front_g].get("seed", 0))
	var rng := DeterministicRNG.new(DeterministicRNG.hash_text("facade_%s_%d_%d_%d"
		% [kind, mood, cells.size(), seedv]))
	var lit := vit > 0.52
	var door_done := false

	for g in cells:
		var gv: Vector2i = g
		var layers: int = int(city.cells[gv]["layers"])

		for layer in layers:
			var r: Rect2 = city.rect_at(gv, layer)
			var sides := _exposed(city, gv, layer)
			# 这一层每一面开了哪些窗（门也算一个"坑"）：木筋拿它决定斜撑放不放。
			# 键是法线，值是窗心的 u 列表。
			var wins := {}

			for nrm in sides:
				# 这一面正贴着墙边小隔间：不再开窗。窗本来会被小屋整个吞掉，
				# 只在檐口下露出半条亮缝，看着像墙破了个洞。
				var annex_side: bool = not annex.is_empty() \
					and gv == (annex["g"] as Vector2i) \
					and int(annex["layer"]) == layer and nrm == (annex["nrm"] as Vector3)
				# 一整块连体房只开一扇门（门面最前那一格），其余都是窗。
				# 否则合并出来的长屋会变成一排黑洞洞的车库门。
				if layer == 0 and gv == front_g and nrm == door_nrm and not door_done:
					_door(node, r, layer, nrm, pal, rng, lit,
						_neighbor_free(city, gv, nrm), BuildingCatalog.is_home(kind))
					door_done = true
					var dw: Array = wins.get(nrm, [])
					dw.append(0.0)
					wins[nrm] = dw
					if not BuildingCatalog.is_home(kind):
						_signboard(node, r, layer, nrm, kind, _porch_anchor(city, gv))
				elif rng.next_float() < 0.88 and not annex_side:
					# 宽墙面上有一小半机会开两扇并排的窗 —— 大房子和小房子
					# 的差别，常常就在"这一面墙开了几扇窗"上
					var fw: float = _face_width(r, nrm)
					var wu: Array = wins.get(nrm, [])
					if fw > 0.80 and layer >= 0 and rng.next_float() < 0.40:
						wu.append(_window(node, r, layer, nrm, pal, rng, lit, -0.21))
						wu.append(_window(node, r, layer, nrm, pal, rng, lit, 0.21))
					else:
						wu.append(_window(node, r, layer, nrm, pal, rng, lit))
					wins[nrm] = wu

			_timber(node, r, layer, sides, rng, wins)

			# 出窗：凸出来一小块，墙上就有进退了
			if layer <= 1 and rng.next_float() < 0.16:
				var bay_sides: Array = []
				for s in sides:
					if annex.is_empty() or s != (annex["nrm"] as Vector3) \
							or int(annex["layer"]) != layer:
						bay_sides.append(s)
				if not bay_sides.is_empty():
					_bay(node, r, layer, bay_sides[rng.range_int(0, bay_sides.size())],
						pal, lit)

		# 爬藤：从墙角爬上去
		if rng.next_float() < 0.42:
			var ex2 := _exposed(city, gv, 0)
			if not ex2.is_empty():
				_vine(node, city.rect_at(gv, 0), 0, ex2[rng.range_int(0, ex2.size())],
					layers, rng)

		# 烟囱挪到 _roof_plane 里长：只有屋顶知道屋脊在哪一撇、坡有多陡、
		# 老虎窗摆在哪一段。以前按"格子中心往前挪 18%"摆，正撞上 -Z 坡上的
		# 老虎窗 —— 烟囱从窗格里穿出来，帽盖悬在窗台上。#见 _roof_plane

	# ---- 以下整块只加一次，避免合并出来的长屋变成一排楼梯/一排晾衣杆 ----

	# 外挂木楼梯：优先挂在侧脸（正脸留给门和窗），且外侧没有邻居挡着
	var stair_g := NO_CELL
	var stair_nrm := Vector3.ZERO
	for g in cells:
		var gv: Vector2i = g
		if int(city.cells[gv]["layers"]) < 2:
			continue
		var fallback := Vector3.ZERO
		for nrm in _exposed(city, gv, 0):
			if not _neighbor_free(city, gv, nrm):
				continue
			if absf(nrm.x) > 0.5:
				stair_nrm = nrm
				break
			fallback = nrm
		if stair_nrm == Vector3.ZERO:
			stair_nrm = fallback
		if stair_nrm != Vector3.ZERO:
			stair_g = gv
			break
	if stair_g != NO_CELL and rng.next_float() < 0.66:
		_stairs(node, city.rect_at(stair_g, 0), 0, stair_nrm, rng)

	# 晾衣杆：一个院子里拉一根就够
	if rng.next_float() < 0.30:
		for g in cells:
			var gv: Vector2i = g
			var free: Array = []
			for n in _exposed(city, gv, 0):
				if _neighbor_free(city, gv, n):
					free.append(n)
			if not free.is_empty():
				_clothesline(node, city.rect_at(gv, 0), 0,
					free[rng.range_int(0, free.size())], rng)
				break

	# 老虎窗：由 _dormers() 在屋顶局部坐标里摆，这里不再管


# --------------------------------------------------------------------------
# 每户人家的小东西：阳台 / 花丛 / 落水管 / 小旗 / 小风车 / 墙边小隔间
#
# 目的不是"加细节"，是让一条街上的房子**不要长成同一栋**：
# 一排房子看过去，左边那栋二楼有个木阳台，中间那栋窗下种了一排花，
# 右边那栋墙根一根白铁水管通到屋顶 —— 这样每一户才像一个"人家"。
#
# 全部按这栋房子自己的种子决定，所以写心事重建、改心情换色之后，
# 阳台还在原来的位置。否则每次重建房子都会换一副面孔。
# --------------------------------------------------------------------------

static func _extras(node: Node3D, city: GridCity, cells: Array, pal: Dictionary,
		vit: float, kind: String, annex: Dictionary = {}) -> void:
	# 功能建筑的立面归招牌管，这里只打扮住宅
	if not BuildingCatalog.is_home(kind):
		return

	var anchor: Vector2i = cells[0]
	for g in cells:
		var gv: Vector2i = g
		if gv.y < anchor.y or (gv.y == anchor.y and gv.x < anchor.x):
			anchor = gv
	var seedv: int = int(city.cells[anchor].get("seed", 0))
	var rng := DeterministicRNG.new(DeterministicRNG.hash_text(
		"extras_%d_%d_%d_%d" % [anchor.x, anchor.y, cells.size(), seedv]))

	# 所有"朝外、外面没有紧贴的房子"的墙面，都可以挂东西
	var faces: Array = []
	for g in cells:
		var gv: Vector2i = g
		var layers: int = int(city.cells[gv]["layers"])
		for layer in layers:
			for nrm in _exposed(city, gv, layer):
				if _neighbor_free(city, gv, nrm):
					faces.append([gv, layer, nrm])
	if faces.is_empty():
		return

	var wall: Color = _wall_base(pal, vit)
	var got: Array = []

	# 1) 墙边小隔间：一间只有半层高的小屋贴着墙长出来
	#    位置由 _plan_annex 先定好（立面那边要拿它避窗），这里只负责画
	if not annex.is_empty():
		_annex(node, city, annex["g"] as Vector2i, annex["nrm"] as Vector3,
			int(annex["layer"]), pal, wall, rng)
		got.append("annex")

	# 2) 阳台：只在二层以上。木头平台 + 栏杆 + 一盆花
	#    二楼有阳台的房子，从街上看过去立刻就和邻居不一样了
	if rng.next_float() < 0.34 or force_extra == "balcony":
		var bals: Array = []
		for f in faces:
			if int(f[1]) >= 1:
				bals.append(f)
		if not bals.is_empty():
			var bf: Array = bals[rng.range_int(0, bals.size())]
			_balcony(node, city.rect_at(bf[0], int(bf[1])), int(bf[1]), bf[2],
				pal, rng)
			got.append("balcony")

	# 3) 墙根花丛：贴着墙根的一长条土，几丛花
	if rng.next_float() < 0.52 or force_extra == "flowers":
		var gf: Array = faces[rng.range_int(0, faces.size())]
		_flowerbed(node, city.rect_at(gf[0], 0), gf[2], rng)
		got.append("flowers")

	# 4) 落水管：从屋檐一直通到地面，墙根一个小弯头
	if rng.next_float() < 0.42 or force_extra == "pipe":
		var df: Array = faces[rng.range_int(0, faces.size())]
		_drainpipe(node, city.rect_at(df[0], 0), int(city.cells[df[0]]["layers"]),
			df[2], wall, rng)
		got.append("pipe")

	# 5) 小旗子：斜插在墙头的短杆 + 一面三角小旗
	if rng.next_float() < 0.26 or force_extra == "flag":
		var pf: Array = []
		for f in faces:
			if int(f[1]) == int(city.cells[f[0]]["layers"]) - 1:
				pf.append(f)
		if not pf.is_empty():
			var pp: Array = pf[rng.range_int(0, pf.size())]
			_pennant(node, city.rect_at(pp[0], int(pp[1])), int(pp[1]), pp[2], rng)
			got.append("flag")

	# 6) 小风车：墙根插一根木棍，顶上四片纸风车，会转
	if rng.next_float() < 0.24 or force_extra == "pinwheel":
		var wf: Array = faces[rng.range_int(0, faces.size())]
		_pinwheel(node, city.rect_at(wf[0], 0), wf[2], rng)
		got.append("pinwheel")

	if "--housedebug" in OS.get_cmdline_user_args():
		print("HOUSE %s layers=%d extras=%s" % [str(anchor),
			int(city.cells[anchor]["layers"]), ",".join(PackedStringArray(got))])


## 墙边小隔间的落点：一层挑一面的空地，二层以上也能挑 —— 二楼挑出去的小屋
## 读作"主人给自己搭的书房"，和一楼那种披屋是同一种东西。
##
## 这个位置必须**先于立面**定下来：隔间贴在墙上，那面墙就不能再开窗
## （否则窗被小屋吞掉，只在檐口下露半条亮缝）；同时一层正脸要留给大门。
static func _plan_annex(city: GridCity, cells: Array, kind: String) -> Dictionary:
	if not BuildingCatalog.is_home(kind) or cells.is_empty():
		return {}
	var anchor: Vector2i = cells[0]
	for g in cells:
		var gv: Vector2i = g
		if gv.y < anchor.y or (gv.y == anchor.y and gv.x < anchor.x):
			anchor = gv
	var seedv: int = int(city.cells[anchor].get("seed", 0))
	var rng := DeterministicRNG.new(DeterministicRNG.hash_text(
		"annex_%d_%d_%d_%d" % [anchor.x, anchor.y, cells.size(), seedv]))

	# 一间房子一层一个就够；长屋（多格）概率抬一点，不然一条街全是光墙
	var want: bool = rng.next_float() < (0.34 if cells.size() > 1 else 0.30)
	if force_extra == "annex":
		want = true
	if not want:
		return {}

	var faces: Array = []
	for g in cells:
		var gv: Vector2i = g
		var layers: int = int(city.cells[gv]["layers"])
		for layer in layers:
			for nrm in _exposed(city, gv, layer):
				# 一层正脸是门的位置，不能让小屋糊在门口
				if layer == 0 and (nrm as Vector3).z < -0.5:
					continue
				var nb := gv + Vector2i(int(nrm.x), int(nrm.z))
				if not city.in_bounds(nb) or city.cells.has(nb):
					continue
				if city.decors.has(nb) or city.in_lake(nb):
					continue
				faces.append([gv, layer, nrm])
	if faces.is_empty():
		return {}
	var pick: Array = faces[rng.range_int(0, faces.size())]
	if "--housedebug" in OS.get_cmdline_user_args():
		print("ANNEX g=%s layer=%d nrm=%s faces=%d" % [str(pick[0]), int(pick[1]), str(pick[2]), faces.size()])
	return {"g": pick[0], "layer": int(pick[1]), "nrm": pick[2]}


## 墙边小隔间：一间半层高的小屋贴着外墙长出来，单坡顶、一扇小窗。
## 只往隔壁空地伸 0.36 —— 那里如果以后盖了房子，这间小屋会被埋进去，
## 这是可以接受的（现实里扩建也是这么被后来者挡住的）。
## 二楼以上的隔间没有"石台"可踩，改成两根斜撑挑着，看着才不是飘在墙上。
static func _annex(node: Node3D, city: GridCity, g: Vector2i, nrm: Vector3,
		layer: int, pal: Dictionary, wall: Color, rng: DeterministicRNG) -> void:
	var r: Rect2 = city.rect_at(g, layer)
	var w := 0.54
	var h := 0.60
	var depth := 0.36
	var c := _on_face(r, layer, nrm, 0.0, h * 0.5, depth * 0.5)
	var body := _box(node, c, _size_for(nrm, w, h, depth), wall)
	body.name = "Annex"
	# 单坡顶：比隔间大一圈的薄板，朝外压低一点，读作"披屋"
	var roof := _box(node, _on_face(r, layer, nrm, 0.0, h + 0.035, depth * 0.56),
		_size_for(nrm, w + 0.09, 0.035, depth * 1.10),
		_roof_base(pal, 1.0).darkened(0.06))
	if absf(nrm.z) > 0.5:
		roof.rotation.x = -0.20 * nrm.z
	else:
		roof.rotation.z = 0.20 * nrm.x
	# 小窗：一扇方窗，窗台压一条深色
	_box(node, _on_face(r, layer, nrm, 0.02, h * 0.58, depth + 0.012),
		_size_for(nrm, 0.17, 0.17, 0.014), Color("6b5f4e"))
	_box(node, _on_face(r, layer, nrm, 0.02, h * 0.58, depth + 0.020),
		_size_for(nrm, 0.145, 0.145, 0.010), GLASS, true)
	_box(node, _on_face(r, layer, nrm, 0.02, h * 0.49, depth + 0.030),
		_size_for(nrm, 0.19, 0.022, 0.045), STONE)
	if layer == 0:
		# 门：朝外的一扇矮门（不开门也能看出这是能进的隔间）
		_box(node, _on_face(r, layer, nrm, -w * 0.28, 0.24, depth + 0.010),
			_size_for(nrm, 0.17, 0.44, 0.016), WOOD_DARK)
		# 隔间脚下垫一层石台
		_box(node, _on_face(r, layer, nrm, 0.0, 0.03, depth * 0.5),
			_size_for(nrm, w + 0.05, 0.06, depth), STONE.darkened(0.05))
	else:
		# 楼上：窗下摆一盆花，底下两根斜撑 —— 挑出去的屋子得有人"托着"
		_box(node, _on_face(r, layer, nrm, 0.02, h * 0.40, depth + 0.030),
			_size_for(nrm, 0.13, 0.065, 0.075), Color("b8705a"))
		for i in 3:
			var bloom := SphereMesh.new()
			bloom.radius = 0.026
			bloom.height = 0.032
			var bi := MeshInstance3D.new()
			bi.mesh = bloom
			bi.position = _on_face(r, layer, nrm,
				0.02 + (float(i) - 1.0) * 0.035, h * 0.455, depth + 0.030)
			bi.material_override = GhibliStyle.flat(
				[Color("e88fa2"), Color("f0c86a"), Color("8fbf8a")][i])
			node.add_child(bi)
		for s in [-1.0, 1.0]:
			var br := _box(node, _on_face(r, layer, nrm, s * (w * 0.5 - 0.05),
				0.02, depth * 0.34), _size_for(nrm, 0.026, 0.20, 0.026), WOOD_DARK)
			if absf(nrm.z) > 0.5:
				br.rotation.x = -0.66 * nrm.z
			else:
				br.rotation.z = 0.66 * nrm.x


## 木阳台：平台 + 三面栏杆 + 斜撑 + 一盆花
static func _balcony(node: Node3D, r: Rect2, layer: int, nrm: Vector3,
		pal: Dictionary, rng: DeterministicRNG) -> void:
	var w := 0.50
	var out := 0.18
	var v: float = FLOOR_H * 0.30
	var rail := WOOD
	var deck := _box(node, _on_face(r, layer, nrm, 0.0, v - 0.02, out * 0.5),
		_size_for(nrm, w, 0.05, out), WOOD)
	deck.name = "Balcony"
	# 平台下的两根斜撑
	for s in [-1.0, 1.0]:
		var br := _box(node, _on_face(r, layer, nrm, s * (w * 0.5 - 0.06), v - 0.11,
			out * 0.42), _size_for(nrm, 0.030, 0.17, 0.030), WOOD_DARK)
		if absf(nrm.z) > 0.5:
			br.rotation.x = 0.62 * nrm.z
		else:
			br.rotation.z = -0.62 * nrm.x
	# 栏杆：外侧一根扶手 + 七根小立柱；两侧各一根短扶手
	var top_y: float = v + 0.155
	_box(node, _on_face(r, layer, nrm, 0.0, top_y, out * 1.0),
		_size_for(nrm, w, 0.032, 0.032), rail)
	for i in 7:
		var u: float = (float(i) / 6.0 - 0.5) * (w - 0.05)
		_box(node, _on_face(r, layer, nrm, u, v + 0.085, out * 1.0),
			_size_for(nrm, 0.020, 0.135, 0.020), rail)
	for s in [-1.0, 1.0]:
		_box(node, _on_face(r, layer, nrm, s * w * 0.5, top_y, out * 0.5),
			_size_for(nrm, 0.032, 0.032, out), rail)
	# 阳台角上一盆花
	var pot := _box(node, _on_face(r, layer, nrm, w * 0.5 - 0.075, v + 0.055,
		out * 0.82), _size_for(nrm, 0.075, 0.075, 0.075), Color("b8705a"))
	pot.name = "BalconyPot"
	for i in 3:
		var a: float = TAU * float(i) / 3.0
		var bloom := SphereMesh.new()
		bloom.radius = 0.028
		bloom.height = 0.034
		var bi := MeshInstance3D.new()
		bi.mesh = bloom
		bi.position = _on_face(r, layer, nrm, w * 0.5 - 0.075 + cos(a) * 0.032,
			v + 0.105, out * 0.82 + sin(a) * 0.032)
		bi.material_override = GhibliStyle.flat(
			[Color("e88fa2"), Color("f0c86a"), Color("b9a0d8")][i])
		node.add_child(bi)


## 墙根花丛：一条土 + 几丛花 + 两撮叶子
static func _flowerbed(node: Node3D, r: Rect2, nrm: Vector3,
		rng: DeterministicRNG) -> void:
	var w: float = minf(_face_width(r, nrm) * 0.72, 0.66)
	var bed := _box(node, _on_face(r, 0, nrm, 0.0, 0.055, 0.065),
		_size_for(nrm, w, 0.075, 0.13), SOIL.lightened(0.16))
	bed.name = "FlowerBed"
	var n := 5
	for i in n:
		var u: float = (float(i) / float(n - 1) - 0.5) * (w - 0.10)
		var hh: float = rng.range_float(0.10, 0.16)
		var stem := _box(node, _on_face(r, 0, nrm, u, 0.09 + hh * 0.5, 0.075),
			_size_for(nrm, 0.012, hh, 0.012), Color("6f8a52"))
		stem.name = "Stem"
		var bloom := SphereMesh.new()
		bloom.radius = 0.036
		bloom.height = 0.044
		var bi := MeshInstance3D.new()
		bi.mesh = bloom
		bi.position = _on_face(r, 0, nrm, u, 0.09 + hh + 0.012, 0.075)
		bi.material_override = GhibliStyle.flat([
			Color("e88fa2"), Color("f0c86a"), Color("b9a0d8"),
			Color("f2f0e6"), Color("dd8a72"),
		][rng.range_int(0, 5)])
		node.add_child(bi)
	# 花丛两头的绿叶子
	for s in [-1.0, 1.0]:
		var bush := SphereMesh.new()
		bush.radius = 0.052
		bush.height = 0.055
		var mi := MeshInstance3D.new()
		mi.mesh = bush
		mi.position = _on_face(r, 0, nrm, s * (w * 0.5 - 0.045), 0.115, 0.085)
		mi.material_override = GhibliStyle.flat(Color("7fa863").darkened(0.05))
		node.add_child(mi)


## 落水管：一根细白铁管从檐口通到地面，三个卡箍，底下拐个小弯
static func _drainpipe(node: Node3D, r: Rect2, layers: int, nrm: Vector3,
		wall: Color, rng: DeterministicRNG) -> void:
	var h: float = float(maxi(layers, 1)) * FLOOR_H + 0.06
	var w := _face_width(r, nrm)
	var u: float = -w * 0.5 + 0.075
	var pipe_c: Color = Color("cfc9ba") if rng.next_float() < 0.6 else wall.darkened(0.18)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.026
	cyl.bottom_radius = 0.026
	cyl.height = h
	cyl.radial_segments = 8
	var pi := MeshInstance3D.new()
	pi.name = "Drainpipe"
	pi.mesh = cyl
	pi.position = _on_face(r, 0, nrm, u, h * 0.5 + 0.03, 0.038)
	pi.material_override = GhibliStyle.flat(pipe_c)
	node.add_child(pi)
	# 三个卡箍
	for i in 3:
		var y: float = h * (0.18 + 0.30 * float(i))
		_box(node, _on_face(r, 0, nrm, u, y, 0.040),
			_size_for(nrm, 0.075, 0.030, 0.075), Color("8a8378"))
	# 底下的弯头：一小段横管朝外
	var elbow := _box(node, _on_face(r, 0, nrm, u, 0.045, 0.085),
		_size_for(nrm, 0.055, 0.055, 0.13), pipe_c)
	elbow.name = "Elbow"


## 小旗子：斜着从墙头伸出来的短杆 + 一面三角布旗
static func _pennant(node: Node3D, r: Rect2, layer: int, nrm: Vector3,
		rng: DeterministicRNG) -> void:
	var w := _face_width(r, nrm)
	var u: float = w * 0.5 - 0.10
	var pole_len := 0.46
	var pole := _box(node, _on_face(r, layer, nrm, u, FLOOR_H + pole_len * 0.42,
		0.095), _size_for(nrm, 0.024, pole_len, 0.024), WOOD_DARK)
	pole.name = "FlagPole"
	if absf(nrm.z) > 0.5:
		pole.rotation.x = 0.34 * nrm.z
	else:
		pole.rotation.z = -0.34 * nrm.x
	var top := _on_face(r, layer, nrm, u, FLOOR_H + pole_len * 0.80, 0.175)
	var c1: Color = [Color("d9705f"), Color("6f9fc4"), Color("e0b25e"),
		Color("8fae7c")][rng.range_int(0, 4)]
	# 旗面：一个垂下来的三角，法线朝外，远看是一小块会飘的颜色
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tone := Vector3(nrm.z, 0.0, -nrm.x).normalized()
	var a := top
	var b := top + tone * 0.24 - Vector3(0.0, 0.10, 0.0)
	var cc := top - Vector3(0.0, 0.19, 0.0)
	for p in [a, b, cc]:
		st.set_color(c1)
		st.set_normal(nrm)
		st.add_vertex(p - top)
	var mi := MeshInstance3D.new()
	mi.name = "Pennant"
	mi.mesh = st.commit()
	mi.position = top
	mi.material_override = GhibliStyle.decor_material()
	node.add_child(mi)


## 小风车：墙根一根木棍，顶上四片纸风车，会一直转
static func _pinwheel(node: Node3D, r: Rect2, nrm: Vector3,
		rng: DeterministicRNG) -> void:
	var w := _face_width(r, nrm)
	var u: float = w * 0.5 - 0.11
	var stick_h := 0.42
	var stick := CylinderMesh.new()
	stick.top_radius = 0.012
	stick.bottom_radius = 0.016
	stick.height = stick_h
	stick.radial_segments = 6
	var si := MeshInstance3D.new()
	si.name = "PinwheelStick"
	si.mesh = stick
	si.position = _on_face(r, 0, nrm, u, stick_h * 0.5, 0.10)
	si.material_override = GhibliStyle.flat(WOOD_DARK)
	node.add_child(si)

	# 四片叶子合成一张网格：两片暖色两片浅色，转起来才看得出在转
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := [Color("d9705f"), Color("f0c86a"), Color("6f9fc4"), Color("f2f0e6")]
	for i in 4:
		var a: float = TAU * float(i) / 4.0
		var dir := Vector3(cos(a), sin(a), 0.0)
		var per := Vector3(-sin(a), cos(a), 0.0)
		var p0 := per * 0.018
		var p1 := dir * 0.105 + per * 0.062
		var p2 := dir * 0.105 - per * 0.062
		for p in [p0, p1, p2]:
			st.set_color(cols[i])
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(p)
	var hub := MeshInstance3D.new()
	hub.name = "Pinwheel"
	hub.mesh = st.commit()
	hub.position = _on_face(r, 0, nrm, u, stick_h + 0.02, 0.10)
	hub.quaternion = GhibliStyle.face_quat(nrm)
	hub.material_override = GhibliStyle.decor_material()
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hub.set_script(DecorSpin)
	hub.set("speed", rng.range_float(1.4, 2.6))
	node.add_child(hub)
	var axle := CylinderMesh.new()
	axle.top_radius = 0.018
	axle.bottom_radius = 0.018
	axle.height = 0.05
	axle.radial_segments = 8
	var ai := MeshInstance3D.new()
	ai.name = "PinwheelAxle"
	ai.mesh = axle
	ai.position = hub.position
	ai.quaternion = Quaternion(Vector3.RIGHT, PI * 0.5)
	ai.material_override = GhibliStyle.flat(WOOD_DARK)
	ai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ai)


# --------------------------------------------------------------------------
# 商铺门脸：招牌 + 门口小摊
#
# 招牌是"这家店做什么"的唯一视觉线索，所以它必须一眼能读：
# 白底红十字 = 医院，绿底白信封 = 邮局，红白蓝斜条 = 理发店。
# 图案全部用贴墙的小色块拼出来，不依赖贴图，远近都不会糊。
# --------------------------------------------------------------------------

## 商铺门前的台阶与门旁灯（住宅那套雨棚被招牌取代了，这几样还得留）
static func _shop_step(node: Node3D, r: Rect2, layer: int, nrm: Vector3, dw: float,
		dh: float, out: float) -> void:
	_box(node, _on_face(r, layer, nrm, 0, 0.035, out * 0.5),
		_size_for(nrm, dw + 0.20, 0.055, out), STONE)
	_box(node, _on_face(r, layer, nrm, 0, 0.088, out * 0.22),
		_size_for(nrm, dw + 0.12, 0.045, out * 0.46), STONE.lightened(0.08))


static func _shop_door_lamp(node: Node3D, r: Rect2, layer: int, nrm: Vector3,
		dw: float, dh: float, lit: bool) -> void:
	var lx: float = -dw * 0.5 - 0.10
	_box(node, _on_face(r, layer, nrm, lx, dh * 0.5 + 0.06, 0.03),
		_size_for(nrm, 0.045, 0.07, 0.045), WOOD_DARK)
	var lamp := SphereMesh.new()
	lamp.radius = 0.026
	lamp.height = 0.05
	var lmi := MeshInstance3D.new()
	lmi.mesh = lamp
	lmi.position = _on_face(r, layer, nrm, lx, dh * 0.5 + 0.045, 0.06)
	lmi.material_override = GhibliStyle.glow(Color("ffe6a6")) if lit else \
		GhibliStyle.flat(Color("cfc2a0"))
	node.add_child(lmi)


static func _sign_piece(holder: Node3D, u: float, v: float, w: float, h: float,
		t: float, col: Color) -> MeshInstance3D:
	# 图案跟着牌面一起放大（u 是"离牌心多远"，也一起放大，图案才不会挤在中间）
	# v 补 0.012：俯视投影会把"往外凸的图案"压到牌面下沿，抬一点才像印在牌上
	var out := 0.064 + t * 0.5 * SIGN_SCALE
	return _box(holder, Vector3(u * SIGN_SCALE, v + 0.012, out),
		Vector3(w * SIGN_SCALE, h * SIGN_SCALE, t * SIGN_SCALE), col)


## 招牌的落脚点：有棚子的店，牌子改立在棚顶外沿。
## 为什么必须挪：布篷从墙根 1.00 斜到外沿 0.86，而牌子原来贴在 0.70 的墙上 ——
## 从街道外的高机位看下去，那道斜布正好把牌子整块盖掉（棚子一加，店就没了身份）。
## 返回 {} 表示这面墙前没有棚子，牌子照旧贴墙。
static func _porch_anchor(city: GridCity, g: Vector2i) -> Dictionary:
	var pg: Vector2i = city.porch_of(g)
	if pg == GridCity.NO_GRID:
		return {}
	var pr: Rect2 = city.rect_at(pg, 0)
	var pn := Vector3(float(city.facing_at(g).x), 0.0, float(city.facing_at(g).y))
	var at := Vector3(pr.position.x + pr.size.x * 0.5, PORCH_AWN_FRONT,
		pr.position.y + pr.size.y * 0.5) + pn * 0.30
	return {"at": at, "nrm": pn}


static func _signboard(node: Node3D, r: Rect2, layer: int, nrm: Vector3,
		kind: String, porch: Dictionary = {}) -> void:
	var kit := BuildingCatalog.get_kind(kind)
	var plate := Color("f8f2e3")                       # 牌面：统一米白
	var ink: Color = Color.html(str(kit["dark"]))       # 边框与图案：行业深色
	var accent: Color = Color.html(str(kit["roof"]))
	var y := 0.700
	var out := 0.030

	# 整块牌子先建在一块"牌子自己的坐标系"里（holder）：
	#   x 沿门面、y 离地高度、z 朝街。这样同一套图案贴墙、立在棚顶，两处都能用。
	var holder := Node3D.new()
	var sframe := Basis(Vector3(nrm.z, 0.0, -nrm.x), Vector3.UP, nrm)
	if porch.is_empty():
		# 贴墙：坐标原点放在这面墙的层底中心，局部 (u, v, out) 就直接落到墙上
		holder.transform = Transform3D(sframe, _on_face(r, layer, nrm, 0, 0, 0))
	else:
		# 板底压在布篷外沿上，整体朝街道后仰一点 —— 牌子是自己站在篷上的，
		# 不是飘在半空；后仰之后正对着街上抬头的人，也不会戳进二楼窗户。
		var pn: Vector3 = porch["nrm"]
		var ps := Vector3(pn.z, 0.0, -pn.x)
		sframe = Basis(ps, Vector3.UP, pn) * Basis(Vector3(1, 0, 0), -SIGN_LEAN)
		holder.transform = Transform3D(sframe,
			(porch["at"] as Vector3) - sframe * Vector3(0.0, SIGN_BASE_Y, 0.03))
	node.add_child(holder)

	# 深色外框 + 米白牌面。之所以不用"行业色整块板"，是因为深棕、深绿的板
	# 贴在浅墙或木门框上几乎看不出来；白牌 + 深框在任何墙色上都跳得出来。
	_box(holder, Vector3(0, y, out),
		Vector3(0.92, 0.250, 0.045), ink)
	_box(holder, Vector3(0, y, out + 0.005),
		Vector3(0.855, 0.196, 0.052), plate)
	# 两根小吊杆（贴墙挂的牌子才有；立在棚顶的那版换成两只木脚，见下）
	if porch.is_empty():
		for s2 in [-1.0, 1.0]:
			_box(holder, Vector3(s2 * 0.35, y + 0.164, out + 0.002),
				Vector3(0.018, 0.058, 0.018), WOOD_DARK)
	else:
		# 站在布篷上的牌子：两只木脚踩进篷面，牌底才不会看着像悬着
		for s3 in [-1.0, 1.0]:
			_box(holder, Vector3(s3 * 0.35, y - 0.160, out),
				Vector3(0.034, 0.090, 0.034), WOOD_DARK)

	match str(kit["sign"]):
		"cross":
			# 医院：红十字
			_sign_piece(holder, 0, y, 0.052, 0.122, 0.020, Color("ce4b42"))
			_sign_piece(holder, 0, y, 0.122, 0.052, 0.020, Color("ce4b42"))
		"envelope":
			# 邮局：深色信封剪影 + 两道白折线（从左右上角收到牌面中心）。
			# 之前信封用 accent 上色，而 accent 与边框同是店家的深绿，糊成一整块绿板。
			_sign_piece(holder, 0, y, 0.340, 0.150, 0.016, ink)
			for s5 in [-1.0, 1.0]:
				# 长度/角度按"角→心"硬算，线头才刚好落在信封边上
				var fl := _sign_piece(holder,
					s5 * 0.085, y, 0.021, 0.227, 0.020, plate)
				fl.rotation.z = -0.848 * s5
		"shield":
			# 警察局：深蓝盾 + 白十字
			_sign_piece(holder, 0, y + 0.012, 0.120, 0.116, 0.016, ink)
			_sign_piece(holder, 0, y - 0.070, 0.080, 0.046, 0.016, ink)
			_sign_piece(holder, 0, y + 0.012, 0.062, 0.018, 0.020, plate)
			_sign_piece(holder, 0, y + 0.012, 0.018, 0.062, 0.020, plate)
		"bowl":
			# 餐厅：一只深色碗 + 三缕热气。
			# 原来在碗上斜插筷子，筷子两头戳到碗外，远看像碗被划了两道。
			var bowl := CylinderMesh.new()
			bowl.top_radius = 0.108
			bowl.bottom_radius = 0.055
			bowl.height = 0.082
			bowl.radial_segments = 14
			var bi := MeshInstance3D.new()
			bi.mesh = bowl
			bi.position = Vector3(0, y - 0.014, 0.086)
			bi.material_override = GhibliStyle.flat(ink)
			holder.add_child(bi)
			for i in 3:
				var sm := _sign_piece(holder, (float(i) - 1.0) * 0.070,
					y + 0.062 + absf(float(i) - 1.0) * -0.012, 0.014, 0.052, 0.012, ink)
				sm.rotation.z = 0.30 * (1.0 - float(i))
		"fence":
			# 养殖场：两道横栏 + 四根立柱（压矮一格，别顶到牌框上）
			for i in 2:
				_sign_piece(holder, 0, y + 0.042 - float(i) * 0.086,
					0.400, 0.020, 0.014, ink)
			for i in 4:
				_sign_piece(holder, (float(i) - 1.5) * 0.104, y - 0.002,
					0.024, 0.146, 0.018, ink)
		"bread":
			# 面包房：三只横卧的椭圆面包，底下垫一块木板（不然像三颗扣子）
			_sign_piece(holder, 0, y - 0.052, 0.330, 0.016, 0.012, ink)
			for i in 3:
				var b := SphereMesh.new()
				b.radius = 0.044
				b.height = 0.058
				var bmi := MeshInstance3D.new()
				bmi.mesh = b
				bmi.scale = Vector3(1.40, 0.92, 0.60)
				bmi.position = Vector3((float(i) - 1.0) * 0.108,
					y + 0.008, 0.082)
				bmi.material_override = GhibliStyle.flat(
					[Color("c98a4b"), Color("b3763c"), Color("dcae72")][i])
				holder.add_child(bmi)
		"fruit":
			var cols := [Color("cf5d45"), Color("e0a72f"), Color("6f9450")]
			for i in 3:
				var f := SphereMesh.new()
				f.radius = 0.055
				f.height = 0.062
				var fmi := MeshInstance3D.new()
				fmi.mesh = f
				fmi.position = Vector3((float(i) - 1.0) * 0.117, y, 0.084)
				fmi.material_override = GhibliStyle.flat(cols[i])
				holder.add_child(fmi)
		"leaf":
			for i in 3:
				var l := SphereMesh.new()
				l.radius = 0.053
				l.height = 0.032
				var lmi := MeshInstance3D.new()
				lmi.mesh = l
				lmi.position = Vector3((float(i) - 1.0) * 0.110,
					y + 0.014, 0.084)
				lmi.scale = Vector3(1.0, 1.0, 1.7)
				lmi.rotation.z = 0.35 * (float(i) - 1.0)
				lmi.material_override = GhibliStyle.flat(
					[Color("7ba05e"), Color("5f8a45"), Color("93bb74")][i])
				holder.add_child(lmi)
		"jar":
			for i in 3:
				var jar := CylinderMesh.new()
				jar.top_radius = 0.037
				jar.bottom_radius = 0.041
				jar.height = 0.096
				jar.radial_segments = 10
				var jmi := MeshInstance3D.new()
				jmi.mesh = jar
				jmi.position = Vector3((float(i) - 1.0) * 0.103, y - 0.010, 0.084)
				jmi.material_override = GhibliStyle.flat(
					[accent, accent.darkened(0.22), accent.lightened(0.18)][i])
				holder.add_child(jmi)
				# 罐盖：没有它三个圆柱更像三根柱子
				var lid := CylinderMesh.new()
				lid.top_radius = 0.041
				lid.bottom_radius = 0.041
				lid.height = 0.020
				lid.radial_segments = 10
				var lmi2 := MeshInstance3D.new()
				lmi2.mesh = lid
				lmi2.position = Vector3((float(i) - 1.0) * 0.103, y + 0.048, 0.084)
				lmi2.material_override = GhibliStyle.flat(ink)
				holder.add_child(lmi2)
		"barber":
			# 理发店：红白蓝斜条
			var stripes := [Color("c94f45"), Color("f4efe4"), Color("4f7fa8")]
			for i in 6:
				var st2 := _sign_piece(holder, (float(i) - 2.5) * 0.086, y,
					0.046, 0.175, 0.014, stripes[i % 3])
				st2.rotation.z = 0.62
		"flower":
			for i in 5:
				var a: float = TAU * float(i) / 5.0 - PI * 0.5
				var pp := SphereMesh.new()
				pp.radius = 0.039
				pp.height = 0.030
				var pmi := MeshInstance3D.new()
				pmi.mesh = pp
				pmi.position = Vector3(cos(a) * 0.064,
					y + sin(a) * 0.064, 0.084)
				pmi.material_override = GhibliStyle.flat(Color("e88fa2"))
				holder.add_child(pmi)
			var core := SphereMesh.new()
			core.radius = 0.032
			core.height = 0.025
			var cmi := MeshInstance3D.new()
			cmi.mesh = core
			cmi.position = Vector3(0, y, 0.088)
			cmi.material_override = GhibliStyle.flat(Color("efc15c"))
			holder.add_child(cmi)
		"book":
			for i in 3:
				_sign_piece(holder, (float(i) - 1.0) * 0.092, y - 0.006,
					0.064, 0.132, 0.016,
					[Color("c05b4c"), Color("d9a83f"), Color("5c7fa6")][i])
		"cup":
			var cup := CylinderMesh.new()
			cup.top_radius = 0.073
			cup.bottom_radius = 0.057
			cup.height = 0.109
			cup.radial_segments = 12
			var ci := MeshInstance3D.new()
			ci.mesh = cup
			ci.position = Vector3(-0.025, y - 0.004, 0.088)
			ci.material_override = GhibliStyle.flat(ink)
			holder.add_child(ci)
			# 把手：竖条要压到杯壁上，悬空一格会变成一块飘着的方糖
			_sign_piece(holder, 0.052, y - 0.020, 0.030, 0.062, 0.018, ink)
			_sign_piece(holder, 0.036, y + 0.008, 0.028, 0.014, 0.018, ink)
			_sign_piece(holder, 0.036, y - 0.048, 0.028, 0.014, 0.018, ink)
			# 热气只到 y+0.071，别越过牌面（牌面半高 0.098）
			for s4 in [-1.0, 1.0]:
				_sign_piece(holder, 0.010 + s4 * 0.030, y + 0.052,
					0.012, 0.038, 0.010, accent)
		"fish":
			# 捕鱼小屋：一条侧身的鱼（身子 + 尾鳍 + 眼睛）+ 一道水波
			var body := SphereMesh.new()
			body.radius = 0.078
			body.height = 0.092
			body.radial_segments = 14
			body.rings = 6
			var bi := MeshInstance3D.new()
			bi.mesh = body
			bi.position = Vector3(-0.030, y + 0.014, 0.086)
			bi.scale = Vector3(1.55, 0.90, 0.55)     # 压扁拉长，才是鱼不是球
			bi.material_override = GhibliStyle.flat(ink)
			holder.add_child(bi)
			# 尾鳍：上下两片，斜着贴住身子尾端
			for s7 in [-1.0, 1.0]:
				var tail := _sign_piece(holder, 0.126, y + 0.014 + s7 * 0.030,
					0.070, 0.028, 0.020, ink)
				tail.rotation.z = 0.62 * s7
			# 眼睛：白点压在深色身子上
			var eye := SphereMesh.new()
			eye.radius = 0.019
			eye.height = 0.014
			var ei := MeshInstance3D.new()
			ei.mesh = eye
			# 眼睛在"头"那一侧（右），别画到尾巴上去
			ei.position = Vector3(0.026, y + 0.036, 0.108)
			ei.material_override = GhibliStyle.flat(plate)
			holder.add_child(ei)
			# 水波：两道短横线，从鱼肚子下面荡开
			for i2 in 2:
				_sign_piece(holder, -0.030 + float(i2) * 0.0,
					y - 0.062 - float(i2) * 0.030, 0.230 - float(i2) * 0.070,
					0.014, 0.012, accent)
		"shelf":
			_sign_piece(holder, 0, y - 0.060, 0.640, 0.014, 0.012, ink)
			_sign_piece(holder, 0, y + 0.062, 0.640, 0.012, 0.012, ink)
			var spines := [Color("c05b4c"), Color("d9a83f"), Color("5c7fa6"),
				Color("6f9450"), Color("b48cc0")]
			for i in 5:
				_sign_piece(holder, (float(i) - 2.0) * 0.076, y + 0.002,
					0.054, 0.116, 0.014, spines[i])
		"film":
			# 电影院：两只胶片盘 + 底下一格格的胶片
			for s6 in [-1.0, 1.0]:
				var reel := CylinderMesh.new()
				reel.top_radius = 0.080
				reel.bottom_radius = 0.080
				reel.height = 0.018
				reel.radial_segments = 18
				var ri := MeshInstance3D.new()
				ri.mesh = reel
				ri.position = Vector3(s6 * 0.132, y + 0.038, 0.086)
				ri.rotation = Vector3(PI * 0.5, 0, 0)
				ri.material_override = GhibliStyle.flat(ink)
				holder.add_child(ri)
				var hub := CylinderMesh.new()
				hub.top_radius = 0.026
				hub.bottom_radius = 0.026
				hub.height = 0.024
				hub.radial_segments = 10
				var hi := MeshInstance3D.new()
				hi.mesh = hub
				hi.position = Vector3(s6 * 0.132, y + 0.038, 0.090)
				hi.rotation = Vector3(PI * 0.5, 0, 0)
				hi.material_override = GhibliStyle.flat(plate)
				holder.add_child(hi)
			# 胶片：一条带子，上面戳四个小孔。之前是五个小方块，读起来像牙齿
			_sign_piece(holder, 0, y - 0.062, 0.360, 0.088, 0.012, ink)
			for i in 4:
				_sign_piece(holder, (float(i) - 1.5) * 0.086, y - 0.062,
					0.034, 0.030, 0.018, plate)
		"note":
			# 音乐厅：两枚相连的音符（符头 + 符干 + 顶上一道横梁）
			for i in 2:
				var nhx := -0.070 + float(i) * 0.140
				var nhy := y - 0.034 + (0.034 if i == 0 else 0.0)
				var nhead := SphereMesh.new()
				nhead.radius = 0.046
				nhead.height = 0.052
				var nhmi := MeshInstance3D.new()
				nhmi.mesh = nhead
				nhmi.scale = Vector3(1.24, 0.86, 0.52)
				nhmi.position = Vector3(nhx, nhy, 0.080)
				nhmi.material_override = GhibliStyle.flat(ink)
				holder.add_child(nhmi)
				_sign_piece(holder, nhx + 0.048, nhy + 0.078, 0.022, 0.150, 0.018, ink)
			_sign_piece(holder, -0.006, y + 0.140, 0.172, 0.032, 0.018, ink)
		"dome":
			# 天文台：一颗半圆顶 + 一支斜出去的望远镜 + 旁边一颗星
			var dome := SphereMesh.new()
			dome.radius = 0.112
			dome.height = 0.112
			dome.is_hemisphere = true
			dome.radial_segments = 18
			dome.rings = 8
			var di := MeshInstance3D.new()
			di.mesh = dome
			di.position = Vector3(-0.030, y - 0.010, 0.086)
			di.material_override = GhibliStyle.flat(ink)
			holder.add_child(di)
			var tube := _sign_piece(holder, 0.052, y + 0.064,
				0.024, 0.150, 0.020, accent)
			tube.rotation.z = -0.72
			# 望远镜的镜口，朝上支着
			var lens := CylinderMesh.new()
			lens.top_radius = 0.026
			lens.bottom_radius = 0.020
			lens.height = 0.030
			lens.radial_segments = 10
			var li := MeshInstance3D.new()
			li.mesh = lens
			li.position = Vector3(0.108, y + 0.116, 0.088)
			li.rotation = Vector3(0, 0, -0.72)
			li.material_override = GhibliStyle.flat(plate)
			holder.add_child(li)
			var star := SphereMesh.new()
			star.radius = 0.021
			star.height = 0.021
			var si := MeshInstance3D.new()
			si.mesh = star
			si.position = Vector3(-0.148, y + 0.078, 0.082)
			si.material_override = GhibliStyle.flat(Color("f2d58a"))
			holder.add_child(si)
		"helmet":
			# 消防局（三格 L 派生不成立时的旧单格形态兜底）：头盔剪影 + 帽檐 + 金前徽
			var hd := SphereMesh.new()
			hd.radius = 0.086
			hd.height = 0.086
			hd.is_hemisphere = true
			hd.radial_segments = 12
			hd.rings = 6
			var hi := MeshInstance3D.new()
			hi.mesh = hd
			hi.position = Vector3(-0.020, y - 0.010, 0.082)
			hi.material_override = GhibliStyle.flat(ink)
			holder.add_child(hi)
			_sign_piece(holder, -0.020, y - 0.034, 0.280, 0.036, 0.020, ink)
			_sign_piece(holder, -0.020, y + 0.004, 0.048, 0.078, 0.022, Color("e0b04a"))
			for s6 in [-1.0, 1.0]:
				var fl6 := _sign_piece(holder, 0.19 + float(s6) * 0.02, y + 0.02,
					0.05, 0.09, 0.016, Color("c4452f"))
				fl6.rotation.z = 0.35 * float(s6)
		_:
			_sign_piece(holder, 0, y, 0.44, 0.062, 0.014, ink)


## 门口的小摊：让"这是商店"不只靠一块牌子
static func _add_shopfront(node: Node3D, city: GridCity, cells: Array, kind: String,
		pal: Dictionary, _vit: float) -> void:
	var df: Dictionary = _door_face(city, cells)
	var front_g: Vector2i = df["g"]
	var r: Rect2 = city.rect_at(front_g, 0)
	var nrm: Vector3 = df["nrm"]
	var kit := BuildingCatalog.get_kind(kind)
	var accent: Color = Color.html(str(kit["roof"]))

	# 门前有棚子的话，地面是一块高 0.055 的木台。摆在门口的物件都得跟着抬起来，
	# 不然会陷进台里只露一条边 —— 原来那块"A 字立牌"就是这么变成一片白薄板的。
	var deck_y: float = PORCH_DECK_Y if city.porch_of(front_g) != GridCity.NO_GRID else 0.0

	# 理发店：门侧一根转啊转的彩柱
	if kind == "barber":
		var bands := [Color("c94f45"), Color("f4efe4"), Color("c94f45"),
			Color("4f7fa8"), Color("f4efe6")]
		for i in 5:
			var seg := CylinderMesh.new()
			seg.top_radius = 0.034
			seg.bottom_radius = 0.034
			seg.height = 0.062
			seg.radial_segments = 12
			var si := MeshInstance3D.new()
			si.mesh = seg
			si.position = _on_face(r, 0, nrm, 0.40, 0.10 + float(i) * 0.060, 0.10)
			si.material_override = GhibliStyle.flat(bands[i])
			node.add_child(si)
		return

	# 门口两只木箱：水果店/蔬菜店/杂货店装货，花店改成花桶
	for s in [-1.0, 1.0]:
		var px: float = s * 0.36
		if kind == "flower":
			var tub := CylinderMesh.new()
			tub.top_radius = 0.055
			tub.bottom_radius = 0.045
			tub.height = 0.10
			tub.radial_segments = 10
			var ti := MeshInstance3D.new()
			ti.mesh = tub
			ti.position = _on_face(r, 0, nrm, px, 0.05 + deck_y, 0.16)
			ti.material_override = GhibliStyle.flat(Color("9aa4a0"))
			node.add_child(ti)
			for k in 4:
				var a: float = TAU * float(k) / 4.0
				var fl := SphereMesh.new()
				fl.radius = 0.030
				fl.height = 0.034
				var fi := MeshInstance3D.new()
				fi.mesh = fl
				fi.position = _on_face(r, 0, nrm, px + cos(a) * 0.032, 0.115 + deck_y, 0.16 + sin(a) * 0.032)
				fi.material_override = GhibliStyle.flat(
					[Color("f0a9b8"), Color("f6e6c8"), Color("c39ac6")][k % 3])
				node.add_child(fi)
		else:
			_box(node, _on_face(r, 0, nrm, px, 0.035 + deck_y, 0.15),
				Vector3(0.13, 0.09, 0.11), Color("a8814f"))
			# 箱子上码两个"货"
			var cargo: Color = accent.lerp(Color("f2e6c8"), 0.35)
			if kind in ["fruit", "veggie", "grocery"]:
				for k in 2:
					var c := SphereMesh.new()
					c.radius = 0.030
					c.height = 0.036
					var ci2 := MeshInstance3D.new()
					ci2.mesh = c
					ci2.position = _on_face(r, 0, nrm, px + (float(k) - 0.5) * 0.05,
						0.10 + deck_y, 0.15)
					ci2.material_override = GhibliStyle.flat(cargo)
					node.add_child(ci2)

	# 门前一块 A 字立牌（书店/咖啡/面包房才有）。
	# 有棚子就挪到木台外沿、偏一侧：原来它正对门口摆，正好堵在人进门的那条路上。
	if kind in ["bookstore", "cafe", "bakery", "restaurant"]:
		var au := 0.0
		var ao := 0.40
		if deck_y > 0.0:
			au = -0.26      # 偏到柱子内侧，别和柱脚撞上
			ao = 0.92
		_a_board(node, r, nrm, au, 0.13 + deck_y, ao)


## 门口那块 A 字立牌：米白框 + 深色板面 + 三行粉笔字 + 一只木托。
## 最早这里只有一片米白薄板竖着，远看就是"一片不知道是什么的白板"，反而像穿模。
static func _a_board(node: Node3D, r: Rect2, nrm: Vector3, u: float, y0: float,
		out: float) -> void:
	_box(node, _on_face(r, 0, nrm, u, y0 + 0.135, out),
		_size_for(nrm, 0.272, 0.252, 0.024), Color("efe7d2"))
	_box(node, _on_face(r, 0, nrm, u, y0 + 0.135, out + 0.007),
		_size_for(nrm, 0.228, 0.208, 0.022), Color("38493f"))
	for i in 3:
		_box(node, _on_face(r, 0, nrm, u - 0.026, y0 + 0.198 - float(i) * 0.037,
			out + 0.016),
			_size_for(nrm, 0.148 - float(i) * 0.030, 0.013, 0.008), Color("f1ead6"))
	# 木托：板子得"站得住"，不然看着像浮在台面上
	_box(node, _on_face(r, 0, nrm, u, y0 + 0.007, out + 0.020),
		_size_for(nrm, 0.210, 0.018, 0.170), Color("8d6a4b"))


## 门开在哪一格、朝哪一面。
## 玩家给每格定过朝向（写第一条心事时选的）；这里只认"朝外的那一面"，
## 然后取最靠前的那个格子。一格都不朝外（被邻居包住了）就退回老规则。
static func _door_face(city: GridCity, cells: Array) -> Dictionary:
	var best := NO_CELL
	var best_nrm := Vector3(0, 0, -1)
	for g in cells:
		var gv: Vector2i = g
		var f := city.facing_at(gv)
		if city.side_covered(gv, 0, f.x, f.y):
			continue
		if best == NO_CELL or gv.y < best.y or (gv.y == best.y and gv.x < best.x):
			best = gv
			best_nrm = Vector3(float(f.x), 0.0, float(f.y))
	if best == NO_CELL:
		best = cells[0]
		for g2 in cells:
			var gv2: Vector2i = g2
			if gv2.y < best.y or (gv2.y == best.y and gv2.x < best.x):
				best = gv2
		best_nrm = Vector3(0, 0, -1)
	return {"g": best, "nrm": best_nrm}


## 店面门前的棚子：一块木台 + 两根前柱 + 一道条纹布篷。
##
## 棚子占的是门前那一格（city.porches），所以一家店"独占两格"；
## 但楼上只长在本体那一格 —— 棚子上方一直是空的，抬头能看见天。
static func _porch(node: Node3D, city: GridCity, body_g: Vector2i, kind: String,
		pal: Dictionary) -> void:
	var pg: Vector2i = city.porch_of(body_g)
	if pg == GridCity.NO_GRID:
		return
	var r: Rect2 = city.rect_at(pg, 0)
	var nrm := Vector3(float(city.facing_at(body_g).x), 0.0,
		float(city.facing_at(body_g).y))
	var side := Vector3(nrm.z, 0.0, -nrm.x)      # 与门面平行的方向
	var kit := BuildingCatalog.get_kind(kind)
	var accent: Color = Color.html(str(kit["roof"]))
	var cream := Color("f4ecd8")

	# 布篷：从墙根 1.00 斜到外沿 0.86，八条竖条纹交替（那是店面的"花色"）
	var back := PORCH_AWN_BACK
	var front := PORCH_AWN_FRONT
	var half := 0.50
	for i in 8:
		var u0: float = -half + float(i) * (half * 2.0 / 8.0)
		var u1: float = u0 + (half * 2.0 / 8.0)
		var c: Color = accent if i % 2 == 0 else cream
		var p_back0: Vector3 = _porch_at(r, nrm, side, u0, back, -0.56)
		var p_back1: Vector3 = _porch_at(r, nrm, side, u1, back, -0.56)
		var p_front1: Vector3 = _porch_at(r, nrm, side, u1, front, 0.32)
		var p_front0: Vector3 = _porch_at(r, nrm, side, u0, front, 0.32)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(c)
		st.set_normal(nrm)
		st.add_vertex(p_back0)
		st.add_vertex(p_back1)
		st.add_vertex(p_front1)
		st.add_vertex(p_back0)
		st.add_vertex(p_front1)
		st.add_vertex(p_front0)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = GhibliStyle.vcolor_material()
		node.add_child(mi)

	# 篷子外沿的一圈波浪边（一串小三角，布的软度全靠它）
	for i in 8:
		var u: float = -half + (float(i) + 0.5) * (half * 2.0 / 8.0)
		var tip: Vector3 = _porch_at(r, nrm, side, u, front - 0.080, 0.32)
		var l: Vector3 = _porch_at(r, nrm, side, u - 0.062, front, 0.32)
		var rr: Vector3 = _porch_at(r, nrm, side, u + 0.062, front, 0.32)
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c2: Color = accent if i % 2 == 0 else cream
		st2.set_color(c2.darkened(0.04))
		st2.set_normal(nrm)
		st2.add_vertex(l)
		st2.add_vertex(rr)
		st2.add_vertex(tip)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = st2.commit()
		mi2.material_override = GhibliStyle.vcolor_material()
		node.add_child(mi2)

	# 两根前柱（后两根不需要：篷子直接压在店墙上）
	for s2 in [-1.0, 1.0]:
		var pp: Vector3 = _porch_at(r, nrm, side, s2 * 0.42, 0.0, 0.28)
		var post := _box(node, pp + Vector3(0, 0.40, 0),
			Vector3(0.055, 0.80, 0.055), Color("9c7a55"))
		post.rotation = Vector3.ZERO

	# 台面：木地板，比路面高一点点
	var floor := _box(node, Vector3(r.position.x + r.size.x * 0.5, PORCH_DECK_Y * 0.5,
		r.position.y + r.size.y * 0.5),
		Vector3(CELL * 0.96, PORCH_DECK_Y, CELL * 0.96), Color("b5926a"))
	floor.rotation = Vector3.ZERO

	# 篷下一盏吊灯：夜里这块地方是亮的，店才像还没打烊
	var lamp := SphereMesh.new()
	lamp.radius = 0.030
	lamp.height = 0.05
	var li := MeshInstance3D.new()
	li.mesh = lamp
	li.position = _porch_at(r, nrm, side, 0.0, back - 0.14, 0.02)
	li.material_override = GhibliStyle.glow(Color("ffe1a2"))
	node.add_child(li)
	# 吊线
	var cord := _box(node, _porch_at(r, nrm, side, 0.0, back - 0.07, 0.02),
		Vector3(0.012, 0.12, 0.012), Color("6a4d34"))
	cord.rotation = Vector3.ZERO


## 棚子内部的局部坐标：u 沿门面横向，y 高度，out 沿门朝向（-0.30 贴墙，+0.30 外沿）
static func _porch_at(r: Rect2, nrm: Vector3, side: Vector3, u: float, y: float,
		out: float) -> Vector3:
	var cx: float = r.position.x + r.size.x * 0.5
	var cz: float = r.position.y + r.size.y * 0.5
	return Vector3(cx, y, cz) + side * u + nrm * out


static func _exposed(city: GridCity, g: Vector2i, layer: int) -> Array:
	var out: Array = []
	if not city.side_covered(g, layer, 0, -1):
		out.append(Vector3(0, 0, -1))
	if not city.side_covered(g, layer, 0, 1):
		out.append(Vector3(0, 0, 1))
	if not city.side_covered(g, layer, -1, 0):
		out.append(Vector3(-1, 0, 0))
	if not city.side_covered(g, layer, 1, 0):
		out.append(Vector3(1, 0, 0))
	return out


## 这一侧相邻的格子上有没有别的房子（没有 = 可以在外面挂东西）
static func _neighbor_free(city: GridCity, g: Vector2i, nrm: Vector3) -> bool:
	var nb := g + Vector2i(int(nrm.x), int(nrm.z))
	return not city.cells.has(nb)


static func _face_width(r: Rect2, nrm: Vector3) -> float:
	return r.size.x if absf(nrm.z) > 0.5 else r.size.y


## 墙面上的一个点：u 沿墙面水平偏移，v 高出本层地面，out 朝法线外推
static func _on_face(r: Rect2, layer: int, nrm: Vector3, u: float, v: float,
		out_off: float) -> Vector3:
	var cx: float = r.position.x + r.size.x * 0.5
	var cz: float = r.position.y + r.size.y * 0.5
	var y: float = float(layer) * FLOOR_H + v
	if absf(nrm.z) > 0.5:
		return Vector3(cx + u, y, cz + nrm.z * (r.size.y * 0.5 + out_off))
	return Vector3(cx + nrm.x * (r.size.x * 0.5 + out_off), y, cz + u)


static func _size_for(nrm: Vector3, w: float, h: float, t: float) -> Vector3:
	if absf(nrm.z) > 0.5:
		return Vector3(w, h, t)
	return Vector3(t, h, w)


static func _door(node: Node3D, r: Rect2, layer: int, nrm: Vector3, pal: Dictionary,
		rng: DeterministicRNG, lit: bool, room_out: bool,
		with_canopy: bool = true) -> void:
	var dw := 0.32
	var dh := 0.50
	var out := 0.13 if room_out else 0.075
	var trim: Color = WOOD
	var leaf: Color = (pal["dark"] as Color).lerp(WOOD, 0.45)

	# 门框
	_box(node, _on_face(r, layer, nrm, 0, dh * 0.5 + 0.01, 0.02),
		_size_for(nrm, dw + 0.07, dh + 0.06, 0.03), trim)
	# 门板
	_box(node, _on_face(r, layer, nrm, 0, dh * 0.5 + 0.01, 0.035),
		_size_for(nrm, dw, dh, 0.02), leaf)
	# 门把手
	_box(node, _on_face(r, layer, nrm, dw * 0.28, dh * 0.5 - 0.01, 0.05),
		_size_for(nrm, 0.03, 0.03, 0.02), Color("d9b866"))

	# 雨棚：薄木板 + 两根斜撑（撑子要露出来，否则整块板像悬空的搁板）
	# 商铺不装雨棚 —— 那个位置要留给招牌，不然两者叠在一起。
	if not with_canopy:
		_shop_step(node, r, layer, nrm, dw, dh, out)
		_shop_door_lamp(node, r, layer, nrm, dw, dh, lit)
		return

	var canopy_y: float = dh + 0.085
	var canopy := _box(node, _on_face(r, layer, nrm, 0, canopy_y, out * 0.50),
		_size_for(nrm, dw + 0.22, 0.020, out * 0.92), Color("9c7a55"), false)
	if absf(nrm.z) > 0.5:
		canopy.rotation.x = 0.16 * nrm.z
	else:
		canopy.rotation.z = -0.16 * nrm.x
	for side in [-1.0, 1.0]:
		var br := _box(node, _on_face(r, layer, nrm, side * (dw * 0.5 + 0.055),
			canopy_y - 0.062, out * 0.42),
			_size_for(nrm, 0.022, 0.17, 0.022), WOOD_DARK, false)
		if absf(nrm.z) > 0.5:
			br.rotation.x = 0.58 * nrm.z
		else:
			br.rotation.z = -0.58 * nrm.x

	# 门前两级石阶
	_box(node, _on_face(r, layer, nrm, 0, 0.035, out * 0.5),
		_size_for(nrm, dw + 0.18, 0.055, out), STONE)
	_box(node, _on_face(r, layer, nrm, 0, 0.088, out * 0.22),
		_size_for(nrm, dw + 0.10, 0.045, out * 0.46), STONE.lightened(0.08))

	# 门旁壁灯（屋子褪色了，灯也就不亮了）
	var lx: float = -dw * 0.5 - 0.10
	_box(node, _on_face(r, layer, nrm, lx, dh * 0.5 + 0.06, 0.03),
		_size_for(nrm, 0.045, 0.07, 0.045), WOOD_DARK)
	var lamp := SphereMesh.new()
	lamp.radius = 0.026
	lamp.height = 0.05
	var lmi := MeshInstance3D.new()
	lmi.mesh = lamp
	lmi.position = _on_face(r, layer, nrm, lx, dh * 0.5 + 0.045, 0.06)
	lmi.material_override = GhibliStyle.glow(Color("ffe6a6")) if lit else \
		GhibliStyle.flat(Color("cfc2a0"))
	node.add_child(lmi)

	# 门口两盆花（吉卜力的门口很少是空的）
	for side in [-1.0, 1.0]:
		var px: float = side * (dw * 0.5 + 0.10)
		var pot := CylinderMesh.new()
		pot.top_radius = 0.042
		pot.bottom_radius = 0.032
		pot.height = 0.07
		var pi := MeshInstance3D.new()
		pi.mesh = pot
		pi.position = _on_face(r, layer, nrm, px, 0.035, out * 0.55)
		pi.material_override = GhibliStyle.flat(Color("b8705a"))
		node.add_child(pi)
		var bloom := SphereMesh.new()
		bloom.radius = 0.045
		bloom.height = 0.055
		var bi := MeshInstance3D.new()
		bi.mesh = bloom
		bi.position = _on_face(r, layer, nrm, px, 0.10, out * 0.55)
		bi.material_override = GhibliStyle.flat(
			[Color("7fa863"), Color("8fb571")][rng.range_int(0, 2)])
		node.add_child(bi)


## 返回这扇窗的 u（横向位置）：木筋要据此决定"这一面能不能放斜撑"。
static func _window(node: Node3D, r: Rect2, layer: int, nrm: Vector3, pal: Dictionary,
		rng: DeterministicRNG, lit: bool, u_force: float = NAN) -> float:
	var ww := 0.26
	var wh := 0.29
	var v: float = FLOOR_H * 0.47
	var w: float = _face_width(r, nrm)
	var u: float = u_force if not is_nan(u_force) else (
		rng.range_float(-w * 0.5 + 0.24, w * 0.5 - 0.24) if w > 0.6 else 0.0)
	var round: bool = (pal["main"] as Color).r > 0.8 and rng.next_float() < 0.42

	if round:
		# 圆窗：木框要厚一点，再加十字窗棂，否则远看就是墙上一块奶油色圆饼
		var cyl := CylinderMesh.new()
		cyl.top_radius = ww * 0.54
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.03
		cyl.radial_segments = 14
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.position = _on_face(r, layer, nrm, u, v, 0.020)
		mi.quaternion = Quaternion(Vector3.UP, nrm)
		mi.material_override = GhibliStyle.frame_material(WOOD_DARK)
		node.add_child(mi)

		var g := CylinderMesh.new()
		g.top_radius = ww * 0.36
		g.bottom_radius = g.top_radius
		g.height = 0.02
		g.radial_segments = 14
		var gi := MeshInstance3D.new()
		gi.mesh = g
		gi.position = _on_face(r, layer, nrm, u, v, 0.036)
		gi.quaternion = Quaternion(Vector3.UP, nrm)
		gi.material_override = GhibliStyle.glow(GLASS) if lit else GhibliStyle.flat(
			Color("cdbf9c"))
		node.add_child(gi)

		# 十字窗棂
		_box(node, _on_face(r, layer, nrm, u, v, 0.044),
			_size_for(nrm, 0.014, ww * 0.74, 0.010), WOOD_DARK)
		_box(node, _on_face(r, layer, nrm, u, v, 0.044),
			_size_for(nrm, ww * 0.74, 0.014, 0.010), WOOD_DARK)
		# 窗台小托
		_box(node, _on_face(r, layer, nrm, u, v - ww * 0.52, 0.022),
			_size_for(nrm, ww * 0.90, 0.024, 0.045), STONE)
		if lit:
			_window_light(node, r, layer, nrm, u, v, ww * 0.92, ww * 0.92)
		return u

	# 洞口暗面：先"挖"一个洞，窗才不像贴在墙上的贴纸
	_box(node, _on_face(r, layer, nrm, u, v, 0.008),
		_size_for(nrm, ww + 0.02, wh + 0.02, 0.012), Color("6b5f4e"))
	# 玻璃：贴在洞口里，不要凸出窗框 —— 否则整扇窗会被读成一块小白板
	_box(node, _on_face(r, layer, nrm, u, v, 0.018),
		_size_for(nrm, ww, wh, 0.010), Color("f7e4ab"), lit)
	# 窗框拆成四根边条（不是一个整块），玻璃才露得出来
	var fb := 0.030
	_box(node, _on_face(r, layer, nrm, u - (ww * 0.5 + fb * 0.5), v, 0.020),
		_size_for(nrm, fb, wh + fb * 2.0, 0.024), WOOD)
	_box(node, _on_face(r, layer, nrm, u + (ww * 0.5 + fb * 0.5), v, 0.020),
		_size_for(nrm, fb, wh + fb * 2.0, 0.024), WOOD)
	_box(node, _on_face(r, layer, nrm, u, v + wh * 0.5 + fb * 0.5, 0.020),
		_size_for(nrm, ww + fb * 2.0, fb, 0.024), WOOD)
	_box(node, _on_face(r, layer, nrm, u, v - wh * 0.5 - fb * 0.5, 0.020),
		_size_for(nrm, ww + fb * 2.0, fb, 0.024), WOOD)
	# 十字窗棂
	_box(node, _on_face(r, layer, nrm, u, v, 0.024),
		_size_for(nrm, 0.014, wh, 0.012), WOOD_DARK)
	_box(node, _on_face(r, layer, nrm, u, v, 0.024),
		_size_for(nrm, ww, 0.014, 0.012), WOOD_DARK)
	# 窗台：贴着墙根的薄板，别做成搁板
	_box(node, _on_face(r, layer, nrm, u, v - wh * 0.5 - fb - 0.010, 0.020),
		_size_for(nrm, ww + 0.13, 0.028, 0.055), STONE)
	if lit:
		_window_light(node, r, layer, nrm, u, v, ww, wh)

	# 百叶窗：两侧各一片，窗就不只是一个洞
	if rng.next_float() < 0.34:
		for s in [-1.0, 1.0]:
			_box(node, _on_face(r, layer, nrm, u + s * (ww * 0.5 + fb + 0.030), v, 0.016),
				_size_for(nrm, ww * 0.62, wh + 0.04, 0.018),
				WOOD.lerp(Color("6f8a72"), 0.45))

	# 花箱 + 三朵花（吉卜力几乎每扇窗都有）
	if rng.next_float() < 0.60:
		var by: float = v - wh * 0.5 - 0.088
		_box(node, _on_face(r, layer, nrm, u, by, 0.055),
			_size_for(nrm, ww + 0.10, 0.065, 0.090), WOOD_DARK)
		for i in 3:
			var fu: float = u + (float(i) - 1.0) * 0.055
			var hc: Color = [Color("e88fa2"), Color("f0c86a"), Color("b9a0d8")][
				rng.range_int(0, 3)]
			var petal := SphereMesh.new()
			petal.radius = 0.024
			petal.height = 0.030
			var pmi := MeshInstance3D.new()
			pmi.mesh = petal
			pmi.position = _on_face(r, layer, nrm, fu, by + 0.050, 0.055)
			pmi.material_override = GhibliStyle.flat(hc)
			node.add_child(pmi)
	return u


## 窗光：夜里一块亮着的玻璃只是"亮"，不是"光"。
## 光要漏到墙上、落到地上，才读作一个光源 —— 路灯之所以像光源，
## 靠的也是脚下那圈被照亮的地面。
## 两片加色渐变：一片贴着墙在窗口外围晕一圈，一片落在地面上。
static func _window_light(node: Node3D, r: Rect2, layer: int, nrm: Vector3,
		u: float, v: float, ww: float, wh: float) -> void:
	var mat := GhibliStyle.light_pool_material()
	var halo := MeshInstance3D.new()
	halo.mesh = GhibliStyle.glow_patch(ww * 1.55, wh * 1.50, "xy",
		Color(1.0, 0.84, 0.54, 0.72), 18, true)
	halo.position = _on_face(r, layer, nrm, u, v, 0.056)
	halo.quaternion = GhibliStyle.face_quat(nrm)
	halo.material_override = mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(halo)

	# 地面光斑只给一层楼：二层的窗本来就照不到地，硬加会像地上一块浮着的亮斑
	if layer != 0:
		return
	# 贴着墙根、小而暖：太大太淡会变成地上一团发白的雾，反而不像光
	var foot := _on_face(r, layer, nrm, u, 0.0, 0.0) + nrm * 0.19
	var pool := MeshInstance3D.new()
	pool.mesh = GhibliStyle.glow_patch(0.27, 0.22, "xz",
		Color(1.0, 0.72, 0.36, 0.58), 18)
	pool.position = Vector3(foot.x, 0.0165, foot.z)
	pool.material_override = mat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(pool)


## 出窗：凸出墙面的小盒子，三个面都是玻璃
static func _bay(node: Node3D, r: Rect2, layer: int, nrm: Vector3, pal: Dictionary,
		lit: bool) -> void:
	var v: float = FLOOR_H * 0.46
	var out := 0.09
	if not lit:
		return
	_box(node, _on_face(r, layer, nrm, 0, v, out * 0.5),
		_size_for(nrm, 0.34, 0.30, out), (pal["light"] as Color).lerp(WALL_LEAN, 0.3))
	_box(node, _on_face(r, layer, nrm, 0, v, out + 0.005),
		_size_for(nrm, 0.24, 0.20, 0.012), GLASS, true)
	# 小盖板
	_box(node, _on_face(r, layer, nrm, 0, v + 0.17, out * 0.6),
		_size_for(nrm, 0.38, 0.03, out * 1.2), WOOD_DARK)


## `wins`：{ 法线: [窗心 u, ...] } —— 这一层这一面开了哪些窗（门按 u=0 记）。
## 木筋要照着它让路：以前竖筋固定落在 u=0，斜撑又从 u=0 斜出去，
## 墙中间只要有一扇窗，就被"一竖一斜"切了个十字（用户截图）。
static func _timber(node: Node3D, r: Rect2, layer: int, sides: Array,
		rng: DeterministicRNG, wins: Dictionary = {}) -> void:
	for nrm in sides:
		var v: Vector3 = nrm
		if v.y != 0:
			continue
		var w: float = _face_width(r, nrm)
		var timber: Color = Color("6d4f36")
		var cols: Array = wins.get(nrm, [])
		# 竖向木筋改成**两根角柱**，站在墙的两端 —— 那里永远是墙角，
		# 不会撞上任何窗；正中那根去掉（它正是压在窗玻璃上的那根）。
		for s in [-1.0, 1.0]:
			_box(node, _on_face(r, layer, v, s * (w * 0.5 - 0.028), FLOOR_H * 0.5, 0.014),
				_size_for(v, 0.052, FLOOR_H - 0.02, 0.023), timber, false)
		# 顶部横梁
		_box(node, _on_face(r, layer, v, 0, FLOOR_H - 0.04, 0.014),
			_size_for(v, w, 0.05, 0.024), timber, false)
		# 底部横梁
		_box(node, _on_face(r, layer, v, 0, 0.045, 0.014),
			_size_for(v, w, 0.05, 0.024), timber, false)
		# 这一面有窗 / 有门：斜撑一根都不放。
		# 半木结构的斜撑是"从墙心斜到墙角"的，而窗也常开在墙心 —— 两者必然打架。
		# 与其算半天让斜撑绕过窗（一格墙才 0.9 宽，绕不开），不如让有窗的墙
		# 保持干净：角柱 + 上下横梁已经够读出"半木"了，侧墙（多数没窗）照旧有斜撑。
		if not cols.is_empty():
			continue

		# 斜撑：一根从底梁斜上来、顶在竖筋与顶梁交点上的木条。
		#
		# 以前是"把一根木条绕自己的中心转 0.55 弧度"：两头都悬在墙中间、
		# 谁也够不着，玩家截图里那根斜杆和竖杆差了半根木头，完全没接上。
		# 现在按两个**真实的落点**算：脚踩在底梁上，头顶在竖筋顶端，
		# 长度和角度都从这两点推出来 —— 一头插进梁里、一头插进柱里，
		# 不管是俯视还是侧看，接缝都在木头里面。
		var top_v: float = FLOOR_H - 0.04
		var foot_v: float = 0.045
		var rise: float = top_v - foot_v
		var run: float = minf(w * 0.42, 0.36)
		var ang: float = atan2(run, rise)
		var blen: float = sqrt(run * run + rise * rise) + 0.045
		for s2 in [-1.0, 1.0]:
			# 只在一边装：两面都装会变成规规矩矩的 "A"，少一点手搭的随意
			if s2 > 0.0 and rng.next_float() < 0.35:
				continue
			var brace := _box(node,
				_on_face(r, layer, v, s2 * run * 0.5, (top_v + foot_v) * 0.5, 0.016),
				_size_for(v, 0.042, blen, 0.022), timber, false)
			if absf(v.z) > 0.5:
				brace.rotation.z = s2 * ang
			else:
				brace.rotation.x = -s2 * ang


## 外挂木楼梯：实心踏步（不靠旋转，怎么摆都不会歪）
static func _stairs(node: Node3D, r: Rect2, layer: int, nrm: Vector3,
		rng: DeterministicRNG) -> void:
	var w: float = _face_width(r, nrm)
	if w < 0.85:
		return
	var steps := 6
	var run := 0.155
	var deep := 0.26
	# 楼梯居中：以前从墙左沿 +0.09 起，一级一格，最后一级连同立柱一起
	# 伸到墙角外面（截图里那根"孤零零悬着"的立杆就是它）。居中之后
	# 两端各只超出墙角一公分多，看着是"梯子搭在墙上"，不是"梯子飞出去"。
	var u0: float = -run * float(steps) * 0.5
	var wood: Color = WOOD.lightened(0.06).lerp(WOOD_DARK, rng.next_float() * 0.45)

	# 每一级踏步上盖一层雪（雪天才显示）：楼梯是"地板"的一部分，
	# 雪天只有屋顶白、楼梯还是原色，一眼就假。
	var snow_h := Node3D.new()
	snow_h.name = "SNOW_stairs"
	snow_h.visible = false
	node.add_child(snow_h)

	for i in steps:
		var h: float = FLOOR_H * float(i + 1) / float(steps)
		var u: float = u0 + run * float(i) + run * 0.5
		_box(node, _on_face(r, layer, nrm, u, h * 0.5, deep * 0.5 + 0.01),
			_size_for(nrm, run + 0.012, h, deep), wood.lightened(0.05 * float(i % 2)))
		var sc := _box(snow_h, _on_face(r, layer, nrm, u, h + 0.012, deep * 0.5 + 0.01),
			_size_for(nrm, run + 0.006, 0.026, deep - 0.01), COLOR_SNOW, false)

	# 立柱 + 斜扶手
	var u_end: float = u0 + run * float(steps)
	var post_h := 0.62
	_box(node, _on_face(r, layer, nrm, u0 + 0.02, post_h * 0.5, deep + 0.03),
		_size_for(nrm, 0.05, post_h, 0.05), WOOD_DARK, false)
	_box(node, _on_face(r, layer, nrm, u_end - 0.02, FLOOR_H + post_h * 0.5, deep + 0.03),
		_size_for(nrm, 0.05, post_h, 0.05), WOOD_DARK, false)

	# 扶手：长度必须是**斜边**，不是踏面总长。
	#
	# 这里以前写的是 `total + 0.06`（= 0.99），而两根立柱的顶一个在 (u0, 0.62)、
	# 一个在 (u_end, 1.57)，两点之间是 1.33 —— 扶手短了 0.34，两头各空一截，
	# 悬在立柱旁边怎么都对不上（用户第三次截图指的就是这个）。
	# 现在长度由两个落点直接算出来，两头再各多给 25mm，埋进立柱里。
	var total := run * float(steps)
	var diag: float = sqrt(total * total + FLOOR_H * FLOOR_H)
	var rail := _box(node, _on_face(r, layer, nrm, u0 + total * 0.5,
		FLOOR_H * 0.5 + post_h, deep + 0.03),
		_size_for(nrm, diag + 0.05, 0.055, 0.055), WOOD_DARK, false)
	var ang := atan2(FLOOR_H, total)
	# u 始终沿 +X（法线朝 ±Z）或 +Z（法线朝 ±X）增长，倾斜方向与法线无关
	if absf(nrm.z) > 0.5:
		rail.rotation.z = ang
	else:
		rail.rotation.x = -ang


## 院里的一根晾衣绳：两根木杆站在墙外，绳子拉过去，挂三块布。
## 只在墙外没有邻居的一侧出现，所以不会插进别人家。
static func _clothesline(node: Node3D, r: Rect2, layer: int, nrm: Vector3,
		rng: DeterministicRNG) -> void:
	var w: float = _face_width(r, nrm)
	if w < 0.7:
		return
	var out := 0.23
	var span: float = w * 0.62
	var hy := 1.08
	for s in [-1.0, 1.0]:
		_box(node, _on_face(r, layer, nrm, s * span * 0.5, hy * 0.5, out),
			_size_for(nrm, 0.030, hy, 0.030), WOOD_DARK, false)
	_box(node, _on_face(r, layer, nrm, 0, hy, out),
		_size_for(nrm, span, 0.008, 0.008), Color("e9e1cc"), false)
	var cloth := [Color("f4ead2"), Color("e3b3ab"), Color("bed3e2"), Color("cfdcb8")]
	for i in 3:
		var u: float = (float(i) - 1.0) * span * 0.28 + rng.range_float(-0.02, 0.02)
		var col: Color = cloth[rng.range_int(0, cloth.size())]
		var ch := rng.range_float(0.20, 0.30)
		_box(node, _on_face(r, layer, nrm, u, hy - ch * 0.5 - 0.01, out),
			_size_for(nrm, 0.14, ch, 0.012), col, false)


## 爬藤：贴着墙的一串小叶。早先用球串，近看像一排绿网球，
## 现在改成薄片叶片左右摊开，远看才是"一面爬满的墙"。
static func _vine(node: Node3D, r: Rect2, layer: int, nrm: Vector3, layers: int,
		rng: DeterministicRNG) -> void:
	var w: float = _face_width(r, nrm)
	var u0: float = (w * 0.5 - 0.10) * (1.0 if rng.next_float() < 0.5 else -1.0)
	var total: float = float(layers) * FLOOR_H * rng.range_float(0.62, 1.0)
	var n := maxi(6, int(total / 0.105))
	var base_c := Color("678f55").lerp(Color("8fb573"), rng.next_float())
	for i in n:
		var t := float(i) / float(n - 1)
		var vv: float = 0.08 + total * t
		var u: float = u0 + sin(t * 5.0 + 0.7) * 0.15 - t * 0.10 * signf(u0)
		var leaf := _box(node, _on_face(r, layer, nrm, u, vv, 0.014),
			_size_for(nrm, 0.085, 0.058, 0.010),
			base_c.lerp(Color("a3c184"), t * 0.35), false)
		var ang := 0.62 * (1.0 if i % 2 == 0 else -1.0) + rng.range_float(-0.18, 0.18)
		if absf(nrm.z) > 0.5:
			leaf.rotation.z = ang
		else:
			leaf.rotation.x = ang


static func _chimney(node: Node3D, x: float, y: float, z: float, pal: Dictionary) -> void:
	# 高度必须高过屋脊，否则烟囱被埋在瓦里，只露出一个小盖，
	# 远看像屋顶上长了个瓶口。
	var h := 0.62
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.068
	cyl.bottom_radius = 0.084
	cyl.height = h
	cyl.radial_segments = 12
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.position = Vector3(x, y + h * 0.5, z)
	mi.material_override = GhibliStyle.flat(STONE.darkened(0.12))
	node.add_child(mi)

	# 砖砌肩：和屋面交接的地方要有个墩子，烟囱才像"长"在屋顶上
	_box(node, Vector3(x, y + 0.26, z), Vector3(0.20, 0.10, 0.20),
		(pal["dark"] as Color).lerp(STONE, 0.5), false)

	# 烟囱帽
	var cap := CylinderMesh.new()
	cap.top_radius = 0.082
	cap.bottom_radius = 0.094
	cap.height = 0.040
	cap.radial_segments = 12
	var ci := MeshInstance3D.new()
	ci.mesh = cap
	ci.position = Vector3(x, y + h + 0.018, z)
	ci.material_override = GhibliStyle.flat(Color("7d7263"))
	node.add_child(ci)

	# 帽下一道砖带
	var band := CylinderMesh.new()
	band.top_radius = 0.090
	band.bottom_radius = 0.094
	band.height = 0.05
	band.radial_segments = 12
	var bi := MeshInstance3D.new()
	bi.mesh = band
	bi.position = Vector3(x, y + h - 0.045, z)
	bi.material_override = GhibliStyle.flat((pal["dark"] as Color).lerp(STONE, 0.5))
	node.add_child(bi)


## 老虎窗：必须真的坐在坡面上。
## 早先的版本把盒子摆在檐口上方，于是每栋房顶上都蹲了一只鸟屋 ——
## 现在改由屋顶传进来 span/depth/h，按坡度算出该点的屋面高度，把盒子埋进去半截。
static func _dormers(root: Node3D, span: float, depth: float, h: float, along_x: bool,
		single: bool, pal: Dictionary, rng: DeterministicRNG) -> void:
	var half: float = depth * 0.5
	if half < 0.42:
		return
	var spots: Array = []
	if single:
		if force_dormer or rng.next_float() < 0.62:
			spots.append(0.0)
	elif span > 1.65:
		var k: int = maxi(1, int(span / 1.45))
		for i in k:
			if force_dormer or rng.next_float() < 0.58:
				spots.append((float(i) + 0.5) / float(k) * span - span * 0.5)
	if spots.is_empty():
		return

	var dn := Node3D.new()
	dn.name = "Dormers"
	if not along_x:
		# 屋脊横着时整组转 90°，内部一律按"脊沿 X、坡朝 -Z"来摆
		dn.rotation_degrees = Vector3(0, 90, 0)
	root.add_child(dn)

	for u in spots:
		var a: float = half * 0.36          # 从屋脊往檐口走 36% 的坡长
		var ys: float = h * (1.0 - a / half)  # 该处的屋面高度（局部坐标）
		_dormer_one(dn, u, ys, a, pal, rng)


## 老虎窗：从"屋顶上蹲了个鸟屋"改成"屋顶上开出来的一间小阁楼"。
##
## 上一版的两个坑：
##   ① 盒子只埋 0.11，可屋面是斜的 —— 靠屋脊那侧被瓦埋住，靠檐口那侧却翘在
##     瓦面上方，底下露出一道黑缝；
##   ② 顶上两片斜板之间没封三角山墙，从斜上方看进去是个**镂空的洞**。
##
## 现在：盒子埋到 0.30（前后都穿过瓦面，缝就没有了），屋顶改成一整块
## **单坡板**，前檐挑出去一点，后半截直接钻进主屋面 —— 也就是真老虎窗的
## 做法（小屋面插进大屋面里），没有三角口，也就不可能镂空。
static func _dormer_one(parent: Node3D, u: float, ys: float, a: float,
		pal: Dictionary, rng: DeterministicRNG) -> void:
	var bw := 0.34
	var bh := 0.60
	var bd := 0.30
	# 再往檐口挪一点：小屋脊屋面的后山墙不能越过屋脊，否则会在另一面坡上露一块板
	var cz := -a - 0.06
	var wall: Color = (pal["light"] as Color).lerp(WALL_LEAN, 0.26)
	var roof_c: Color = (pal["main"] as Color).lerp(pal["dark"] as Color, 0.30)

	# 主体：实心盒，整块埋进大屋面，只露出上半截
	_box(parent, Vector3(u, ys - 0.04, cz), Vector3(bw, bh, bd), wall)
	# 墙角的两根小立柱（没有它，盒子读起来像一块贴上去的板）
	for sx in [-1.0, 1.0]:
		_box(parent, Vector3(u + sx * (bw * 0.5 - 0.008), ys + 0.03,
			cz - bd * 0.5 + 0.020), Vector3(0.028, 0.40, 0.028), WOOD)

	# 小屋面：**封闭的三棱柱**（脊垂直于大屋脊，从前檐伸进大屋面）。
	# 上一版是一块斜板，斜板两端永远是敞开的三角口 —— 那就是"镂空"的来源。
	# 檐口落在 y=+0.24，略低于墙顶 +0.26，两者咬住，接缝处不可能漏。
	_prism_gable(parent, Vector3(u, ys + 0.320, cz - 0.010),
		bw + 0.070, 0.160, bd + 0.060, roof_c.darkened(0.14))
	# 屋脊上一道薄脊瓦，读作"这间屋子有自己的顶"
	_box(parent, Vector3(u, ys + 0.404, cz - 0.010),
		Vector3(0.034, 0.024, bd + 0.070), roof_c.darkened(0.30))

	# 雪天积雪：小阁楼自己的双坡顶也得盖白。
	# 以前只有主屋顶那张 SNOW_roof，阁楼屋顶照样露着蓝瓦 —— 雪里看着像
	# "屋顶上一层雪、屋顶上那间屋子没下雪"（用户截图）。这里照主屋顶的做法
	# 单独压两张白片，名字以 SNOW_ 开头，跟着 Weather.apply_snow 一起开关。
	var dc := Vector3(u, ys + 0.320, cz - 0.010)
	var dhw: float = (bw + 0.070) * 0.5
	var dhh: float = 0.160 * 0.5
	var dhd: float = (bd + 0.060) * 0.5
	var dsnow := SurfaceTool.new()
	dsnow.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var nrm: Vector3 = Vector3(side * 0.160, dhw, 0).normalized()
		var off: Vector3 = nrm * 0.014
		var t0 := 0.12                       # 檐口留一线，雪才像压在瓦上
		var ex: float = side * dhw * (1.0 - t0)
		var ey: float = -dhh + 0.160 * t0
		var ez: float = dhd - 0.006
		if side < 0.0:
			_quad(dsnow, dc + Vector3(ex, ey, -ez) + off,
				dc + Vector3(0, dhh, -ez) + off,
				dc + Vector3(0, dhh, ez) + off,
				dc + Vector3(ex, ey, ez) + off, nrm, COLOR_SNOW)
		else:
			_quad(dsnow, dc + Vector3(0, dhh, -ez) + off,
				dc + Vector3(ex, ey, -ez) + off,
				dc + Vector3(ex, ey, ez) + off,
				dc + Vector3(0, dhh, ez) + off, nrm, COLOR_SNOW)
	var dsnow_mi := MeshInstance3D.new()
	dsnow_mi.name = "SNOW_dormer"
	dsnow_mi.mesh = dsnow.commit()
	dsnow_mi.material_override = GhibliStyle.flat(COLOR_SNOW)
	dsnow_mi.visible = false
	dsnow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dsnow_mi)

	# 正面小窗（朝 -Z，也就是朝檐口/画面）
	var wz: float = cz - bd * 0.5 - 0.008
	var wy: float = ys + 0.118
	_box(parent, Vector3(u, wy, wz), Vector3(0.198, 0.198, 0.024), WOOD)
	_box(parent, Vector3(u, wy, wz - 0.010), Vector3(0.148, 0.148, 0.016), GLASS, true)
	_box(parent, Vector3(u, wy, wz - 0.016), Vector3(0.017, 0.148, 0.010), WOOD_DARK)
	_box(parent, Vector3(u, wy, wz - 0.016), Vector3(0.148, 0.017, 0.010), WOOD_DARK)
	# 窗台
	_box(parent, Vector3(u, wy - 0.115, wz - 0.014), Vector3(0.228, 0.026, 0.058), STONE)


## 封闭的双坡小屋面：一个三棱柱（左右两坡 + 前后山墙三角 + 底面）。
## 用双面顶点色材质，绕序写反了也不会凭空消失。
static func _prism_gable(parent: Node3D, c: Vector3, w: float, h: float, d: float,
		col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = w * 0.5
	var hd: float = d * 0.5
	var y0: float = -h * 0.5
	var y1: float = h * 0.5
	var apex_l := Vector3(-hw, y0, 0)
	var apex_r := Vector3(hw, y0, 0)
	var ridge := Vector3(0, y1, 0)
	# 左右两坡
	_quad(st, c + Vector3(apex_l.x, y0, -hd), c + Vector3(0, y1, -hd),
		c + Vector3(0, y1, hd), c + Vector3(apex_l.x, y0, hd),
		Vector3(-h, hw, 0).normalized(), col)
	_quad(st, c + Vector3(0, y1, -hd), c + Vector3(apex_r.x, y0, -hd),
		c + Vector3(apex_r.x, y0, hd), c + Vector3(0, y1, hd),
		Vector3(h, hw, 0).normalized(), col)
	# 前后山墙（把两个三角口封死）
	_tri(st, c + Vector3(apex_l.x, y0, -hd), c + Vector3(apex_r.x, y0, -hd),
		c + Vector3(0, y1, -hd), Vector3(0, 0, -1), col)
	_tri(st, c + Vector3(apex_r.x, y0, hd), c + Vector3(apex_l.x, y0, hd),
		c + Vector3(0, y1, hd), Vector3(0, 0, 1), col)
	# 底面（从下方看也不透）
	_quad(st, c + Vector3(apex_l.x, y0, -hd), c + Vector3(apex_r.x, y0, -hd),
		c + Vector3(apex_r.x, y0, hd), c + Vector3(apex_l.x, y0, hd),
		Vector3.DOWN, col.darkened(0.18))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.decor_material()
	parent.add_child(mi)


# --------------------------------------------------------------------------
# 学校：占四格的功能建筑
# --------------------------------------------------------------------------

## 四格怎么分（锚点 g 是 x、z 都最小的那一格）：
##   ┌──────┬──────┐
##   │ 主楼  │主楼+钟楼│
##   ├──────┼──────┤
##   │ 操场  │ 操场  │
##   └──────┴──────┘
##
## 为什么不用常规的房子管线：常规管线是"一格一栋"，而学校本来就是
## 四格连成的一整个院子 —— 主楼横跨两格、操场占两格，只有整块一起画
## 才不会出现"两栋教学楼中间多一道墙"。
static func _school(node: Node3D, city: GridCity, g: Vector2i,
		pal: Dictionary, vit: float) -> void:
	var half := GridCity.CELL * 0.5
	var c00 := city.world_pos(g)                    # 主楼左格
	var c10 := city.world_pos(g + Vector2i(1, 0))   # 主楼右格（钟楼在这一格）
	var c01 := city.world_pos(g + Vector2i(0, 1))
	var c11 := city.world_pos(g + Vector2i(1, 1))

	var wall := _wall_base(pal, vit)
	var roof_c := _roof_base(pal, vit)
	var light_c: Color = roof_c.lerp(Color("f6ecd6"), 0.34)
	var dark_c: Color = roof_c.darkened(0.20)
	var stone := Color("c9bda9")
	var cream := Color("f4ecd8")

	# ---------------- 主楼：横跨两格 ----------------
	var bw := GridCity.CELL * 2.0 - 0.10            # 2.20
	var bd := GridCity.CELL - 0.10                  # 1.05
	var bx: float = (c00.x + c10.x) * 0.5
	var bz: float = c00.z
	var h := 1.46                                   # 两层教室
	_box(node, Vector3(bx, 0.045, bz), Vector3(bw + 0.08, 0.09, bd + 0.08), stone)
	_box(node, Vector3(bx, 0.09 + h * 0.5, bz), Vector3(bw, h, bd), wall)
	# 楼层腰线 + 檐下一条奶白压边，两层才读得出来
	_box(node, Vector3(bx, 0.09 + h * 0.52, bz), Vector3(bw + 0.03, 0.045, bd + 0.03),
		light_c)
	_box(node, Vector3(bx, 0.09 + h - 0.03, bz), Vector3(bw + 0.04, 0.05, bd + 0.04),
		cream)

	# 窗：两排四扇 × 两层，**前后两面都有**。
	# 只开 -z 那一面的时候，操场上（+z）看到的是一整片大白墙 —— 用户截图里就是那面墙。
	var dx: float = c10.x                              # 钟楼 / 大门那一列
	var lit := vit > 0.52
	_school_halos.clear()                              # 每次重建换一批光晕
	var glass_mat := _school_glass_mat()
	var win_w := 0.26
	for sz in [-1.0, 1.0]:
		var off: float = float(sz)
		var face_z: float = bz + off * (bd * 0.5 + 0.008)
		var glass_z: float = bz + off * (bd * 0.5 + 0.016)
		var halo_z: float = bz + off * (bd * 0.5 + 0.034)
		for row in 2:
			var wy: float = 0.09 + 0.36 + float(row) * 0.62
			for i in 4:
				var wx: float = bx - bw * 0.5 + 0.20 + float(i) * (bw - 0.40) / 3.0
				_box(node, Vector3(wx, wy, face_z),
					Vector3(win_w + 0.05, 0.34 + 0.05, 0.02), cream)
				# 玻璃单独挂一块：用学校专属的那份材质，才能 22:00 单独熄灯
				_box_m(node, Vector3(wx, wy, glass_z),
					Vector3(win_w, 0.34, 0.022), glass_mat)
				# 夜里：玻璃自己发光之外，再贴一层暖光晕（和民居窗同一个材质，
				# 白天它是透明的，天黑了才亮）
				if lit:
					var halo := MeshInstance3D.new()
					halo.mesh = GhibliStyle.glow_patch(win_w * 1.7, 0.34 * 1.7, "xy",
						Color(1.0, 0.84, 0.54, 0.62), 16, true)
					halo.position = Vector3(wx, wy, halo_z)
					halo.quaternion = GhibliStyle.face_quat(Vector3(0.0, 0.0, off))
					halo.material_override = GhibliStyle.light_pool_material()
					halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					halo.set_meta("no_merge", true)     # 熄灯时要单独开关，别合进静态批次
					node.add_child(halo)
					_school_halos.append(halo)
	# 两侧山墙也开两扇：镜头贴着纸边斜看过去时，侧面不是一块死墙
	for sx in [-1.0, 1.0]:
		for row in 2:
			var sy: float = 0.09 + 0.36 + float(row) * 0.62
			var sxx: float = bx + float(sx) * (bw * 0.5 + 0.008)
			_box(node, Vector3(sxx, sy, bz),
				Vector3(0.02, 0.34 + 0.05, win_w + 0.05), cream)
			_box_m(node, Vector3(sxx + float(sx) * 0.008, sy, bz),
				Vector3(0.02, 0.34, win_w), glass_mat)
	# 门：正反各一扇 —— 操场那一面是学生进出的正门，背面那扇通后廊
	for sz2 in [-1.0, 1.0]:
		var dzz: float = bz - float(sz2) * (bd * 0.5 + 0.012)
		var dz2: float = bz - float(sz2) * (bd * 0.5 + 0.022)
		_box(node, Vector3(dx, 0.09 + 0.24, dzz),
			Vector3(0.34, 0.48, 0.025), cream)
		_box(node, Vector3(dx, 0.09 + 0.22, dz2),
			Vector3(0.26, 0.44, 0.02), WOOD_DARK)

	# 屋顶：整栋一片坡顶（沿用常规的瓦片管线，省得再写一套）
	var roof_root := Node3D.new()
	roof_root.name = "SchoolRoof"
	roof_root.position = Vector3(bx, 0.09 + h, bz)
	node.add_child(roof_root)
	_build_gable(roof_root, bw + 2.0 * ROOF_OVER, bd + 2.0 * ROOF_OVER, 0.50, true,
		roof_c, light_c, dark_c)

	# ---------------- 钟楼 ----------------
	var tw := 0.40
	var top_y := 0.09 + 2.42
	_box(node, Vector3(dx, 0.09 + (top_y - 0.09) * 0.5, bz),
		Vector3(tw, top_y - 0.09, tw), wall)
	_box(node, Vector3(dx, 0.09 + (top_y - 0.09) * 0.5, bz),
		Vector3(tw + 0.02, 0.06, tw + 0.02), cream).position.y = top_y - 0.10
	# 钟面：正反两面各一只，读书的人从哪边看都看得见
	for s in [-1.0, 1.0]:
		var face := CylinderMesh.new()
		face.top_radius = 0.105
		face.bottom_radius = 0.105
		face.height = 0.018
		face.radial_segments = 20
		var fi := MeshInstance3D.new()
		fi.mesh = face
		fi.rotation_degrees = Vector3(90, 0, 0)
		fi.position = Vector3(dx, top_y - 0.42, bz + float(s) * (tw * 0.5 + 0.004))
		fi.material_override = GhibliStyle.flat(cream)
		node.add_child(fi)
		var rim := CylinderMesh.new()
		rim.top_radius = 0.118
		rim.bottom_radius = 0.118
		rim.height = 0.010
		rim.radial_segments = 20
		var ri := MeshInstance3D.new()
		ri.mesh = rim
		ri.rotation_degrees = Vector3(90, 0, 0)
		ri.position = Vector3(dx, top_y - 0.42, bz + float(s) * (tw * 0.5 + 0.002))
		ri.material_override = GhibliStyle.flat(dark_c)
		node.add_child(ri)
		# 指针：一长一短，指到十点十分（读起来像"学校"而不是"仪表面板"）
		for k in 2:
			var hand_len: float = 0.072 if k == 0 else 0.048
			var ang: float = -0.9 if k == 0 else 1.2
			var hb := _box(node,
				Vector3(dx + sin(ang) * hand_len * 0.5 * float(s),
					top_y - 0.42 + cos(ang) * hand_len * 0.5,
					bz + float(s) * (tw * 0.5 + 0.014)),
				Vector3(0.012, hand_len, 0.006), dark_c)
			hb.rotation_degrees.z = -rad_to_deg(ang) * float(s)
	# 钟楼顶：小四坡 + 尖顶
	var cap := Node3D.new()
	cap.position = Vector3(dx, top_y, bz)
	node.add_child(cap)
	_build_gable(cap, tw + 0.16, tw + 0.16, 0.22, true, roof_c, light_c, dark_c)
	var spire := CylinderMesh.new()
	spire.top_radius = 0.004
	spire.bottom_radius = 0.030
	spire.height = 0.20
	spire.radial_segments = 10
	var si := MeshInstance3D.new()
	si.mesh = spire
	si.position = Vector3(dx, top_y + 0.30, bz)
	si.material_override = GhibliStyle.flat(dark_c)
	node.add_child(si)
	var knob := SphereMesh.new()
	knob.radius = 0.026
	knob.height = 0.052
	var ki := MeshInstance3D.new()
	ki.mesh = knob
	ki.position = Vector3(dx, top_y + 0.41, bz)
	ki.material_override = GhibliStyle.flat(roof_c)
	node.add_child(ki)

	# ---------------- 操场：两格，铺沙 + 边线 ----------------
	var pw := GridCity.CELL * 2.0 - 0.06
	var pz: float = (c01.z + c11.z) * 0.5
	var px: float = (c01.x + c11.x) * 0.5
	_box(node, Vector3(px, 0.010, pz), Vector3(pw, 0.020, GridCity.CELL - 0.06),
		Color("d8c8a4"))
	# 白边线：四条细长条，一眼认出这是"场地"而不是一块空地
	var line_c := Color("f6f1e2")
	_box(node, Vector3(px, 0.024, pz - (GridCity.CELL - 0.06) * 0.5 + 0.05),
		Vector3(pw - 0.10, 0.008, 0.025), line_c)
	_box(node, Vector3(px, 0.024, pz + (GridCity.CELL - 0.06) * 0.5 - 0.05),
		Vector3(pw - 0.10, 0.008, 0.025), line_c)
	_box(node, Vector3(px - (pw - 0.10) * 0.5, 0.024, pz),
		Vector3(0.025, 0.008, GridCity.CELL - 0.16), line_c)
	_box(node, Vector3(px + (pw - 0.10) * 0.5, 0.024, pz),
		Vector3(0.025, 0.008, GridCity.CELL - 0.16), line_c)
	# 中场线
	_box(node, Vector3(px, 0.024, pz), Vector3(0.022, 0.008, GridCity.CELL - 0.16),
		line_c)

	# 篮球架（立在操场右端）
	var hoop_x: float = px + pw * 0.5 - 0.16
	var pole := CylinderMesh.new()
	pole.top_radius = 0.022
	pole.bottom_radius = 0.030
	pole.height = 1.15
	pole.radial_segments = 10
	var pi := MeshInstance3D.new()
	pi.mesh = pole
	pi.position = Vector3(hoop_x, 0.575, pz)
	pi.material_override = GhibliStyle.flat(dark_c)
	node.add_child(pi)
	_box(node, Vector3(hoop_x, 1.02, pz - 0.10), Vector3(0.02, 0.02, 0.20), dark_c)
	_box(node, Vector3(hoop_x, 1.06, pz - 0.22), Vector3(0.30, 0.20, 0.025), cream)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.070
	ring.outer_radius = 0.092
	ring.rings = 10
	ring.ring_segments = 6
	var ri2 := MeshInstance3D.new()
	ri2.mesh = ring
	ri2.position = Vector3(hoop_x, 0.94, pz - 0.30)
	ri2.material_override = GhibliStyle.flat(Color("d07033"))
	node.add_child(ri2)
	# 篮网：两圈更细的环，远看就是一圈"网"
	var net := CylinderMesh.new()
	net.top_radius = 0.088
	net.bottom_radius = 0.060
	net.height = 0.10
	net.radial_segments = 12
	net.cap_top = false
	net.cap_bottom = false
	var ni := MeshInstance3D.new()
	ni.mesh = net
	ni.position = Vector3(hoop_x, 0.89, pz - 0.30)
	var nm := GhibliStyle.flat(cream)
	nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nm.albedo_color.a = 0.55
	nm.cull_mode = BaseMaterial3D.CULL_DISABLED
	ni.material_override = nm
	node.add_child(ni)

	# 长凳两张（操场靠镜头这一侧）
	for i in 2:
		var bxp: float = px - 0.34 + float(i) * 0.68
		var byp: float = pz + (GridCity.CELL - 0.06) * 0.5 - 0.13
		_box(node, Vector3(bxp, 0.10, byp), Vector3(0.34, 0.030, 0.11), WOOD)
		for s2 in [-1.0, 1.0]:
			_box(node, Vector3(bxp + float(s2) * 0.13, 0.05, byp),
				Vector3(0.030, 0.10, 0.09), WOOD_DARK)

	# 旗杆：操场左端一根，顶上挂一面小旗
	var fx: float = px - pw * 0.5 + 0.14
	var fpole := CylinderMesh.new()
	fpole.top_radius = 0.010
	fpole.bottom_radius = 0.014
	fpole.height = 1.30
	fpole.radial_segments = 8
	var fpi := MeshInstance3D.new()
	fpi.mesh = fpole
	fpi.position = Vector3(fx, 0.65, pz)
	fpi.material_override = GhibliStyle.flat(Color("b9b3a4"))
	node.add_child(fpi)
	_box(node, Vector3(fx + 0.11, 1.18, pz), Vector3(0.22, 0.14, 0.008),
		Color("c8544a"))


# --------------------------------------------------------------------------
# 捕鱼小屋：朝湖那一侧的钓鱼木平台
# --------------------------------------------------------------------------

## 一堆木板钉出来的小平台，伸到水面上，上面放一个水桶、两根弯鱼竿。
## 面积按格算是三分之一左右 —— 够站一个人，不够显得像"第二个房子"。
static func _fishing_deck(node: Node3D, city: GridCity, g: Vector2i) -> void:
	# 朝哪边伸：先找水最多的那一面
	var best := Vector2i(0, 1)
	var best_n := -1
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var n: int = 3 if city.in_lake(g + d) else 0
		# 再看再远一格，湖通常不会正好贴着一格
		if n == 0 and city.in_lake(g + d + d):
			n = 1
		if n > best_n:
			best_n = n
			best = d
	if best_n < 0:
		return
	var c := city.world_pos(g)
	var out := Vector3(float(best.x), 0.0, float(best.y))
	var side := Vector3(out.z, 0.0, -out.x)
	var half := GridCity.CELL * 0.5
	# 平台的"内边"贴着房子那一面，往外伸 0.40（约三分之一格）
	var inner: float = half - 0.03
	var reach := 0.42
	var wide := 0.74
	var mid: Vector3 = c + out * (inner + reach * 0.5)
	var top_y := 0.16

	# 支柱：四根打进水里
	for i in 2:
		for j in 2:
			var px: float = (float(i) - 0.5) * (wide - 0.10)
			var pz: float = (float(j) - 0.5) * (reach - 0.08)
			var post := Vector3(mid + side * px + out * pz)
			_deck_post(node, post, top_y)
	# 板面：六条木板，一条一条错开一点颜色，缝里能看见水
	var planks := 6
	for k in planks:
		var t: float = (float(k) + 0.5) / float(planks) - 0.5
		var pc: Color = WOOD.lerp(WOOD_DARK, 0.10 + 0.22 * absf(t))
		var pl := _box(node, mid + out * (t * reach) + Vector3(0, top_y, 0),
			Vector3(wide, 0.028, reach / float(planks) - 0.012), pc)
		pl.rotation.y = atan2(out.x, out.z)
	# 两颗钉在外沿的短桩（系鱼线用的那种）
	for s in [-1.0, 1.0]:
		_box(node, mid + side * (float(s) * (wide * 0.5 - 0.06)) + out * (reach * 0.42)
			+ Vector3(0, top_y + 0.06, 0), Vector3(0.035, 0.12, 0.035), WOOD_DARK)
	# 水桶：一个开口的铁皮桶
	var bucket := CylinderMesh.new()
	bucket.top_radius = 0.062
	bucket.bottom_radius = 0.050
	bucket.height = 0.115
	bucket.radial_segments = 12
	bucket.cap_top = false
	var bi := MeshInstance3D.new()
	bi.mesh = bucket
	bi.position = mid + side * (-wide * 0.26) + Vector3(0, top_y + 0.058, 0)
	bi.material_override = GhibliStyle.flat(Color("7d8f8b"))
	node.add_child(bi)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.058
	rim.outer_radius = 0.068
	rim.rings = 10
	rim.ring_segments = 5
	var bri := MeshInstance3D.new()
	bri.mesh = rim
	bri.position = bi.position + Vector3(0, 0.058, 0)
	bri.material_override = GhibliStyle.flat(Color("5f6e6a"))
	node.add_child(bri)
	# 两根弯鱼竿：插在平台外沿的两个角上，竿身先立起来、梢头再往水面垂下去。
	# 这样看过去是"两根被鱼线拽弯的竿"，而不是两根横在台上的棍子。
	var rod_y := top_y + 0.02
	for i in 2:
		var s: float = -1.0 if i == 0 else 1.0
		var base: Vector3 = mid + side * (s * (wide * 0.5 - 0.11)) \
			+ out * (reach * 0.30) + Vector3(0, rod_y, 0)
		var up := Vector3(0, 1, 0)
		var ang := 0.46 + float(i) * 0.06
		var d1: Vector3 = (out * sin(ang) + up * cos(ang)).normalized()
		var ang2 := 1.02 + float(i) * 0.06
		var d2: Vector3 = (out * sin(ang2) + up * cos(ang2)).normalized()
		# 插竿的小木架，别让竿子凭空浮着
		_box(node, base + Vector3(0, 0.035, 0), Vector3(0.045, 0.07, 0.045), WOOD_DARK)
		var seg1 := CylinderMesh.new()
		seg1.top_radius = 0.006
		seg1.bottom_radius = 0.011
		seg1.height = 0.38
		seg1.radial_segments = 6
		var s1 := MeshInstance3D.new()
		s1.mesh = seg1
		# 圆柱默认沿 y 轴：把 y 轴旋到 d1 上就是这根竿的姿态
		s1.transform = Transform3D(Basis(Quaternion(up, d1)), base + d1 * 0.19)
		s1.material_override = GhibliStyle.flat(Color("8a7250"))
		node.add_child(s1)
		var tip_at: Vector3 = base + d1 * 0.38
		var seg2 := CylinderMesh.new()
		seg2.top_radius = 0.0025
		seg2.bottom_radius = 0.006
		seg2.height = 0.28
		seg2.radial_segments = 6
		var s2 := MeshInstance3D.new()
		s2.mesh = seg2
		s2.transform = Transform3D(Basis(Quaternion(up, d2)), tip_at + d2 * 0.14)
		s2.material_override = GhibliStyle.flat(Color("9a8259"))
		node.add_child(s2)


static func _deck_post(node: Node3D, at: Vector3, top_y: float) -> void:
	var post := CylinderMesh.new()
	post.top_radius = 0.024
	post.bottom_radius = 0.028
	post.height = top_y + 0.30
	post.radial_segments = 8
	var pi := MeshInstance3D.new()
	pi.mesh = post
	pi.position = Vector3(at.x, (top_y + 0.30) * 0.5 - 0.30, at.z)
	pi.material_override = GhibliStyle.flat(WOOD_DARK)
	node.add_child(pi)


# --------------------------------------------------------------------------
# 接地阴影：让房子"压"在纸上，这是微缩感的重要线索
# --------------------------------------------------------------------------

static func _add_ground_shadow(node: Node3D, city: GridCity, cells: Array) -> void:
	for g in cells:
		var gv: Vector2i = g
		var r: Rect2 = city.foot_rect(gv)
		var quad := PlaneMesh.new()
		quad.size = Vector2(r.size.x + 0.03, r.size.y + 0.03)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.position = Vector3(r.position.x + r.size.x * 0.5, 0.006,
			r.position.y + r.size.y * 0.5)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.34, 0.29, 0.23, 0.17)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)


# --------------------------------------------------------------------------
# 几何工具
# --------------------------------------------------------------------------

## 三角形的缠绕方向决定正反面：Godot 以**顺时针**为正面，也就是
## cross(b-a, c-a) 必须指向表面内侧（与朝外法线相反）。绕反的那一片会被
## cull_back 整片剔掉 —— 屋顶的坡面就曾经这样整片消失，看起来"屋顶是空的"。
## 这里按朝外法线自动纠向，避免再犯。
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		nrm: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(nrm) > 0.0:
		var t := b
		b = d
		d = t
	_v(st, a, nrm, col)
	_v(st, b, nrm, col)
	_v(st, c, nrm, col)
	_v(st, a, nrm, col)
	_v(st, c, nrm, col)
	_v(st, d, nrm, col)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		nrm: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(nrm) > 0.0:
		var t := b
		b = c
		c = t
	_v(st, a, nrm, col)
	_v(st, b, nrm, col)
	_v(st, c, nrm, col)


static func _v(st: SurfaceTool, p: Vector3, nrm: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_normal(nrm)
	st.add_vertex(p)


static func _quad_box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	# 一个只有顶面和四个侧面的小方块（屋脊用）
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var p := center
	_quad(st, p + Vector3(-hx, hy, -hz), p + Vector3(-hx, hy, hz),
		p + Vector3(hx, hy, hz), p + Vector3(hx, hy, -hz), Vector3.UP, col)
	_quad(st, p + Vector3(hx, hy, -hz), p + Vector3(hx, hy, hz),
		p + Vector3(hx, -hy, hz), p + Vector3(hx, -hy, -hz), Vector3.RIGHT, col)
	_quad(st, p + Vector3(-hx, hy, hz), p + Vector3(-hx, hy, -hz),
		p + Vector3(-hx, -hy, -hz), p + Vector3(-hx, -hy, hz), Vector3.LEFT, col)
	_quad(st, p + Vector3(-hx, hy, hz), p + Vector3(hx, hy, hz),
		p + Vector3(hx, -hy, hz), p + Vector3(-hx, -hy, hz), Vector3.BACK, col)
	_quad(st, p + Vector3(hx, hy, -hz), p + Vector3(-hx, hy, -hz),
		p + Vector3(-hx, -hy, -hz), p + Vector3(hx, -hy, -hz), Vector3.FORWARD, col)


static func _box(node: Node3D, pos: Vector3, size: Vector3, col: Color,
		glow: bool = false) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.position = pos
	mi.material_override = GhibliStyle.glow(col) if glow else GhibliStyle.flat(col)
	node.add_child(mi)
	return mi


## 同 _box，但材质由调用方给（学校的窗玻璃要一份专属材质，才能单独熄灯）
static func _box_m(node: Node3D, pos: Vector3, size: Vector3,
		mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.position = pos
	mi.material_override = mat
	node.add_child(mi)
	return mi


# --------------------------------------------------------------------------
# 学校的窗灯：17:30 亮、22:00 熄（用户："学校晚上十点之后熄灯"）
#
# 全城的窗共用 GhibliStyle 那个按颜色缓存的发光材质 —— 它是"整座镇一起亮 /
# 一起暗"，学校没法单独关。所以学校这几扇窗用一份 duplicate 出来的专属材质，
# 由 main 每次上光时按钟点调 set_school_lights()。
# --------------------------------------------------------------------------

static var _school_glass: StandardMaterial3D
static var _school_halos: Array = []


static func _school_glass_mat() -> StandardMaterial3D:
	if _school_glass == null:
		_school_glass = GhibliStyle.glow(GLASS).duplicate()
		_school_glass.emission_energy_multiplier = 1.55
	return _school_glass


static func set_school_lights(on: bool) -> void:
	if _school_glass != null:
		# 只关发光，不改颜色：熄灯之后那几扇窗就是"没点亮"的玻璃，
		# 和白天看到的一样 —— 改暗反而像把窗封死了。
		_school_glass.emission_energy_multiplier = 1.55 if on else 0.0
	for h in _school_halos:
		if is_instance_valid(h):
			h.visible = on


## 现在学校的窗灯是亮着的吗（自检用）
static func school_lights_on() -> bool:
	return _school_glass != null and _school_glass.emission_energy_multiplier > 0.05


# --------------------------------------------------------------------------
# 三格 L 形公共建筑：邮局 / 警察局 / 医院 / 消防局（12-23）
#
# 用户："警察局，邮局，医院，消防站……怎么不是三格的，其中一格放汽车。"
# 三格 = 转角锚点 A + 主楼第二格 B（A+R）+ 车位格 P（A+前向 d）。
# 主楼两格一起画成一整块 2.20 × 1.05 的楼（与学校主楼同宽同深），
# 车位格不砌墙，只铺停车垫 + 一辆行业色公车。所有尺寸/颜色按
# design/art-bible/civic-buildings-visual-spec.md，坐标原点 = 主楼中心，
# 局部 -Z 朝街、+X 从 A 指向 B（A 在 x=-0.575，B 在 x=+0.575）。
# 行业固定色（不再吃心情色）—— 楼是镇子的地标，远看要认得出是哪一栋。
# --------------------------------------------------------------------------

const CIVIC_BLINK := preload("res://scripts/rendering/decor_blink.gd")


static func _civic_l(node: Node3D, city: GridCity, a: Vector2i, kind: String,
		_pal: Dictionary, vit: float) -> void:
	var info: Dictionary = city.civic_l.get(a, {})
	var d: Vector2i = info.get("d", city.facing_at(a))
	var r := Vector2i(-d.y, d.x)
	var root := Node3D.new()
	root.name = "CivicL"
	var xa := Vector3(float(r.x), 0.0, float(r.y))
	var za := Vector3(-float(d.x), 0.0, -float(d.y))
	root.transform = Transform3D(Basis(xa, Vector3.UP, za),
		city.world_pos(a) + xa * (GridCity.CELL * 0.5))
	node.add_child(root)

	var pal := BuildingCatalog.palette(kind)
	var wall := _wall_base(pal, vit)
	var roof_c := _roof_base(pal, vit)
	var light_c: Color = roof_c.lerp(Color("f6ecd6"), 0.34)
	var dark_c: Color = roof_c.darkened(0.18)
	var stone := Color("c9bda9")
	var stone_lt := Color("d6ccba")
	var cream := Color("f4ecd8")
	var wood := Color("a97a5b")
	var wood_dk := Color("8a6248")
	var lit := vit > 0.52

	# ---------------- 主楼壳体：横跨 A、B 两格的一整块 ----------------
	_box(root, Vector3(0, 0.045, 0), Vector3(2.26, 0.09, 1.11), stone)
	_box(root, Vector3(0, 0.088, 0), Vector3(2.27, 0.018, 1.12), stone_lt)
	_box(root, Vector3(0, 0.80, 0), Vector3(2.20, 1.42, 1.05), wall)
	# 墙脚压暗一圈基座带（沿用 _build_shell 的做法）
	_box(root, Vector3(0, 0.145, 0), Vector3(2.21, 0.07, 1.06), wall.darkened(0.30))
	# 檐口奶白压边
	_box(root, Vector3(0, 1.475, 0), Vector3(2.24, 0.05, 1.09), cream)
	# 屋顶：整片坡顶（脊沿长轴），复用瓦片管线，自带雪盖节点
	var roof_root := Node3D.new()
	roof_root.name = "CivicRoof"
	roof_root.position = Vector3(0, 1.51, 0)
	root.add_child(roof_root)
	_build_gable(roof_root, 2.316, 1.166, 0.46, true, roof_c, light_c, dark_c)

	# 两端山墙各一扇小方窗（侧面不是死墙）
	for sx in [-1.0, 1.0]:
		var wx: float = float(sx) * 1.10
		_box(root, Vector3(wx + float(sx) * 0.015, 0.86, 0),
			Vector3(0.050, 0.315, 0.315), wood)
		_box_m(root, Vector3(wx + float(sx) * 0.008, 0.86, 0),
			Vector3(0.028, 0.24, 0.24),
			GhibliStyle.glow(Color("f7e4ab")) if lit else GhibliStyle.flat(Color("cfd3c8")))

	# 正门（B 格 x=+0.575）：门板 / 台阶 / 门头小雨棚与落地柱子 / 门灯
	_civic_door(root, 0.575, wood_dk, dark_c, kind, lit)

	match kind:
		"post":
			_civic_post(root, lit, wood, wood_dk)
		"police":
			_civic_police(root, lit, wood)
		"hospital":
			_civic_hospital(root, wood, lit)
		"fire":
			_civic_fire(root)

	# v16：四栋公共建筑补上成排窗户（此前只有 A 正面一扇大窗，侧墙/背墙看着像没窗的盒子）
	#   正面高处 / 背面 / 两端山墙全部开窗，夜里按 lit 透暖光。
	for wx in [-0.92, 0.92]:
		_civic_panel_window(root, Vector3(wx, 1.17, -0.525), Vector3(0, 0, -1),
			0.24, 0.20, wood, Color("f7e4ab"), lit)
	for wx in [-0.72, 0.0, 0.72]:
		_civic_panel_window(root, Vector3(wx, 0.84, 0.525), Vector3(0, 0, 1),
			0.36, 0.38, wood, Color("f7e4ab"), lit)
	for sx in [-1.0, 1.0]:
		for wz in [-0.24, 0.24]:
			_civic_panel_window(root, Vector3(sx * 1.10, 0.86, wz),
				Vector3(sx, 0, 0), 0.32, 0.38, wood, Color("f7e4ab"), lit)

	# ---------------- 车位格（在 A 正前方） ----------------
	_civic_bay(root, kind)


## 正门：台阶两层 + 单门 / 医院双开玻璃门 + 门头小雨棚与落地柱子 + 门灯
static func _civic_door(root: Node3D, cx: float, frame_c: Color, panel_c: Color,
		kind: String, lit: bool) -> void:
	var zf := -0.525
	var stone := Color("c9bda9")
	var stone_lt := Color("d6ccba")
	_box(root, Vector3(cx, 0.028, zf - 0.17), Vector3(0.52, 0.055, 0.34), stone)
	_box(root, Vector3(cx, 0.022, zf - 0.40), Vector3(0.44, 0.045, 0.18), stone)
	if kind == "hospital":
		# 双开玻璃门 0.52 × 0.56：门框 + 两扇玻璃（医院夜里不熄灯）
		_box(root, Vector3(cx, 0.38, zf - 0.014), Vector3(0.60, 0.64, 0.036), frame_c)
		for sx in [-1.0, 1.0]:
			_box_m(root, Vector3(cx + float(sx) * 0.128, 0.38, zf - 0.034),
				Vector3(0.22, 0.50, 0.02), GhibliStyle.glow(Color("f7e4ab")))
		_box(root, Vector3(cx, 0.38, zf - 0.030), Vector3(0.040, 0.56, 0.03), frame_c)
		_box(root, Vector3(cx, 0.245, zf - 0.028), Vector3(0.54, 0.030, 0.03), frame_c)
		# 门楣小十字
		_box(root, Vector3(cx, 0.74, zf - 0.03), Vector3(0.10, 0.032, 0.03), Color("c23a31"))
		_box(root, Vector3(cx, 0.74, zf - 0.03), Vector3(0.032, 0.10, 0.03), Color("c23a31"))
	else:
		_box(root, Vector3(cx, 0.30, zf - 0.016), Vector3(0.42, 0.60, 0.03), frame_c)
		_box(root, Vector3(cx, 0.295, zf - 0.026), Vector3(0.34, 0.50, 0.03), panel_c)
		_box(root, Vector3(cx + 0.115, 0.30, zf - 0.044), Vector3(0.030, 0.030, 0.03), Color("d9b866"))

	# v16：门头小雨棚由两根**落地柱子**托住（以前只有斜撑，雨棚悬空、接不到柱子上）
	#   柱脚垫石墩、柱头托住雨棚底面，柱子位置与雨棚外沿对齐；四栋公共建筑统一。
	var canopy_y := 1.16
	var post_x := 0.27
	var post_z := zf - 0.24
	for sx in [-1.0, 1.0]:
		var px: float = cx + float(sx) * post_x
		_box(root, Vector3(px, 0.045, post_z), Vector3(0.115, 0.070, 0.115), stone_lt)
		_box(root, Vector3(px, 0.565, post_z), Vector3(0.072, 1.050, 0.072),
			frame_c.darkened(0.04))
		_box(root, Vector3(px, 1.105, post_z), Vector3(0.098, 0.060, 0.098), stone)
		# 柱头与墙面之间一小段横托，读作"棚子真的架在柱子上"
		_box(root, Vector3(px, 1.095, post_z + 0.11), Vector3(0.050, 0.050, 0.16),
			Color("8a6248"))
	# 雨棚木板：宽度跨过两根柱子，外沿和柱子对齐，整块板压在柱头上
	_box(root, Vector3(cx, canopy_y + 0.018, zf - 0.16), Vector3(0.72, 0.040, 0.36),
		Color("9c7a55"))
	_box(root, Vector3(cx, canopy_y - 0.006, zf - 0.16), Vector3(0.64, 0.022, 0.28),
		Color("8a6248"))
	# 雨棚下暖色门灯（挂在两根柱子之间靠墙一侧）
	_civic_ball(root, Vector3(cx, canopy_y - 0.085, zf - 0.12), 0.030,
		Color("ffe6a6") if lit else Color("cfc2a0"), 10, lit)


## 公共建筑通用小窗：在墙面中心点画木框 + 玻璃（可按 lit 透暖光；nrm 指向墙外）
static func _civic_panel_window(root: Node3D, wall: Vector3, nrm: Vector3,
		w: float, h: float, frame_c: Color, glass_c: Color, glow_on: bool) -> void:
	var fw := 0.030
	var ax := absf(nrm.z) > 0.5
	var out: Vector3 = wall + nrm * 0.014
	var top: Vector3 = out + Vector3(0, h * 0.5 + fw * 0.5, 0)
	var bot: Vector3 = out - Vector3(0, h * 0.5 + fw * 0.5, 0)
	if ax:
		_box(root, top, Vector3(w + fw * 2.0, fw, 0.036), frame_c)
		_box(root, bot, Vector3(w + fw * 2.0, fw, 0.036), frame_c)
		for sx in [-1.0, 1.0]:
			_box(root, out + Vector3(float(sx) * (w * 0.5 + fw * 0.5), 0, 0),
				Vector3(fw, h, 0.036), frame_c)
		_box(root, out + Vector3(0, 0, -float(nrm.z) * 0.012),
			Vector3(0.018, h, 0.020), frame_c)
		if glow_on:
			_box_m(root, out + nrm * 0.010, Vector3(w, h, 0.020),
				GhibliStyle.glow(glass_c))
		else:
			_box(root, out + nrm * 0.010, Vector3(w, h, 0.020), Color("cfd3c8"))
	else:
		_box(root, top, Vector3(0.036, fw, w + fw * 2.0), frame_c)
		_box(root, bot, Vector3(0.036, fw, w + fw * 2.0), frame_c)
		for sz in [-1.0, 1.0]:
			_box(root, out + Vector3(0, 0, float(sz) * (w * 0.5 + fw * 0.5)),
				Vector3(0.036, h, fw), frame_c)
		_box(root, out + Vector3(-float(nrm.x) * 0.012, 0, 0),
			Vector3(0.020, h, 0.018), frame_c)
		if glow_on:
			_box_m(root, out + nrm * 0.010, Vector3(0.020, h, w),
				GhibliStyle.glow(glass_c))
		else:
			_box(root, out + nrm * 0.010, Vector3(0.020, h, w), Color("cfd3c8"))

## A 格正面的功能大窗：木框四条 + 玻璃（亮灯时用 glow，夜里自动亮）
static func _civic_window_a(root: Node3D, cy: float, w: float, h: float,
		frame_c: Color, glass_c: Color, glow_on: bool) -> void:
	var cx := -0.575
	var zf := -0.525
	var fw := 0.035
	_box(root, Vector3(cx, cy + h * 0.5 + fw * 0.5, zf - 0.016),
		Vector3(w + fw * 2.0, fw, 0.04), frame_c)
	_box(root, Vector3(cx, cy - h * 0.5 - fw * 0.5, zf - 0.016),
		Vector3(w + fw * 2.0, fw, 0.04), frame_c)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(cx + float(sx) * (w * 0.5 + fw * 0.5), cy, zf - 0.016),
			Vector3(fw, h, 0.04), frame_c)
	if glow_on:
		_box_m(root, Vector3(cx, cy, zf - 0.022), Vector3(w, h, 0.024),
			GhibliStyle.glow(glass_c))
	else:
		_box(root, Vector3(cx, cy, zf - 0.022), Vector3(w, h, 0.024), Color("cfd3c8"))


# --------------------------------------------------------------------------
# 四栋楼的专属立面与屋顶标识
# --------------------------------------------------------------------------

static func _civic_post(root: Node3D, lit: bool, wood: Color, wood_dk: Color) -> void:
	var zf := -0.525
	var ink := Color("265039")
	var cream := Color("f8f2e3")
	# 柜台窗（A 正面）：0.58 × 0.40，窗心 y 0.60
	_civic_window_a(root, 0.60, 0.58, 0.40, wood, Color("f7e4ab"), lit)
	_box(root, Vector3(-0.575, 0.375, zf - 0.07), Vector3(0.66, 0.05, 0.10), wood_dk)
	_civic_ball(root, Vector3(-0.30, 0.42, zf - 0.085), 0.026, Color("d9b866"), 10, false)
	# 邮筒：红柱 + 绿顶 + 投信口（立在 A 格外角墙根，远离车位那一侧）
	var mb := Vector3(-1.00, 0.0, -0.62)
	_box(root, mb + Vector3(0, 0.015, 0), Vector3(0.16, 0.03, 0.16), Color("c9bda9"))
	_civic_cyl(root, mb + Vector3(0, 0.18, 0), 0.075, 0.075, 0.30, Color("b9503a"),
		Vector3.ZERO, false, 12)
	_civic_dome(root, mb + Vector3(0, 0.33, 0), 0.085, Color("3f7a55"), false, false)
	_box(root, mb + Vector3(0, 0.24, -0.072), Vector3(0.10, 0.022, 0.016), ink)

	# 屋顶大信封：跨屋脊、后仰 0.12（全镇唯一的"矩形 + V 折线"轮廓）
	var holder := Node3D.new()
	holder.position = Vector3(0, 2.02, 0)
	holder.rotation.x = 0.12
	root.add_child(holder)
	_box(holder, Vector3(0, 0, 0), Vector3(1.02, 0.64, 0.08), cream)
	for sy in [-1.0, 1.0]:
		_box(holder, Vector3(0, float(sy) * 0.3025, -0.05), Vector3(1.02, 0.035, 0.02), ink)
		_box(holder, Vector3(float(sy) * 0.4925, 0, -0.05), Vector3(0.035, 0.64, 0.02), ink)
	# 封口 V 折线：从左右上角斜到中心
	for sx in [-1.0, 1.0]:
		var fl := _box(holder, Vector3(0.255 * float(sx), 0.16, -0.056),
			Vector3(0.030, 0.31, 0.018), ink)
		fl.rotation.z = -1.01 * float(sx)
		var fl2 := _box(holder, Vector3(0.19 * float(sx), -0.15, -0.056),
			Vector3(0.026, 0.23, 0.016), Color("4e7a63"))
		fl2.rotation.z = 0.72 * float(sx)
	# 火漆印（凸出板面）
	_civic_cyl(holder, Vector3(0, -0.02, -0.092), 0.085, 0.085, 0.030, Color("b9503a"),
		Vector3(90, 0, 0), false, 12)
	# 两只托脚（下端埋进屋脊）
	for sx in [-1.0, 1.0]:
		_box(holder, Vector3(float(sx) * 0.34, -0.14, 0.02), Vector3(0.055, 0.40, 0.055), ink)
	# 夜间光晕：贴在信封正后方的柔光圈
	_civic_glow(holder, Vector3(0, 0, 0.07), 0.86, 0.56,
		Color(1.0, 0.86, 0.60, 0.55), true, Vector3(0, 0, -1))


static func _civic_police(root: Node3D, lit: bool, wood: Color) -> void:
	var zf := -0.525
	var gold := Color("e4bc58")
	var navy := Color("232d45")
	var whitish := Color("f8f2e3")
	# 值班窗（A 正面）+ 四根竖栅 + 窗台石
	_civic_window_a(root, 0.72, 0.52, 0.36, wood, Color("f7e4ab"), lit)
	for i in 4:
		var bx: float = -0.575 - 0.26 + (float(i) + 0.5) * 0.13
		_box(root, Vector3(bx, 0.72, zf - 0.040), Vector3(0.016, 0.30, 0.018), navy)
	_box(root, Vector3(-0.575, 0.51, zf - 0.06), Vector3(0.60, 0.035, 0.08), Color("c9bda9"))
	# 警用腰线（正面贯穿 2.20）
	_box(root, Vector3(0, 0.30, zf - 0.006), Vector3(2.20, 0.045, 0.02), Color("3c4a6b"))
	# 门口柱灯已改由 _civic_door 的落地门檐柱子 + 柱间暖灯承担（v16）

	# 大警徽：斜贴正面屋坡（沿坡面法线抬 0.035，不被车和雨棚挡住）
	var holder := Node3D.new()
	holder.rotation.x = 0.902
	holder.position = Vector3(-0.575, 1.721, -0.316) + Vector3(0.0, 0.784, -0.621) * 0.035
	root.add_child(holder)
	_box(holder, Vector3(0, 0, 0), Vector3(0.52, 0.58, 0.030), Color("4a3524"))
	_box(holder, Vector3(0, 0.10, -0.012), Vector3(0.46, 0.34, 0.035), gold)
	_box(holder, Vector3(0, -0.14, -0.012), Vector3(0.30, 0.20, 0.035), gold)
	var tip := _box(holder, Vector3(0, -0.275, -0.012), Vector3(0.14, 0.14, 0.035), gold)
	tip.rotation.z = PI * 0.25
	_box(holder, Vector3(0, 0.02, -0.030), Vector3(0.38, 0.42, 0.040), navy)
	# 五角星：5 枚菱形绕中心一圈 + 五道星芒
	for i in 5:
		var a: float = -PI * 0.5 + float(i) * TAU / 5.0
		var st := _box(holder, Vector3(cos(a) * 0.075, 0.03 + sin(a) * 0.075, -0.056),
			Vector3(0.070, 0.070, 0.014), whitish)
		st.rotation.z = PI * 0.25 + a
		var ray := _box(holder, Vector3(cos(a) * 0.040, 0.03 + sin(a) * 0.040, -0.058),
			Vector3(0.048, 0.032, 0.012), whitish)
		ray.rotation.z = a
	_box(holder, Vector3(0, 0.245, -0.012), Vector3(0.34, 0.045, 0.050), gold)
	_civic_glow(holder, Vector3(0, 0.02, -0.085), 0.72, 0.52,
		Color(1.0, 0.92, 0.72, 0.42), false, Vector3(0, 0, -1))


static func _civic_hospital(root: Node3D, wood: Color, _lit: bool = true) -> void:
	var zf := -0.525
	var red := Color("c23a31")
	var white := Color("f7f0e2")
	var border := Color("d8d2c4")
	var coral := Color("cf6a63")
	# 急诊窗（A 正面，恒亮 —— 医院夜里不熄灯）
	_civic_window_a(root, 0.74, 0.60, 0.42, wood, Color("f7e4ab"), true)
	# 窗下红白带（让开正门那一段）
	_box(root, Vector3(-0.40, 0.36, zf - 0.006), Vector3(1.36, 0.05, 0.02), white)
	_box(root, Vector3(-0.40, 0.31, zf - 0.008), Vector3(1.36, 0.03, 0.02), coral)
	_box(root, Vector3(1.00, 0.36, zf - 0.006), Vector3(0.18, 0.05, 0.02), white)
	_box(root, Vector3(1.00, 0.31, zf - 0.008), Vector3(0.18, 0.03, 0.02), coral)
	# 无障碍坡道（门前落下，约 1:5）+ 两侧矮护栏
	var ramp := _box(root, Vector3(0.575, 0.100, zf - 0.24), Vector3(0.48, 0.045, 0.44),
		Color("d6ccba"))
	ramp.rotation.x = -0.197
	for sx in [-1.0, 1.0]:
		var rail := _box(root, Vector3(0.575 + float(sx) * 0.245, 0.175, zf - 0.24),
			Vector3(0.030, 0.14, 0.44), wood)
		rail.rotation.x = -0.197
	# 长椅（B 门前右侧）
	_box(root, Vector3(0.92, 0.10, zf - 0.17), Vector3(0.30, 0.035, 0.11), wood)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.92 + float(sx) * 0.11, 0.05, zf - 0.17),
			Vector3(0.03, 0.10, 0.09), Color("8a6248"))
	# 台阶旁一盆绿植
	_civic_cyl(root, Vector3(0.30, 0.06, zf - 0.17), 0.045, 0.035, 0.10, Color("b8705a"),
		Vector3.ZERO, false, 8)
	_civic_dome(root, Vector3(0.30, 0.11, zf - 0.17), 0.055, Color("7fa863"), false, false)

	# 屋顶巨大红十字：白底板（四角圆角）+ 描边 + 发光十字，全镇第二高
	var holder := Node3D.new()
	holder.position = Vector3(0, 2.13, 0.02)
	holder.rotation.x = 0.06
	root.add_child(holder)
	_box(holder, Vector3(0, 0, 0), Vector3(0.96, 0.90, 0.06), white)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_civic_cyl(holder, Vector3(float(sx) * 0.42, float(sy) * 0.39, 0),
				0.06, 0.06, 0.06, white, Vector3(90, 0, 0), false, 12)
	for sy in [-1.0, 1.0]:
		_box(holder, Vector3(0, float(sy) * 0.435, -0.035), Vector3(0.90, 0.030, 0.02), border)
		_box(holder, Vector3(float(sy) * 0.465, 0, -0.035), Vector3(0.030, 0.90, 0.02), border)
	_box(holder, Vector3(0, 0, -0.065), Vector3(0.28, 0.68, 0.10), Color("f0574c"), true)
	_box(holder, Vector3(0, 0, -0.075), Vector3(0.68, 0.28, 0.10), Color("f0574c"), true)
	for sx in [-1.0, 1.0]:
		_box(holder, Vector3(float(sx) * 0.30, -0.28, 0.05), Vector3(0.06, 0.55, 0.06),
			Color("8a6248"))
	_civic_glow(holder, Vector3(0, 0, -0.13), 0.62, 0.62,
		Color(1.0, 0.42, 0.32, 0.30), true, Vector3(0, 0, -1))


static func _civic_fire(root: Node3D) -> void:
	var zf := -0.525
	var dred := Color("7a2a1f")
	var brass := Color("e0b04a")
	var amber := Color("f2c15a")
	var cream := Color("f4ecd8")
	var red := Color("c4452f")
	# 大卷帘门（A 正面，正对车位）：门扇 + 7 道横槽 + 深红门框 + 两盏琥珀小灯
	_box(root, Vector3(-0.575, 0.48, zf - 0.020), Vector3(0.76, 0.80, 0.030), Color("e8e2d2"))
	for i in 7:
		var gy: float = 0.165 + float(i) * 0.105
		_box(root, Vector3(-0.575, gy, zf - 0.038), Vector3(0.70, 0.014, 0.014), Color("b9b0a0"))
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(-0.575 + float(sx) * 0.4075, 0.48, zf - 0.030),
			Vector3(0.055, 0.86, 0.05), dred)
		_civic_ball(root, Vector3(-0.575 + float(sx) * 0.30, 0.945, zf - 0.06),
			0.026, amber, 10, true)
	_box(root, Vector3(-0.575, 0.91, zf - 0.030), Vector3(0.84, 0.06, 0.05), dred)

	# 门头牌（檐下、跨两格交界 x=0）：深红框 + 奶油牌 + 头盔剪影 + 火苗
	_box(root, Vector3(0, 1.18, zf - 0.0225), Vector3(0.98, 0.26, 0.045), dred)
	_box(root, Vector3(0, 1.18, zf - 0.026), Vector3(0.90, 0.20, 0.052), cream)
	_civic_dome(root, Vector3(-0.02, 1.168, zf - 0.055), 0.070, dred, false, false)
	_box(root, Vector3(-0.02, 1.160, zf - 0.055), Vector3(0.24, 0.030, 0.02), dred)
	_box(root, Vector3(-0.02, 1.190, zf - 0.072), Vector3(0.040, 0.060, 0.012), brass)
	for i in 2:
		var fx: float = -0.37 + float(i) * 0.085
		var fl := _box(root, Vector3(fx, 1.19 + float(i) * 0.012, zf - 0.056),
			Vector3(0.050, 0.090, 0.012), red)
		fl.rotation.z = 0.30 - float(i) * 0.58
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(float(sx) * 0.38, 1.30, zf - 0.045), Vector3(0.04, 0.06, 0.05),
			Color("8a6248"))

	# 屋脊铜钟（B 端 x=+0.62）：鼓座 + 钟体 + 顶钮（静音，不做摆动）
	_box(root, Vector3(0.62, 1.995, 0), Vector3(0.22, 0.05, 0.22), dred)
	_civic_dome(root, Vector3(0.62, 2.005, 0), 0.085, brass, false, false)
	_civic_ball(root, Vector3(0.62, 2.105, 0), 0.026, brass, 8, false)

	# 消防栓（B 格右侧墙根）
	var hyd := Vector3(1.04, 0, -0.66)
	_box(root, hyd + Vector3(0, 0.015, 0), Vector3(0.15, 0.03, 0.15), Color("b8ad9e"))
	_civic_cyl(root, hyd + Vector3(0, 0.15, 0), 0.055, 0.055, 0.24, red, Vector3.ZERO, false, 10)
	_civic_cyl(root, hyd + Vector3(-0.07, 0.18, 0), 0.030, 0.030, 0.07, red, Vector3(0, 0, 90), false, 8)
	_civic_cyl(root, hyd + Vector3(0.07, 0.18, 0), 0.030, 0.030, 0.07, red, Vector3(0, 0, 90), false, 8)
	_civic_dome(root, hyd + Vector3(0, 0.26, 0), 0.070, brass, false, false)


# --------------------------------------------------------------------------
# 车位格：地垫 / 白线 / 车轮挡 / 车
# --------------------------------------------------------------------------

static func _civic_bay(root: Node3D, kind: String) -> void:
	var lx := -0.575
	var lz := -1.15
	_box(root, Vector3(lx, 0.008, lz), Vector3(0.94, 0.012, 0.94), Color("c5bfc9"))
	_box(root, Vector3(lx, 0.018, lz), Vector3(0.86, 0.014, 0.86), Color("dcd6e0"))
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(lx + float(sx) * 0.40, 0.026, lz), Vector3(0.028, 0.010, 0.56),
			Color("f6f1e7"))
	_box(root, Vector3(lx, 0.036, -0.745), Vector3(0.44, 0.035, 0.055), Color("b8ad9e"))
	_civic_shadow(root, Vector3(lx, 0.026, lz), Vector2(0.42, 0.74))
	# 车辆：一律车头朝街（局部 -Z），读作"随时能开出去"
	var car := Node3D.new()
	car.position = Vector3(lx, 0.026, lz)
	root.add_child(car)
	match kind:
		"post":
			_civic_van_post(car)
		"police":
			_civic_sedan_police(car)
		"hospital":
			_civic_truck_hospital(car)
		"fire":
			_civic_truck_fire(car)


static func _civic_van_post(car: Node3D) -> void:
	var body := Color("3f7a55")
	var dark := Color("2c5a3e")
	var light := Color("5e9474")
	var cream := Color("ede6d2")
	var ink := Color("265039")
	var glass := Color("55636b")
	# 裙边 + 货厢（后段，比驾驶室高一截）+ 内缩顶盖
	_box(car, Vector3(0, 0.065, 0), Vector3(0.38, 0.05, 0.68), dark)
	_box(car, Vector3(0, 0.28, 0.16), Vector3(0.42, 0.32, 0.40), body)
	_box(car, Vector3(0, 0.445, 0.16), Vector3(0.38, 0.02, 0.36), light)
	# 两侧奶油侧板 + 侧板小信封（呼应屋顶大信封）
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.213, 0.29, 0.16), Vector3(0.012, 0.17, 0.30), cream)
		_box(car, Vector3(float(sx) * 0.221, 0.30, 0.16), Vector3(0.010, 0.065, 0.095), ink)
		for s2 in [-1.0, 1.0]:
			var fl := _box(car, Vector3(float(sx) * 0.227, 0.322, 0.16 + float(s2) * 0.022),
				Vector3(0.008, 0.054, 0.010), cream)
			fl.rotation_degrees.x = 35.0 * float(s2)
	# 驾驶室（前段，低一截）
	_box(car, Vector3(0, 0.25, -0.16), Vector3(0.42, 0.22, 0.38), body)
	_box(car, Vector3(0, 0.365, -0.16), Vector3(0.36, 0.02, 0.30), light)
	_box(car, Vector3(0, 0.30, -0.352), Vector3(0.34, 0.14, 0.018), glass)
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.212, 0.29, -0.19), Vector3(0.012, 0.12, 0.16), glass)
	_box(car, Vector3(0, 0.13, -0.365), Vector3(0.40, 0.05, 0.03), dark)
	_box(car, Vector3(0, 0.13, 0.365), Vector3(0.40, 0.05, 0.03), dark)
	_civic_headlights(car, 0.13, 0.22, -0.375)
	_civic_taillights(car, 0.14, 0.20, 0.372)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_civic_wheel(car, float(sx) * 0.185, float(sz) * 0.22, 0.052)


static func _civic_sedan_police(car: Node3D) -> void:
	var body := Color("4b7fbf")
	var dark := Color("31598f")
	var whitish := Color("f2efe4")
	var glass := Color("55636b")
	var navy := Color("232d45")
	_box(car, Vector3(0, 0.075, 0), Vector3(0.38, 0.05, 0.62), dark)
	_box(car, Vector3(0, 0.115, 0), Vector3(0.40, 0.08, 0.68), body)
	# 白腰线（贯穿车门）
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.203, 0.16, 0), Vector3(0.012, 0.045, 0.58), whitish)
	# 玻璃舱（整体偏后）+ 白车顶盖（内缩一圈）+ 前后挡风
	_box(car, Vector3(0, 0.1975, 0.02), Vector3(0.36, 0.085, 0.40), glass)
	_box(car, Vector3(0, 0.259, 0.02), Vector3(0.32, 0.018, 0.30), whitish)
	_box(car, Vector3(0, 0.20, -0.182), Vector3(0.30, 0.058, 0.012), glass.lightened(0.18))
	_box(car, Vector3(0, 0.20, 0.222), Vector3(0.30, 0.058, 0.012), glass.lightened(0.18))
	_box(car, Vector3(0, 0.11, -0.352), Vector3(0.38, 0.05, 0.03), dark)
	_box(car, Vector3(0, 0.11, 0.352), Vector3(0.38, 0.05, 0.03), dark)
	_civic_headlights(car, 0.13, 0.13, -0.345)
	_civic_taillights(car, 0.14, 0.14, 0.345)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_civic_wheel(car, float(sx) * 0.176, float(sz) * 0.21, 0.048)
	# 警灯条：底座 + 红方罩（右 / +X）+ 蓝圆透镜（左 / -X）+ 奶白隔条
	_box(car, Vector3(0, 0.292, 0.0), Vector3(0.26, 0.028, 0.085), navy)
	_box(car, Vector3(0.065, 0.326, 0.0), Vector3(0.115, 0.040, 0.075), Color("d9534a"), true)
	_civic_cyl(car, Vector3(-0.065, 0.326, 0.0), 0.040, 0.040, 0.075, Color("4c7fd0"),
		Vector3(90, 0, 0), true, 10)
	_box(car, Vector3(0, 0.324, 0.0), Vector3(0.012, 0.045, 0.080), whitish)
	# 红蓝光晕：两片 billboard 加色片，反相闪烁（全楼唯一会动的东西）
	for s in 2:
		var halo := MeshInstance3D.new()
		halo.name = "BlinkHalo"
		var tint := Color(1.0, 0.35, 0.28, 0.50) if s == 0 else Color(0.35, 0.55, 1.0, 0.50)
		halo.mesh = GhibliStyle.glow_patch(0.30 if s == 0 else 0.26, 0.22, "xy", tint, 16, false)
		halo.position = Vector3(0.065 if s == 0 else -0.065, 0.33, 0.0)
		halo.material_override = GhibliStyle.billboard_glow_material().duplicate()
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.set_script(CIVIC_BLINK)
		halo.set("period", 0.62)
		halo.set("phase", 0.0 if s == 0 else 0.31)
		halo.set("base_alpha", 0.50)
		car.add_child(halo)


static func _civic_truck_hospital(car: Node3D) -> void:
	var body := Color("f4f1e8")
	var dark := Color("c9c2b4")
	var red := Color("c23a31")
	var coral := Color("e06a5e")
	var glass := Color("55636b")
	_box(car, Vector3(0, 0.075, 0), Vector3(0.44, 0.05, 0.74), dark)
	# 驾驶室
	_box(car, Vector3(0, 0.29, -0.22), Vector3(0.44, 0.30, 0.34), body)
	_box(car, Vector3(0, 0.31, -0.392), Vector3(0.36, 0.16, 0.018), glass)
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.222, 0.31, -0.24), Vector3(0.012, 0.13, 0.15), glass)
	# 货厢 + 顶盖
	_box(car, Vector3(0, 0.31, 0.16), Vector3(0.46, 0.38, 0.46), body)
	_box(car, Vector3(0, 0.505, 0.16), Vector3(0.42, 0.02, 0.42), dark.lightened(0.35))
	# 侧面红腰线 + 侧板小十字
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.233, 0.22, 0.16), Vector3(0.012, 0.055, 0.44), coral)
		_box(car, Vector3(float(sx) * 0.236, 0.40, 0.16), Vector3(0.012, 0.055, 0.16), red)
		_box(car, Vector3(float(sx) * 0.236, 0.40, 0.16), Vector3(0.012, 0.16, 0.055), red)
	# 车顶大红十字（发光，与屋顶红十字呼应）+ 常亮小琥珀灯
	_box(car, Vector3(0, 0.523, 0.16), Vector3(0.26, 0.022, 0.085), Color("f0574c"), true)
	_box(car, Vector3(0, 0.523, 0.16), Vector3(0.085, 0.022, 0.26), Color("f0574c"), true)
	_box(car, Vector3(0, 0.522, -0.055), Vector3(0.14, 0.035, 0.03), Color("e8b33c"), true)
	_box(car, Vector3(0, 0.14, -0.398), Vector3(0.44, 0.05, 0.03), dark)
	_box(car, Vector3(0, 0.14, 0.398), Vector3(0.44, 0.05, 0.03), dark)
	_civic_headlights(car, 0.14, 0.21, -0.405)
	_civic_taillights(car, 0.15, 0.22, 0.40)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_civic_wheel(car, float(sx) * 0.20, float(sz) * 0.24, 0.056)


static func _civic_truck_fire(car: Node3D) -> void:
	var body := Color("c4452f")
	var dark := Color("8e2a1c")
	var light := Color("da6a50")
	var cream := Color("ede6d2")
	var brass := Color("e0b04a")
	var silver := Color("d6d2c4")
	var amber := Color("f2c15a")
	var glass := Color("55636b")
	_box(car, Vector3(0, 0.075, 0), Vector3(0.44, 0.05, 0.80), dark)
	# 驾驶室（前段）
	_box(car, Vector3(0, 0.29, -0.25), Vector3(0.46, 0.30, 0.32), body)
	_box(car, Vector3(0, 0.365, -0.25), Vector3(0.40, 0.02, 0.28), light)
	_box(car, Vector3(0, 0.31, -0.412), Vector3(0.38, 0.16, 0.018), glass)
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.232, 0.31, -0.25), Vector3(0.012, 0.13, 0.16), glass)
	# 器材箱（后段，高出一截）+ 侧面奶油带 + 侧踏板
	_box(car, Vector3(0, 0.32, 0.16), Vector3(0.46, 0.40, 0.50), body)
	_box(car, Vector3(0, 0.525, 0.16), Vector3(0.42, 0.02, 0.46), light)
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.233, 0.22, 0.16), Vector3(0.012, 0.045, 0.48), cream)
		_box(car, Vector3(float(sx) * 0.24, 0.10, -0.10), Vector3(0.04, 0.035, 0.28), silver.lightened(0.1))
	# 云梯：两根纵梁 + 6 根横档 + 托架（梯头略探出车头）
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * 0.075, 0.555, -0.12), Vector3(0.035, 0.030, 0.66), silver)
	for i in 6:
		var rz: float = -0.38 + float(i) * 0.10
		_box(car, Vector3(0, 0.547, rz), Vector3(0.16, 0.018, 0.024), silver)
	_box(car, Vector3(0, 0.535, -0.28), Vector3(0.20, 0.030, 0.10), dark)
	# 水带卷盘（车尾两侧）
	for sx in [-1.0, 1.0]:
		_civic_cyl(car, Vector3(float(sx) * 0.245, 0.36, 0.30), 0.075, 0.075, 0.035, body,
			Vector3(0, 0, 90), false, 12)
		_civic_cyl(car, Vector3(float(sx) * 0.252, 0.36, 0.30), 0.035, 0.035, 0.040, cream,
			Vector3(0, 0, 90), false, 10)
	# 车顶琥珀灯两枚（默认常亮不闪）
	for sx in [-1.0, 1.0]:
		_civic_ball(car, Vector3(float(sx) * 0.10, 0.555, -0.055), 0.030, amber, 8, true)
	_box(car, Vector3(0, 0.14, -0.425), Vector3(0.46, 0.05, 0.03), Color("c9c2b4"))
	_box(car, Vector3(0, 0.14, 0.425), Vector3(0.46, 0.05, 0.03), Color("c9c2b4"))
	_civic_headlights(car, 0.15, 0.22, -0.422)
	_civic_taillights(car, 0.16, 0.22, 0.426)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_civic_wheel(car, float(sx) * 0.20, float(sz) * 0.26, 0.060, brass)


# --------------------------------------------------------------------------
# 公共建筑用的小零件（球灯 / 圆柱 / 半球 / 光晕片 / 车底阴影）
# --------------------------------------------------------------------------

static func _civic_ball(root: Node3D, pos: Vector3, r: float, col: Color,
		segs: int = 10, glow_on: bool = true) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = maxi(4, segs / 2)
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.position = pos
	mi.material_override = GhibliStyle.glow(col) if glow_on else GhibliStyle.flat(col)
	root.add_child(mi)
	return mi


static func _civic_cyl(root: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float,
		col: Color, rot_deg: Vector3 = Vector3.ZERO, glow_on: bool = false,
		segs: int = 10) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = GhibliStyle.glow(col) if glow_on else GhibliStyle.flat(col)
	root.add_child(mi)
	return mi


static func _civic_dome(root: Node3D, pos: Vector3, r: float, col: Color,
		flip: bool = false, glow_on: bool = false) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r
	s.is_hemisphere = true
	s.radial_segments = 12
	s.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.position = pos
	if flip:
		mi.rotation_degrees.x = 180.0
	mi.material_override = GhibliStyle.glow(col) if glow_on else GhibliStyle.flat(col)
	root.add_child(mi)
	return mi


static func _civic_glow(root: Node3D, pos: Vector3, rx: float, ry: float, col: Color,
		hole: bool = true, face: Vector3 = Vector3(0, 0, -1),
		billboard: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = GhibliStyle.glow_patch(rx, ry, "xy", col, 16, hole)
	mi.position = pos
	if billboard:
		mi.material_override = GhibliStyle.billboard_glow_material()
	else:
		mi.material_override = GhibliStyle.light_pool_material()
	mi.quaternion = GhibliStyle.face_quat(face)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


static func _civic_shadow(node: Node3D, pos: Vector3, size: Vector2) -> void:
	var quad := PlaneMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.34, 0.29, 0.23, 0.17)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)


static func _civic_wheel(car: Node3D, x: float, z: float, r: float,
		hub: Color = Color(0, 0, 0, 0)) -> void:
	_civic_cyl(car, Vector3(x, r, z), r, r, 0.040, Color("413d37"),
		Vector3(0, 0, 90), false, 10)
	if hub.a > 0.0:
		_civic_cyl(car, Vector3(x * 1.04, r, z), r * 0.45, r * 0.45, 0.042, hub,
			Vector3(0, 0, 90), false, 8)


static func _civic_headlights(car: Node3D, x: float, y: float, z: float) -> void:
	for sx in [-1.0, 1.0]:
		_civic_ball(car, Vector3(float(sx) * x, y, z), 0.016, Color("ffe9b8"), 8, true)


static func _civic_taillights(car: Node3D, x: float, y: float, z: float) -> void:
	for sx in [-1.0, 1.0]:
		_box(car, Vector3(float(sx) * x, y, z), Vector3(0.055, 0.020, 0.012), Color("b8564e"))
