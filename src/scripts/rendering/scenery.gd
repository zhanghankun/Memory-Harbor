# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name Scenery
extends RefCounted

## 纸上的生态：树、灌木、花丛、草、石头、菜地，以及页边的池塘。
##
## 两条设计约束：
##   1. **确定性**：每格长什么都由格子坐标哈希决定。所以重建（写完一条笔记）
##      之后草木不会跳位置，玩家会记得"我家门口那棵树"。
##   2. **让位**：格子一旦盖了房，那一格的东西就消失；拆了房又会自己长回来，
##      菜地也是同理。城镇是慢慢把这些空地吃掉的。
##
## 所有草木合并进**一张**网格（顶点色 + 水彩材质），几百棵树也只有一次绘制。
## 池塘是单独的：水面走 water.gdshader 才有波动。

const LEAF_A := Color("6f9a5e")
const LEAF_B := Color("8ab372")
const LEAF_C := Color("527d4b")
const LEAF_D := Color("a3c184")
const BARK := Color("7b5c42")
const BARK_D := Color("62482f")
const STONE_C := Color("b4ac9d")
const STONE_D := Color("9c9486")
const SOIL := Color("8d7657")
const SOIL_D := Color("715c43")
const RIM := Color("c9bc9c")

const FLOWERS := [
	Color("e8899b"), Color("f2c76a"), Color("b79ad6"),
	Color("f6f1e2"), Color("e5975f"), Color("d97f8e"),
]

## 水面材质（unshaded，夜里要手工压暗）。每次重建都会重新收集。
static var water_mats: Array = []


## 夜色浓度：0 白天 / 1 深夜
static func set_night(n: float) -> void:
	for m in water_mats:
		var sm = m
		if sm is ShaderMaterial:
			sm.set_shader_parameter("night", clampf(n, 0.0, 1.0))


## 雨天：水面上满湖的雨点涟漪（着色器里的 `rain`）。0 = 晴，1 = 雨。
## 由 main 的 _apply_daylight 跟着天气一起调 —— 湖面是静态网格，
## 换天不重建，所以只能靠 uniform 开关。
## main 每帧都会调一次，这里记一下上次的值，没变就不动材质。
static var _rain_k := -1.0

static func set_rain(k: float) -> void:
	var kk := clampf(k, 0.0, 1.0)
	if is_equal_approx(kk, _rain_k):
		return
	_rain_k = kk
	for m in water_mats:
		var sm = m
		if sm is ShaderMaterial:
			sm.set_shader_parameter("rain", kk)


# --------------------------------------------------------------------------
# 入口
# --------------------------------------------------------------------------

## 每张纸的草木都用同一个"地块"—— 地块由这一页的种子决定。
## 第一张纸的种子是 0，尾串留空，于是老存档里的草木一棵都不动
## （玩家会记得"我家门口那棵树"）；第 2 页起才换地。
static func seed_tag(city: GridCity) -> String:
	if city == null or city.seed_i == 0:
		return ""
	return "_p%d" % city.seed_i


static func build(root: Node3D, city: GridCity, state: TownState) -> void:
	# 水质 / 田地质量：久不写笔记，地里就发黄、水就发浑。
	# 这是缓慢变化（每满一个月掉 1 点），所以这里把 100→45 映射成 0→1，
	# 掉一点就能看出一点点，但不至于一个月没写就荒掉。
	var q: float = 100.0 if state == null else state.quality
	var dry := clampf((100.0 - q) / 55.0, 0.0, 1.0)
	var tag := seed_tag(city)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	water_mats.clear()
	# 材质是新建的（默认 rain=0），缓存也得作废，否则"雨天重建"会拿到没雨的湖
	_rain_k = -1.0

	for gx in range(-GridCity.HALF_W, GridCity.HALF_W + 1):
		for gz in range(-GridCity.HALF_H, GridCity.HALF_H + 1):
			var g := Vector2i(gx, gz)
			if city.cells.has(g) or city.decors.has(g) or city.is_porch(g):
				continue   # 有房子、摆了装饰、或是店门前的棚子：都不长草木
			if city.in_lake(g):
				continue   # 水面什么都不长（湖岸的芦苇另有安排）
			var rng := DeterministicRNG.new(DeterministicRNG.hash_text(
				"scn_%d_%d%s" % [gx, gz, tag]))
			var c := city.world_pos(g)

			if TownState.is_garden(city, g):
				_garden(st, c, rng, dry)
				continue

			var r := rng.next_float()
			var j := Vector3(rng.range_float(-0.20, 0.20), 0.0, rng.range_float(-0.20, 0.20))
			if r < 0.09:
				_tree(st, c + j, rng, rng.range_float(0.85, 1.15))
			elif r < 0.22:
				_bush(st, c + j, rng)
			elif r < 0.40:
				_flowers(st, c + j, rng)
			else:
				_grass(st, c + j, rng)
			# 这里以前还有一档 `_rock()`：4% 的可建造格子里会冒一颗灰色石球。
			# 它读起来像"占了一格的物件"，玩家一定会去点它 —— 可它只是草木层，
			# 点了既选不中也拆不掉，就成了"什么也不是的装饰"。石头只留在
			# 页边与湖岸（_margin_props / _lakes），镇子里一个都不放。

	_margin_props(st, city, tag)
	_ponds(st, root, city, dry, tag)
	_lakes(st, root, city, dry, tag)

	var mi := MeshInstance3D.new()
	mi.name = "Scenery"
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.surface_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	# 地面上的雪：雪天铺一层白。按格子拼（跳过湖面），合并成一张网格 ——
	# 437 个格子一次绘制，开关只是 visible。草和小花照样从雪里露出来：
	# 它们在 y=0.02 以上，雪面在 0.012，压不住。
	root.add_child(_snow_ground(city))


## 雪天地面：每格一片白，跳过水面，合并成一张网格（名字 SNOW_ 开头，
## Weather.apply_snow 按名字整片开关）。
static func _snow_ground(city: GridCity) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = GridCity.CELL * 0.5 - 0.008
	var y := 0.012
	var col := Color("f2f7fd")
	for gx in range(-GridCity.HALF_W, GridCity.HALF_W + 1):
		for gz in range(-GridCity.HALF_H, GridCity.HALF_H + 1):
			var g := Vector2i(gx, gz)
			if city.in_lake(g):
				continue
			var c := city.world_pos(g)
			# 每格的雪面收 8mm：格子之间留一道极细的缝，雪才"铺在砖上"，
			# 不是一大块塑料布 —— 也顺便让纸格线隐隐透出来。
			var a := Vector3(c.x - half, y, c.z - half)
			var b := Vector3(c.x + half, y, c.z - half)
			var cc := Vector3(c.x + half, y, c.z + half)
			var d := Vector3(c.x - half, y, c.z + half)
			for p in [a, b, cc, a, cc, d]:
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.name = "SNOW_ground"
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.flat(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi


# --------------------------------------------------------------------------
# 池塘
# --------------------------------------------------------------------------

## 页边的小水塘：固定在留白里，不占任何可建造的格子。
## 位置在第一张纸上永远一样；换到别的页会沿纸边挪一挪（不然每页的
## 页边风景也一模一样，翻页就没有"到了另一块地"的感觉）。
static func pond_spots(city: GridCity) -> Array:
	var spots := [
		[Vector2(city.grid_half_x() + GridCity.PAGE_MARGIN * 0.50, city.grid_half_z() * 0.20), 0.78],
		[Vector2(-city.grid_half_x() - GridCity.PAGE_MARGIN * 0.48, -city.grid_half_z() * 0.58), 0.50],
		[Vector2(-city.grid_half_x() - GridCity.PAGE_MARGIN * 0.46, city.grid_half_z() * 0.74), 0.62],
		[Vector2(city.grid_half_x() + GridCity.PAGE_MARGIN * 0.46, -city.grid_half_z() * 0.80), 0.44],
	]
	if city != null and city.seed_i != 0:
		var rng := DeterministicRNG.new(city.seed_i * 7919 + 13)
		for s in spots:
			var p: Vector2 = s[0]
			# 只沿着纸边挪：x 固定在那条留白里，z 上下浮动
			var along_x: bool = absf(p.x) > absf(p.y)
			if along_x:
				p.y += rng.range_float(-city.grid_half_z() * 0.55, city.grid_half_z() * 0.55)
			else:
				p.x += rng.range_float(-city.grid_half_x() * 0.55, city.grid_half_x() * 0.55)
			s[0] = p
	return spots


## 里圈的大湖：一张水面 + 泥岸 + 卵石 + 芦苇 + 荷叶，最上面那口搭一小段木栈桥。
## 具体几口、在哪，全看这一页的 `city.lakes`（第 1 页固定四口，新版随机）。
static func _lakes(st: SurfaceTool, root: Node3D, city: GridCity, dry: float = 0.0,
		tag: String = "") -> void:
	for i in city.lakes.size():
		var c := city.lake_world(i)
		var r := city.lake_radius(i)
		var rng := DeterministicRNG.new(DeterministicRNG.hash_text("lake_%d%s" % [i, tag]))

		var rim := MeshInstance3D.new()
		rim.name = "LakeRim_%d" % i
		rim.mesh = _disc_mesh(r * 1.07, 0.004, 34, 0.09, 3.1 + float(i))
		rim.position = c
		rim.material_override = GhibliStyle.flat(Color("b3a688"))
		root.add_child(rim)

		var wm := MeshInstance3D.new()
		wm.name = "LakeWater_%d" % i
		wm.mesh = _disc_mesh(r, 0.016, 44, 0.075, 1.4 + float(i) * 2.6)
		var sm := ShaderMaterial.new()
		var sh: Shader = load("res://shaders/water.gdshader")
		if sh != null:
			sm.shader = sh
			sm.set_shader_parameter("radius", r)
			sm.set_shader_parameter("phase", 1.7 + float(i) * 2.9)
			sm.set_shader_parameter("mud", dry)
		water_mats.append(sm)
		wm.material_override = sm
		wm.position = c
		wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wm)

		# 岸线：卵石挤在泥岸上，芦苇站在水里
		var pebbles := 10 + int(r * 6.0)
		for k in pebbles:
			var th := TAU * float(k) / float(pebbles) + rng.range_float(-0.16, 0.16)
			var rr := r * rng.range_float(1.02, 1.14)
			_pebble(root, c + Vector3(cos(th) * rr, 0.0, sin(th) * rr), rng,
				rng.range_float(0.040, 0.072))
		for k in 7:
			var th := rng.range_float(0.0, TAU)
			var rr := r * rng.range_float(0.76, 0.96)
			_reeds(st, c + Vector3(cos(th) * rr, 0.0, sin(th) * rr), rng)
		for k in 4:
			var th := rng.range_float(0.0, TAU)
			var rr := r * rng.range_float(0.18, 0.62)
			_lily(st, c + Vector3(cos(th) * rr, 0.0, sin(th) * rr), rng)


static func _ponds(st: SurfaceTool, root: Node3D, city: GridCity, dry: float = 0.0,
		tag: String = "") -> void:
	var spots: Array = pond_spots(city)
	for i in spots.size():
		var p: Vector2 = spots[i][0]
		var r: float = spots[i][1]
		var rng := DeterministicRNG.new(DeterministicRNG.hash_text("pond_%d%s" % [i, tag]))
		var c := Vector3(p.x, 0.0, p.y)

		# 泥岸（比水面大一圈，读作湿泥/沙）
		var rim := MeshInstance3D.new()
		rim.name = "PondRim_%d" % i
		rim.mesh = _disc_mesh(r * 1.22, 0.004, 26, 0.13, 1.7 + float(i))
		rim.position = c
		rim.material_override = GhibliStyle.flat(RIM)
		root.add_child(rim)

		# 水面
		var wm := MeshInstance3D.new()
		wm.name = "PondWater_%d" % i
		wm.mesh = _disc_mesh(r, 0.016, 30, 0.10, 0.6 + float(i) * 2.0)
		var sm := ShaderMaterial.new()
		var sh: Shader = load("res://shaders/water.gdshader")
		if sh != null:
			sm.shader = sh
			sm.set_shader_parameter("radius", r)
			sm.set_shader_parameter("phase", float(i) * 2.3)
			sm.set_shader_parameter("mud", dry)
		water_mats.append(sm)
		wm.material_override = sm
		wm.position = c
		wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wm)

		# 岸边卵石：用内置球体（法线平滑），合并网格里的低模球在极点会炸出黑斑
		for k in 9:
			var th := TAU * float(k) / 9.0 + rng.range_float(-0.26, 0.26)
			var rr := r * rng.range_float(1.04, 1.18)
			_pebble(root, c + Vector3(cos(th) * rr, 0.0, sin(th) * rr), rng,
				rng.range_float(0.038, 0.068))
		# 芦苇
		for k in 5:
			var th := rng.range_float(0.0, TAU)
			var rr := r * rng.range_float(0.82, 1.0)
			_reeds(st, c + Vector3(cos(th) * rr, 0.0, sin(th) * rr), rng)
		# 荷叶
		for k in 3:
			var th := rng.range_float(0.0, TAU)
			var rr := r * rng.range_float(0.22, 0.62)
			_lily(st, c + Vector3(cos(th) * rr, 0.0, sin(th) * rr), rng)


## 带三圈细分的水面圆盘（顶点要够密，水面波动才看得出来）
static func _disc_mesh(radius: float, y: float, seg: int, wobble: float,
		phase: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [0.42, 0.74, 1.0]
	var pts: Array = []
	for ri in rings.size():
		var f: float = rings[ri]
		var row: Array = []
		for s in seg:
			var th := TAU * float(s) / float(seg)
			var wob := 1.0 + wobble * sin(3.0 * th + phase) + wobble * 0.55 * sin(5.0 * th + phase * 1.7)
			var rr: float = radius * f * wob
			row.append(Vector3(cos(th) * rr, y, sin(th) * rr))
		pts.append(row)

	var center := Vector3(0, y, 0)
	# 圆心扇
	for s in seg:
		var s2 := (s + 1) % seg
		_v(st, center, Vector3.UP, Color.WHITE)
		_v(st, pts[0][s], Vector3.UP, Color.WHITE)
		_v(st, pts[0][s2], Vector3.UP, Color.WHITE)
	# 环带
	for ri in range(0, rings.size() - 1):
		for s in seg:
			var s2 := (s + 1) % seg
			var a: Vector3 = pts[ri][s]
			var b: Vector3 = pts[ri][s2]
			var cc: Vector3 = pts[ri + 1][s2]
			var d: Vector3 = pts[ri + 1][s]
			_v(st, a, Vector3.UP, Color.WHITE)
			_v(st, b, Vector3.UP, Color.WHITE)
			_v(st, cc, Vector3.UP, Color.WHITE)
			_v(st, a, Vector3.UP, Color.WHITE)
			_v(st, cc, Vector3.UP, Color.WHITE)
			_v(st, d, Vector3.UP, Color.WHITE)
	return st.commit()


## 一段伸进水里的木栈桥：几块板 + 两根木桩。水面上有"人做的痕迹"才像镇子。
static func _dock(st: SurfaceTool, base: Vector3, rng: DeterministicRNG) -> void:
	var planks := 5
	var w := 0.46
	for i in planks:
		var z := base.z + 0.11 * float(i)
		_box(st, Vector3(base.x, 0.075, z), Vector3(w, 0.028, 0.098),
			BARK.lerp(BARK_D, 0.25 if i % 2 == 0 else 0.5))
	for s in [-1.0, 1.0]:
		for k in 2:
			var z2 := base.z + 0.10 * float(k) + 0.10
			_tube_dir(st, Vector3(base.x + s * (w * 0.46), 0.0, z2), Vector3.UP,
				0.20, 0.022, 0.018, BARK_D, 4)


static func _reeds(st: SurfaceTool, base: Vector3, rng: DeterministicRNG) -> void:	for i in rng.range_int(3, 6):
		var dir := Vector3(rng.range_float(-0.30, 0.30), 1.0, rng.range_float(-0.30, 0.30))
		var h := rng.range_float(0.22, 0.40)
		_tube_dir(st, base + Vector3(rng.range_float(-0.05, 0.05), 0.0, rng.range_float(-0.05, 0.05)),
			dir, h, 0.011, 0.004, LEAF_C.lerp(LEAF_A, rng.next_float()), 3)


static func _lily(st: SurfaceTool, base: Vector3, rng: DeterministicRNG) -> void:
	var r := rng.range_float(0.055, 0.085)
	var c := Vector3(base.x, 0.026, base.z)
	_flat_disc(st, c, r, LEAF_B.lerp(LEAF_D, rng.next_float()), 7)


## 卵石：单独一个球体实例，法线平滑、压扁、半埋，才不会出现极点黑斑
static func _pebble(root: Node3D, base: Vector3, rng: DeterministicRNG, r: float) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 9
	m.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = Vector3(base.x, r * 0.30, base.z)
	mi.scale = Vector3(rng.range_float(0.92, 1.12), rng.range_float(0.52, 0.70),
		rng.range_float(0.86, 1.10))
	mi.rotation_degrees = Vector3(0, rng.range_float(0.0, 360.0), 0)
	mi.material_override = GhibliStyle.flat(
		Color("9a9386").lerp(Color("857e72"), rng.next_float()))
	root.add_child(mi)


## 石头：压扁的卵石，只把底边埋进地里一点点。
## （埋得太深会露出球体的内壁，远看像一个个灰色的拱门）
static func _stone(st: SurfaceTool, base: Vector3, rng: DeterministicRNG,
		r: float) -> void:
	_blob(st, Vector3(base.x, r * 0.42, base.z), r, STONE_C.lerp(STONE_D, rng.next_float()),
		0.55, rng, 5, 3)


static func _rock(st: SurfaceTool, base: Vector3, rng: DeterministicRNG) -> void:
	for i in rng.range_int(1, 3):
		var r := rng.range_float(0.07, 0.14)
		var o := Vector3(rng.range_float(-0.12, 0.12), 0.0, rng.range_float(-0.12, 0.12))
		_blob(st, base + o + Vector3(0, r * 0.35, 0), r,
			STONE_D.lerp(STONE_C, rng.next_float()), rng.range_float(0.5, 0.8), rng, 5, 3)


# --------------------------------------------------------------------------
# 植被
# --------------------------------------------------------------------------

static func _tree(st: SurfaceTool, base: Vector3, rng: DeterministicRNG, s: float) -> void:
	# 树干要短而粗、树冠要大：吉卜力的树是"一团云压在短柱子上"，
	# 细高杆顶一个小球会读成蒲公英。
	var h := rng.range_float(0.42, 0.62) * s
	var tr := rng.range_float(0.048, 0.066) * s
	_tube_dir(st, base, Vector3(rng.range_float(-0.04, 0.04), 1.0, rng.range_float(-0.04, 0.04)),
		h + 0.14, tr, tr * 0.66, BARK.lerp(BARK_D, rng.next_float()), 5)

	if rng.next_float() < 0.58:
		# 阔叶：三团叠起来的云（吉卜力最常见的树冠形状）
		var r0 := rng.range_float(0.44, 0.56) * s
		var tint := rng.next_float()
		_blob(st, base + Vector3(0, h + r0 * 0.38, 0), r0,
			LEAF_A.lerp(LEAF_B, tint), 0.82, rng)
		_blob(st, base + Vector3(rng.range_float(-0.12, 0.12), h + r0 * 1.02,
			rng.range_float(-0.12, 0.12)), r0 * 0.80,
			LEAF_B.lerp(LEAF_D, tint), 0.86, rng)
		_blob(st, base + Vector3(rng.range_float(-0.20, 0.20), h + r0 * 0.68,
			rng.range_float(-0.20, 0.20)), r0 * 0.66,
			LEAF_A.lerp(LEAF_C, 0.35 + 0.4 * tint), 0.90, rng)
	else:
		# 针叶：三层锥，压得低一点才像杉树
		var r := rng.range_float(0.30, 0.40) * s
		for i in 3:
			var yy := h * 0.55 + r * 0.25 + float(i) * r * 0.62
			var rr := r * (1.0 - 0.22 * float(i))
			_cone(st, base + Vector3(0, yy, 0), rr, rr * 1.75,
				LEAF_C.lerp(LEAF_A, 0.28 + 0.22 * float(i)), rng)


static func _bush(st: SurfaceTool, base: Vector3, rng: DeterministicRNG) -> void:
	var r := rng.range_float(0.16, 0.26)
	var tint := rng.next_float()
	_blob(st, base + Vector3(0, r * 0.52, 0), r, LEAF_A.lerp(LEAF_B, tint), 0.72, rng, 6, 3)
	if rng.next_float() < 0.55:
		_blob(st, base + Vector3(rng.range_float(-0.12, 0.12), r * 0.42,
			rng.range_float(-0.12, 0.12)), r * 0.62,
			LEAF_C.lerp(LEAF_A, tint), 0.70, rng, 6, 3)


static func _flowers(st: SurfaceTool, base: Vector3, rng: DeterministicRNG) -> void:
	# 先铺一小团叶垫：没有叶垫的单根花茎，缩到口袋尺寸就成了一地大头针
	var pad := rng.range_float(0.060, 0.090)
	_blob(st, base + Vector3(0, pad * 0.16, 0), pad,
		LEAF_D.lerp(LEAF_B, rng.range_float(0.0, 0.5)), 0.38, rng, 6, 2)
	var n := rng.range_int(4, 8)
	var fc: Color = FLOWERS[rng.range_int(0, FLOWERS.size())]
	for i in n:
		var o := Vector3(rng.range_float(-0.085, 0.085), 0.0, rng.range_float(-0.085, 0.085))
		var h := rng.range_float(0.032, 0.062)
		var dir := Vector3(rng.range_float(-0.16, 0.16), 1.0, rng.range_float(-0.16, 0.16))
		_tube_dir(st, base + o, dir, h, 0.009, 0.006, LEAF_C, 3)
		var head := base + o + dir.normalized() * h
		var col: Color = fc if rng.next_float() < 0.72 else \
			FLOWERS[rng.range_int(0, FLOWERS.size())]
		_blob(st, head, rng.range_float(0.032, 0.048), col, 0.82, rng, 5, 2)


static func _grass(st: SurfaceTool, base: Vector3, rng: DeterministicRNG) -> void:
	# 一小丛：叶片挤在一起、粗一点，才不会读成散落在地上的牙签
	var n := rng.range_int(6, 10)
	var tint := rng.next_float()
	var fc: Color = LEAF_A.lerp(LEAF_B, tint).lerp(LEAF_D, rng.range_float(0.0, 0.35))
	for i in n:
		var o := Vector3(rng.range_float(-0.11, 0.11), 0.0, rng.range_float(-0.11, 0.11))
		var dir := Vector3(rng.range_float(-0.50, 0.50), 1.0, rng.range_float(-0.50, 0.50))
		var h := rng.range_float(0.10, 0.20)
		_tube_dir(st, base + o, dir, h, 0.024, 0.0, fc, 4)


## 菜地：一格土 + 三垄苗 + 四角木桩。这是"食物"在画面上的样子。
static func _garden(st: SurfaceTool, c: Vector3, rng: DeterministicRNG,
		dry: float = 0.0) -> void:
	var w: float = GridCity.CELL * 0.82
	var rect := Rect2(c.x - w * 0.5, c.z - w * 0.5, w, w)
	_flat_quad(st, rect, 0.004, SOIL)

	# 三道垄
	for i in 3:
		var z: float = rect.position.y + w * (0.22 + 0.28 * float(i))
		_flat_quad(st, Rect2(rect.position.x + 0.05, z - 0.05, w - 0.10, 0.10), 0.006, SOIL_D)

	# 苗
	for ix in 3:
		for iz in 4:
			var p := Vector3(
				rect.position.x + w * (0.26 + 0.24 * float(ix)),
				0.006,
				rect.position.y + w * (0.16 + 0.225 * float(iz)))
			var r := rng.range_float(0.045, 0.065)
			# 缺水缺照顾时，苗会往枯黄走
			var leaf := LEAF_A.lerp(LEAF_D, rng.next_float()).lerp(
				Color("c2a96a"), dry * 0.80)
			_blob(st, p + Vector3(0, r * 0.6, 0), r, leaf, 0.85, rng, 5, 3)
			if rng.next_float() < 0.22:
				_blob(st, p + Vector3(rng.range_float(-0.04, 0.04), r * 0.35,
					rng.range_float(-0.04, 0.04)), r * 0.40,
					Color("e08a4a").lerp(Color("b0a077"), dry * 0.7), 0.9, rng, 4, 2)

	# 四角木桩 + 两道横栏
	var hh := 0.15
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(c.x + sx * (w * 0.5 + 0.02), 0.0, c.z + sz * (w * 0.5 + 0.02))
			_tube_dir(st, p, Vector3.UP, hh, 0.017, 0.014, BARK, 4)
	for sz in [-1.0, 1.0]:
		_box(st, Vector3(c.x, hh * 0.62, c.z + sz * (w * 0.5 + 0.02)),
			Vector3(w + 0.04, 0.016, 0.016), BARK_D)


# --------------------------------------------------------------------------
# 页边留白里的植被：把纸框变成"纸边上的小风景"
# --------------------------------------------------------------------------

static func _margin_props(st: SurfaceTool, city: GridCity, tag: String = "") -> void:
	var rng := DeterministicRNG.new(DeterministicRNG.hash_text("margin_props_v1%s" % tag))
	var hx: float = city.grid_half_x() + GridCity.PAGE_MARGIN * 0.52
	var hz: float = city.grid_half_z() + GridCity.PAGE_MARGIN * 0.52
	var ponds: Array = pond_spots(city)

	for side in 4:
		for i in 5:
			var t := (float(i) + 0.5) / 5.0
			var p := Vector3.ZERO
			match side:
				0:
					p = Vector3(lerpf(-hx, hx, t), 0, -hz)
				1:
					p = Vector3(lerpf(-hx, hx, t), 0, hz)
				2:
					p = Vector3(-hx, 0, lerpf(-hz, hz, t))
				_:
					p = Vector3(hx, 0, lerpf(-hz, hz, t))

			# 让开池塘
			var blocked := false
			for pd in ponds:
				var pc: Vector2 = pd[0]
				var pr: float = float(pd[1]) * 1.6
				if Vector2(p.x, p.z).distance_to(pc) < pr:
					blocked = true
					break
			if not blocked:
				for li in city.lakes.size():
					var lc := city.lake_world(li)
					if Vector2(p.x, p.z).distance_to(Vector2(lc.x, lc.z)) < \
							city.lake_radius(li) * 1.15:
						blocked = true
						break
			if blocked:
				continue

			p += Vector3(rng.range_float(-0.35, 0.35), 0, rng.range_float(-0.35, 0.35))
			var r := rng.next_float()
			if r < 0.42:
				_tree(st, p, rng, rng.range_float(0.95, 1.35))
			elif r < 0.62:
				_bush(st, p, rng)
			elif r < 0.78:
				_flowers(st, p, rng)
			elif r < 0.92:
				_grass(st, p, rng)
			else:
				_rock(st, p, rng)


# --------------------------------------------------------------------------
# 基础几何
# --------------------------------------------------------------------------

## 低面数球（每面单独法线 → 有手捏的棱面感，不像塑料球）
static func _blob(st: SurfaceTool, c: Vector3, r: float, col: Color, squash: float,
		rng: DeterministicRNG, seg: int = 7, bands: int = 4) -> void:
	if r <= 0.001:
		return
	var rows: Array = []
	for b in bands + 1:
		var t := float(b) / float(bands)
		var phi := lerpf(-PI * 0.5, PI * 0.5, t)
		var rr: float = cos(phi) * r
		var yy: float = sin(phi) * r * squash
		var row: Array = []
		for s in seg:
			var th := TAU * float(s) / float(seg)
			row.append(c + Vector3(cos(th) * rr, yy, sin(th) * rr))
		rows.append(row)

	for b in bands:
		var lift := (float(b) + 0.5) / float(bands)
		var shade := 0.84 + 0.26 * lift + rng.range_float(-0.035, 0.035)
		var cc := Color(col.r * shade, col.g * shade, col.b * shade)
		for s in seg:
			var s2 := (s + 1) % seg
			var a: Vector3 = rows[b][s]
			var bb: Vector3 = rows[b][s2]
			var c2: Vector3 = rows[b + 1][s2]
			var d2: Vector3 = rows[b + 1][s]
			# 逐顶点用椭球法线（不是面法线）：低模球在极点才不会炸出一圈黑斑
			_tri_smooth(st, a, bb, c2, c, squash, cc)
			_tri_smooth(st, a, c2, d2, c, squash, cc)


static func _blob_normal(p: Vector3, c: Vector3, squash: float) -> Vector3:
	var d := p - c
	var n := Vector3(d.x, d.y / (squash * squash), d.z)
	if n.length() < 0.00001:
		return Vector3.UP
	return n.normalized()


static func _tri_smooth(st: SurfaceTool, a: Vector3, b: Vector3, c3: Vector3,
		center: Vector3, squash: float, col: Color) -> void:
	# 先按外向法线校正绕序，再用平滑法线写入
	var fn := (b - a).cross(c3 - a)
	if fn.length_squared() < 1e-12:
		return
	var mid := (a + b + c3) / 3.0
	if fn.dot(mid - center) < 0.0:
		var t := b
		b = c3
		c3 = t
	_v(st, a, _blob_normal(a, center, squash), col)
	_v(st, b, _blob_normal(b, center, squash), col)
	_v(st, c3, _blob_normal(c3, center, squash), col)


static func _cone(st: SurfaceTool, base: Vector3, r: float, h: float, col: Color,
		rng: DeterministicRNG, seg: int = 7) -> void:
	var apex := base + Vector3(0, h, 0)
	var shade := 0.88 + rng.range_float(-0.05, 0.05)
	var cc := Color(col.r * shade, col.g * shade, col.b * shade)
	var center := base + Vector3(0, h * 0.35, 0)
	for s in seg:
		var th0 := TAU * float(s) / float(seg)
		var th1 := TAU * float(s + 1) / float(seg)
		var a := base + Vector3(cos(th0) * r, 0, sin(th0) * r)
		var b := base + Vector3(cos(th1) * r, 0, sin(th1) * r)
		_tri(st, a, b, apex, cc, center)
	# 底面（俯视看不到，但绕到侧面不露空）
	_tri(st, base + Vector3(r, 0, 0), base + Vector3(-r, 0, 0),
		base + Vector3(0, 0, r), cc, center)


## 沿任意方向的锥/柱：草叶、芦苇、树干、木桩都用它
static func _tube_dir(st: SurfaceTool, base: Vector3, dir: Vector3, length: float,
		r0: float, r1: float, col: Color, seg: int = 4) -> void:
	var up := dir.normalized()
	if up.length() < 0.5:
		up = Vector3.UP
	var side := up.cross(Vector3.UP)
	if side.length() < 0.05:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var side2 := up.cross(side).normalized()
	var top := base + up * length
	var center := base + up * (length * 0.5)

	var lo: Array = []
	var hi: Array = []
	for s in seg:
		var th := TAU * float(s) / float(seg)
		var off := side * cos(th) + side2 * sin(th)
		lo.append(base + off * r0)
		hi.append(top + off * r1)

	for s in seg:
		var s2 := (s + 1) % seg
		_tri(st, lo[s], lo[s2], hi[s2], col, center)
		_tri(st, lo[s], hi[s2], hi[s], col, center)
	if r1 > 0.001:
		for s in range(1, seg - 1):
			_tri(st, hi[0], hi[s], hi[s + 1], col, center)


## 水平薄片（荷叶、土面、垄）
static func _flat_disc(st: SurfaceTool, c: Vector3, r: float, col: Color, seg: int) -> void:
	for s in seg:
		var th0 := TAU * float(s) / float(seg)
		var th1 := TAU * float(s + 1) / float(seg)
		_v(st, c, Vector3.UP, col)
		_v(st, c + Vector3(cos(th0) * r, 0, sin(th0) * r), Vector3.UP, col)
		_v(st, c + Vector3(cos(th1) * r, 0, sin(th1) * r), Vector3.UP, col)


static func _flat_quad(st: SurfaceTool, rect: Rect2, y: float, col: Color) -> void:
	var a := Vector3(rect.position.x, y, rect.position.y)
	var b := Vector3(rect.position.x + rect.size.x, y, rect.position.y)
	var c := Vector3(rect.position.x + rect.size.x, y, rect.position.y + rect.size.y)
	var d := Vector3(rect.position.x, y, rect.position.y + rect.size.y)
	_v(st, a, Vector3.UP, col)
	_v(st, b, Vector3.UP, col)
	_v(st, c, Vector3.UP, col)
	_v(st, a, Vector3.UP, col)
	_v(st, c, Vector3.UP, col)
	_v(st, d, Vector3.UP, col)


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var p := c
	_v(st, p + Vector3(-hx, hy, -hz), Vector3.UP, col)
	_v(st, p + Vector3(-hx, hy, hz), Vector3.UP, col)
	_v(st, p + Vector3(hx, hy, hz), Vector3.UP, col)
	_v(st, p + Vector3(-hx, hy, -hz), Vector3.UP, col)
	_v(st, p + Vector3(hx, hy, hz), Vector3.UP, col)
	_v(st, p + Vector3(hx, hy, -hz), Vector3.UP, col)
	var faces := [
		[Vector3(0, 0, -1), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz)],
		[Vector3(0, 0, 1), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(hx, hy, hz)],
		[Vector3(-1, 0, 0), Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz)],
		[Vector3(1, 0, 0), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		_v(st, p + f[1], n, col)
		_v(st, p + f[2], n, col)
		_v(st, p + f[3], n, col)
		_v(st, p + f[1], n, col)
		_v(st, p + f[3], n, col)
		_v(st, p + f[4], n, col)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color,
		center: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - center) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	_v(st, a, n, col)
	_v(st, b, n, col)
	_v(st, c, n, col)


static func _v(st: SurfaceTool, p: Vector3, n: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(p)
