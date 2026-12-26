# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name Resident
extends Node3D

## 城镇居民：在作文纸上散步的小人。
## 不再勾黑边（吉卜力的影靠身体色块和投影读出来），
## 走路要**绕开建筑**：目标是某一块空格子，路线先用网格 BFS 算出来，
## 不再是从 A 点直线捅到 B 点（那会从墙里穿过去）。

const BODY_COLORS := [
	Color("d98070"), Color("6f9fc4"), Color("8aae74"),
	Color("d9a862"), Color("a98cc0"), Color("cf8494"), Color("5fa39a"),
]

const NO_CELL := Vector2i(9999, 9999)

var _body: Node3D
var _speed := 0.42
var _walk := 0.0
var _city: GridCity
var _pick_timer := 0.0

## 当前这条路线：一串格子中心的绝对坐标（已经绕开房子）
var _path: Array = []
var _path_i := 0

## 小矮人：体型减半，而且只在一个小圈子里打转（默认是满地图乱走）
var _wander := Vector3.ZERO
var _wander_r := 0.0
var _bubble_y := BUBBLE_Y

var _bubble: Node3D
var has_bubble := false

## 这位居民是谁：编号（好感按它记，跟着居民重建不变）与名字（气泡里叫得出）
var rid := ""
var rname := ""


func setup(city: GridCity, home: Vector3, body_scale: float = 1.0,
		wander_center: Vector3 = Vector3.ZERO, wander_r: float = 0.0) -> void:
	_city = city
	_wander = wander_center
	_wander_r = wander_r
	_bubble_y = BUBBLE_Y * (0.72 + 0.28 * body_scale)
	var color: Color = BODY_COLORS[randi() % BODY_COLORS.size()]

	_body = Node3D.new()
	_body.scale = Vector3.ONE * 1.15 * body_scale
	add_child(_body)

	var torso := CapsuleMesh.new()
	torso.radius = 0.05
	torso.height = 0.185
	var t := MeshInstance3D.new()
	t.mesh = torso
	t.position = Vector3(0, 0.10, 0)
	t.material_override = GhibliStyle.flat(color)
	_body.add_child(t)

	var head := SphereMesh.new()
	head.radius = 0.056
	head.height = 0.112
	var h := MeshInstance3D.new()
	h.mesh = head
	h.position = Vector3(0, 0.232, 0)
	h.material_override = GhibliStyle.flat(Color("f3ddc4"))
	_body.add_child(h)

	# 小矮人要有一顶尖帽子，否则只是"一个变小了的居民"，看不出是矮人
	if body_scale < 0.9:
		var hat := CylinderMesh.new()
		hat.top_radius = 0.004
		hat.bottom_radius = 0.062
		hat.height = 0.085
		hat.radial_segments = 10
		var hi := MeshInstance3D.new()
		hi.mesh = hat
		hi.position = Vector3(0, 0.318, 0)
		hi.material_override = GhibliStyle.flat(Color("b6544c"))
		_body.add_child(hi)
		var brim := CylinderMesh.new()
		brim.top_radius = 0.070
		brim.bottom_radius = 0.070
		brim.height = 0.010
		brim.radial_segments = 12
		var bi := MeshInstance3D.new()
		bi.mesh = brim
		bi.position = Vector3(0, 0.276, 0)
		bi.material_override = GhibliStyle.flat(Color("9e463f"))
		_body.add_child(bi)

	position = _spawn_point(home)
	_plan()


## 出生点：普通居民落在一块空格子上，小矮人落在小屋门口那一圈里。
## 以前的写法是"在纸面上随便取一个点"，运气不好就生在人家客厅里，
## 一开局就站在墙中间。
func _spawn_point(home: Vector3) -> Vector3:
	if _wander_r > 0.0:
		# 小矮人：在小屋门口那一圈里找一块不在屋子里的地
		for attempt in 16:
			var p := _circle_point()
			if _city == null or not _blocked(_city.world_to_grid(p)):
				return p
	# 普通居民：挑一块空地站
	if _city != null:
		var g := _random_free_cell()
		if g != NO_CELL:
			return _cell_point(g)
	return home


## 小屋附近的一圈（小矮人的目的地）
func _circle_point() -> Vector3:
	var a := randf() * TAU
	var r := sqrt(randf()) * _wander_r
	return _wander + Vector3(cos(a) * r, 0.0, sin(a) * r)


## 一格的世界坐标，稍微偏一点 —— 所有人都踩着格子中心走会像列队
func _cell_point(g: Vector2i) -> Vector3:
	var p: Vector3 = _city.world_pos(g) if _city != null else Vector3.ZERO
	var h := DeterministicRNG.hash_text("walk_%d_%d" % [g.x, g.y])
	var a := float(absi(h) % 628) / 100.0
	# v16：把格内偏移收小（0.16→0.045 格），相邻格的落脚点连线不再斜切墙脚/柱子
	var r := 0.045 * GridCity.CELL
	return p + Vector3(cos(a) * r, 0.0, sin(a) * r)


## 这块格子能不能站 / 能不能经过：
## 房子、非铺地的装饰（喷泉、大树、矮人小屋…）、水面都挡住；
## 土路与人行道可以走；**柏油路只有斑马线那一格可以踩**。
func _blocked(g: Vector2i) -> bool:
	if _city == null:
		return false
	if _city.is_built(g):
		return true
	if _city.in_lake(g):
		return true
	# v16：门前棚子、学校操场这些附属格不穿（以前居民会从柱子/棚子里穿过去）
	if _city.is_porch(g) or _city.is_annex(g):
		return true
	var d := _city.decor_at(g)
	if d == "path_road":
		return not _city.is_crosswalk(g)
	return d != "" and not Decor.is_paint(d)


## 从 cur 走到 nx 这一步允不允许。
##
## 斑马线是**有方向的**：踩上去之后只能顺着白条走（垂直于车流），
## 不能把斑马线当人行道顺着马路溜达 —— 那样一来"人只在斑马线上过街"
## 就变成了"人可以在马路上随便走"。
func _can_step(cur: Vector2i, nx: Vector2i) -> bool:
	if _blocked(nx):
		return false
	var d := _city.decor_at(nx)
	if d != "path_road":
		# 从斑马线上离开时，也只能沿白条方向走，否则等于从线上斜穿进车道
		if _city.is_crosswalk(cur):
			var ca: Vector2i = _city.cross_axis(cur)
			if nx.x - cur.x != ca.x or nx.y - cur.y != ca.y:
				return false
		return true
	var a: Vector2i = _city.cross_axis(nx)
	if a == Vector2i.ZERO:
		return false
	if nx.x - cur.x != a.x or nx.y - cur.y != a.y:
		return false
	if _city.is_crosswalk(cur):
		var ca2: Vector2i = _city.cross_axis(cur)
		if nx.x - cur.x != ca2.x or nx.y - cur.y != ca2.y:
			return false
	return true


func _random_free_cell() -> Vector2i:
	if _city == null:
		return NO_CELL
	for attempt in 48:
		var g := Vector2i(randi_range(-GridCity.HALF_W, GridCity.HALF_W),
			randi_range(-GridCity.HALF_H, GridCity.HALF_H))
		if _city.is_free(g):
			return g
	return NO_CELL


## 选一个新目的地，并算一条绕开房子的路
func _plan() -> void:
	_path.clear()
	_path_i = 0
	_pick_timer = randf_range(0.8, 2.6)
	if _city == null:
		return

	var target := Vector3.ZERO
	var ok := false
	if _wander_r > 0.0:
		# 小矮人：只在小屋附近转，且目的格不能是房子本身
		for attempt in 14:
			var p := _circle_point()
			if not _blocked(_city.world_to_grid(p)):
				target = p
				ok = true
				break
	else:
		var g := _random_free_cell()
		if g != NO_CELL:
			target = _cell_point(g)
			ok = true
	if not ok:
		return

	var cells := _find_path(_city.world_to_grid(position), _city.world_to_grid(target))
	if cells.is_empty():
		# 实在走不过去（比如被围住了），就当作原地歇一会儿
		return
	for c in cells:
		_path.append(_cell_point(c))
	# 最后一步落在目的地的确切点上，而不是格子中心
	if not _path.is_empty():
		_path[_path.size() - 1] = target


## 网格 BFS：四邻域，绕开 _blocked() 的格子。19×23 = 437 格，很便宜。
func _find_path(from: Vector2i, to: Vector2i) -> Array:
	if _city == null or from == to:
		return []
	if not _city.in_bounds(from) or not _city.in_bounds(to):
		return []
	var prev := {from: from}
	var queue: Array = [from]
	var head := 0
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var found := false
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == to:
			found = true
			break
		for d in dirs:
			var nx: Vector2i = cur + d
			if prev.has(nx) or not _city.in_bounds(nx):
				continue
			# 终点即使是"有东西"的格子也放行：目标点本身就是他要站的地方
			if nx != to and not _can_step(cur, nx):
				continue
			prev[nx] = cur
			queue.append(nx)
	if not found:
		return []
	var out: Array = []
	var walk := to
	while walk != from:
		out.push_front(walk)
		walk = prev[walk]
	return out


func _process(delta: float) -> void:
	if _city == null:
		return
	if _path_i >= _path.size():
		_pick_timer -= delta
		if _pick_timer <= 0.0:
			_plan()
		return

	var wp: Vector3 = _path[_path_i]
	var to := wp - position
	to.y = 0.0
	if to.length() < 0.07:
		_path_i += 1
		if _path_i >= _path.size():
			_pick_timer = randf_range(0.8, 2.6)
		return

	var dir := to.normalized()
	position += dir * _speed * delta
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 6.0))
	_walk += delta * 8.5
	if _body != null:
		_body.position.y = absf(sin(_walk)) * 0.013


# --------------------------------------------------------------------------
# 头顶的小气泡
#
# 它只露三个点，不写字：纸面那么小，写字的泡泡全糊成一团。
# 点开之后那句话在居民头上单独弹一个大的 —— 底栏那行小字没人看得到。
#
# 形状是一块**正对相机的平面贴纸**（不是球）：给定视角的等距镜头里，
# 球会被压成一个怪异的蛋，平面贴纸才读作"漫画里的对话框"。
# --------------------------------------------------------------------------

const BUBBLE_RX := 0.405            # 横半径（一格 1.15；比小人本身还宽，一眼就能发现）
const BUBBLE_RY := 0.292
const BUBBLE_Y := 0.70


func show_bubble(cam_rot: Vector3) -> void:
	if has_bubble:
		return
	has_bubble = true
	_bubble = Node3D.new()
	_bubble.name = "Bubble"
	_bubble.position = Vector3(0, _bubble_y, 0)
	_bubble.rotation = cam_rot
	add_child(_bubble)

	var face := _flat_mat(Color(1.0, 0.992, 0.958))
	var rim := _flat_mat(Color(0.80, 0.78, 0.72))
	var ink := _flat_mat(Color(0.30, 0.26, 0.21))

	# 一圈浅灰描边（垫在后面，露出来的就只有很薄的一线）
	_emit_bubble(_bubble, rim, 1.055, -0.006, 30)
	# 泡身
	_emit_bubble(_bubble, face, 1.0, 0.0, 30)

	# 三个点（跟着泡身一起挪，尖端才留在原点上）
	for k in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_disc(st, Vector3((float(k) - 1.0) * 0.130 + 0.149, 0.014 + 0.409, 0.012),
			0.052, 10, ink.albedo_color)
		var di := MeshInstance3D.new()
		di.mesh = st.commit()
		di.material_override = ink
		di.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bubble.add_child(di)


func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	# 气泡永远正对镜头：用广告牌模式，别靠一次性抄相机角度
	# （抄角度的话相机俯仰一变，椭圆就会被斜切、三个点也会歪到一边）
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	return m


## 椭圆泡身 + 左下角的小尾巴，整块贴在 XY 平面上。
##
## **尖端落在原点**：尾巴最下面那个点（-0.149k, -0.409k）这里整体加了
## 反向偏移，于是 _bubble.position（= 头顶上方 _bubble_y）就是"尖尖所指的地方"。
## 用户："基本所有的语言气泡并没有真的指向发出气泡的个体，那个尖尖要指向个体。"
func _emit_bubble(parent: Node3D, mat: StandardMaterial3D, k: float, z: float,
		seg: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rx := BUBBLE_RX * k
	var ry := BUBBLE_RY * k
	var ox := 0.149 * k
	var oy := 0.409 * k
	# 圆盘
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var p0 := Vector3(cos(a0) * rx + ox, sin(a0) * ry + oy, z)
		var p1 := Vector3(cos(a1) * rx + ox, sin(a1) * ry + oy, z)
		_tri(st, Vector3(ox, oy, z), p0, p1, mat.albedo_color)
	# 尾巴
	_tri(st, Vector3(-0.180 * k + ox, -0.186 * k + oy, z),
		Vector3(0.012 * k + ox, -0.243 * k + oy, z),
		Vector3(-0.149 * k + ox, -0.409 * k + oy, z), mat.albedo_color)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _disc(st: SurfaceTool, c: Vector3, r: float, seg: int, col: Color) -> void:
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		_tri(st, c, c + Vector3(cos(a0) * r, sin(a0) * r, 0),
			c + Vector3(cos(a1) * r, sin(a1) * r, 0), col)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.z < 0.0:
		n = -n
	for p in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


func hide_bubble() -> void:
	has_bubble = false
	if _bubble != null:
		_bubble.queue_free()
		_bubble = null


## 气泡的世界位置（点它的时候要投影到屏幕）
func bubble_world() -> Vector3:
	return global_position + Vector3(0, _bubble_y, 0)


## 被点到时的"跳一下"
func cheer() -> void:
	if _body == null:
		return
	var tw := create_tween()
	tw.tween_property(_body, "position:y", 0.10, 0.12).set_trans(Tween.TRANS_BACK)
	tw.tween_property(_body, "position:y", 0.0, 0.22)
