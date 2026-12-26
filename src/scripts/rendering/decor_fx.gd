# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name DecorFx
extends Node3D

## 装饰的小动画：滴下来的牛奶、从雕塑里蹦出来的猫、骑着鸡跑的小人、散掉的烟。
##
## 为什么不用粒子系统：这几样东西都要"看得出是什么"—— 一滴滴牛奶、一只猫、
## 一个骑着鸡的人 —— 粒子只能做成白雾。所以全部用基本体搭出来，自己在
## `_process` 里算位置，播完自己 queue_free。
##
## 坐标：节点自身的原点就是装饰所在的那一格地面，动画都在局部坐标里做。
## 骑鸡的小人会在鸡窝周围好几格里跑 —— 走的是"只经过空地"的网格路径，
## 所以它绕着房子跑也不会穿墙。

enum { MILK, CAT, KNIGHT, SMOKE, SMOKE_BIG }

const INK := Color(0.24, 0.21, 0.17)
const MILK_C := Color(0.98, 0.96, 0.90)

## 骑鸡的小人：跑 5 秒、喘 1 秒，再跑
const K_RUN := 5.0
const K_REST := 1.0
## 最后这 1.1 秒：原地一蹲，然后踩着空气跳出这张纸
const K_EXIT := 1.1

var mode := MILK
var t := 0.0
var life := 3.0
var dead := false
## 骑鸡的小人现在还抓得到吗（被点掉 / 跑掉了就 false）
var knight_alive := false
var knight_base := Vector3.ZERO

## 骑鸡的小人要在镇子里跑，得知道哪里是空地
var city_ref = null                  # GridCity
var home := Vector2i.ZERO            # 鸡窝那一格

var _k_path: Array = []              # 待走的格心（世界坐标）
var _k_i := 0
var _k_run := 0.0                    # 这一轮还能跑多久
var _k_rest := 0.0                   # 还要喘多久
var _k_walk := 0.0                   # 步伐相位（上下颠）
var _k_dir := Vector3.RIGHT

var _parts: Array = []          # [{node, ...}]
var _beads: Array = []          # 牛奶滴
var _floor_y := 0.0             # 牛奶落到哪里（本地坐标；节点原点挂在牛乳上）
var _puffs: Array = []          # 烟
## 烟的大小：普通"啪"一小团，乌龟做法那一团要罩住整只龟
var _smoke_rad0 := 0.05
var _smoke_rad1 := 0.13
var _smoke_rise := 0.34
var _smoke_y := 0.14


## 造一个特效挂在 parent 上，位置 at（世界坐标）。返回这个节点，主场景可以留着
## 做点击判定（骑鸡的小人）或直接忘掉（牛奶）。
static func spawn(parent: Node3D, at: Vector3, kind: int) -> Node3D:
	# 自引用只能走 load：本工程直接跑二进制，class_name 不进全局缓存
	var fx: Node3D = load("res://scripts/rendering/decor_fx.gd").new()
	fx.mode = kind
	fx.position = at
	# 先进树再造零件：reparent() 只对已经在树里的节点有效
	parent.add_child(fx)
	match kind:
		MILK:
			fx._build_milk()
		CAT:
			fx._build_cat()
		KNIGHT:
			fx._build_knight()
		SMOKE:
			fx._build_smoke()
		SMOKE_BIG:
			fx._build_smoke_big()
	return fx


## 骑鸡的小人要在镇子里跑：把地图和"家"一起交进来，它才知道哪些格子能踩
static func spawn_knight(parent: Node3D, at: Vector3, city, home_grid: Vector2i) -> Node3D:
	var fx: Node3D = spawn(parent, at, KNIGHT)
	fx.city_ref = city
	fx.home = home_grid
	fx._knight_start(at)
	return fx


# --------------------------------------------------------------------------
# 材料小工具
# --------------------------------------------------------------------------

static func _mat(c: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	if alpha < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _ball(c: Vector3, rad: Vector3, col: Color) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 12
	sm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.position = c
	mi.scale = rad
	mi.material_override = _mat(col)
	add_child(mi)
	return mi


func _box(c: Vector3, size: Vector3, col: Color, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = c
	mi.rotation = rot
	mi.material_override = _mat(col)
	add_child(mi)
	return mi


func _cyl(c: Vector3, r: float, h: float, col: Color) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = c
	mi.material_override = _mat(col)
	add_child(mi)
	return mi


# --------------------------------------------------------------------------
# 牛奶：从牛肚子上一滴滴落下来
#
# 原来一颗只有 2 公分、五颗还挤在 0.16 秒里 —— 远看是一道白线，走近也分不清
# 是牛奶还是噪点。现在做成一颗颗分得开的液滴：3.5 公分、竖着拉长（水滴形）、
# 间隔 0.13 秒，落地那一下摊成一小滩再收回去。
# --------------------------------------------------------------------------

func _build_milk() -> void:
	life = 3.4
	# 这个节点是挂在**牛乳**上的，所以"地面"在本地坐标的 -position.y 处。
	# 以前写成 0.01，等于液滴一出生就落地 —— 这就是"看不见牛奶滴"的原因。
	_floor_y = -position.y + 0.012
	for i in 7:
		var b := _ball(Vector3(0, 0.02, 0), Vector3(0.028, 0.046, 0.028), MILK_C)
		b.visible = false
		_beads.append({
			"node": b,
			"delay": float(i) * 0.18,
			"v": 0.0,
			"x": (float(i) - 3.0) * 0.011,
			"z": (float(i % 3) - 1.0) * 0.020,
			"splat": -1.0,
		})


func _tick_milk(dt: float) -> void:
	for item in _beads:
		var d: Dictionary = item
		if t < float(d["delay"]):
			continue
		var node: MeshInstance3D = d["node"]
		node.visible = true
		if float(d["splat"]) >= 0.0:
			# 落地：摊成一小滩，慢慢收回
			var s: float = clampf(1.0 - (t - float(d["splat"])) / 0.55, 0.0, 1.0)
			node.scale = Vector3(0.11 * s, 0.008, 0.11 * s)
			node.position.y = _floor_y + 0.006
			if s <= 0.01:
				node.visible = false
			continue
		d["v"] = float(d["v"]) + 4.6 * dt
		node.position.y -= float(d["v"]) * dt
		# 下落时竖着拉长一点，才像一滴水而不是一颗珠子
		node.scale = Vector3(0.026, 0.046, 0.026)
		if node.position.y <= _floor_y + 0.010:
			node.position.y = _floor_y + 0.006
			d["splat"] = t


# --------------------------------------------------------------------------
# 猫：从雕塑里蹦出来，落地抖两下，然后小跑着走开
# --------------------------------------------------------------------------

func _build_cat() -> void:
	life = 7.5
	var fur := Color("d9a86a")
	var fur_d := Color("b98a4e")
	var belly := Color("f2e3c8")
	var root := Node3D.new()
	root.name = "Cat"
	add_child(root)
	_parts.append(root)

	# 身子 + 头（朝 +X）
	var body := _ball(Vector3(0, 0.13, 0), Vector3(0.085, 0.070, 0.060), fur)
	body.reparent(root)
	var head := _ball(Vector3(0.085, 0.185, 0), Vector3(0.058, 0.052, 0.050), fur)
	head.reparent(root)
	_ball(Vector3(0.085, 0.155, 0), Vector3(0.030, 0.022, 0.032), belly).reparent(root)
	for s in [-1.0, 1.0]:
		var ear := _box(Vector3(0.083, 0.232, s * 0.030), Vector3(0.026, 0.038, 0.020),
			fur_d, Vector3(0, 0, 0.25 * s))
		ear.reparent(root)
		_ball(Vector3(0.125, 0.192, s * 0.026), Vector3(0.008, 0.010, 0.008), INK)
		# 大腿
		_ball(Vector3(-0.045, 0.080, s * 0.042), Vector3(0.030, 0.030, 0.024), fur_d)
	for s2 in [-1.0, 1.0]:
		var tail := _box(Vector3(-0.105, 0.185, s2 * 0.006), Vector3(0.014, 0.075, 0.014),
			fur_d, Vector3(0, 0, 0.45))
		tail.reparent(root)
	# 把剩下的散件都塞进 root 里一起动
	for c in get_children():
		if c != root and c is MeshInstance3D:
			c.reparent(root)
	root.scale = Vector3.ONE * 0.01
	root.set_meta("hop", 0.0)


func _tick_cat(dt: float) -> void:
	var root := _parts[0] as Node3D
	# 0~0.5s：从地里弹出来（带一点过冲）
	var pop: float = clampf(t / 0.45, 0.0, 1.0)
	var over := 1.0 + sin(pop * PI) * 0.22
	root.scale = Vector3.ONE * pop * over
	root.position.y = 0.0
	if t > 0.45 and t < 2.3:
		# 落地后蹦两下
		var k: float = (t - 0.45) / 1.85
		root.position.y = absf(sin(k * PI * 2.0)) * 0.06 * (1.0 - k)
		root.rotation.y = sin(k * PI * 2.0) * 0.15
	elif t > 5.6:
		# 最后小跑着走开
		var k2: float = clampf((t - 5.6) / 1.6, 0.0, 1.0)
		root.position.x = k2 * 0.55
		root.position.y = absf(sin(k2 * PI * 5.0)) * 0.035
		root.rotation.y = -0.25
		if k2 >= 1.0:
			dead = true


# --------------------------------------------------------------------------
# 骑鸡的小人：绕着鸡窝到处快跑，跑 5 秒、喘半秒，再跑
#
# 原来的版本只在自己那一格里（±0.42）左右横跳 —— 一格 1.15 宽，看起来就是
# "卡在格子里抖"。现在改成走网格路径：每次出发前用 BFS 在鸡窝周围挑一块空地，
# 只经过没有房子、没有装饰、不是水的格子，所以绕着房子跑也不会穿墙。
# --------------------------------------------------------------------------

func _build_knight() -> void:
	life = 15.0
	knight_alive = true
	var root := Node3D.new()
	root.name = "Knight"
	add_child(root)
	_parts.append(root)

	var feather := Color("f6f0e2")
	var comb := Color("d4553f")
	var beak := Color("e8a93c")
	var shirt := Color("5b7fa8")
	var skin := Color("e8c39e")

	# ---- 鸡（朝 +X）----
	_ball(Vector3(0, 0.155, 0), Vector3(0.105, 0.090, 0.080), feather).reparent(root)
	_ball(Vector3(0.095, 0.250, 0), Vector3(0.052, 0.048, 0.046), feather).reparent(root)
	_box(Vector3(0.140, 0.248, 0), Vector3(0.036, 0.017, 0.020), beak).reparent(root)
	_box(Vector3(0.086, 0.292, 0), Vector3(0.034, 0.038, 0.014), comb).reparent(root)
	_box(Vector3(0.112, 0.222, 0), Vector3(0.012, 0.026, 0.010), comb).reparent(root)
	for s in [-1.0, 1.0]:
		_box(Vector3(-0.075, 0.268, s * 0.012), Vector3(0.075, 0.014, 0.030),
			feather.darkened(0.10), Vector3(0, 0, 0.5 * s)).reparent(root)
		_ball(Vector3(0.118, 0.258, s * 0.030), Vector3(0.008, 0.010, 0.008), INK)
		# 腿
		_cyl(Vector3(0.010, 0.055, s * 0.030), 0.008, 0.11, beak).reparent(root)

	# ---- 小人（骑在鸡背上）----
	_box(Vector3(-0.010, 0.300, 0), Vector3(0.058, 0.080, 0.050), shirt).reparent(root)
	_ball(Vector3(-0.010, 0.372, 0), Vector3(0.040, 0.040, 0.038), skin).reparent(root)
	_box(Vector3(-0.014, 0.404, 0), Vector3(0.070, 0.016, 0.070), Color("3f5f7a"))
	# 两只手（抓着鸡脖子）
	for s2 in [-1.0, 1.0]:
		_box(Vector3(0.036, 0.315, s2 * 0.040), Vector3(0.048, 0.014, 0.014), skin,
			Vector3(0, 0, -0.35))
		_ball(Vector3(0.060, 0.306, s2 * 0.040), Vector3(0.014, 0.014, 0.014), skin)

	# 还没搬进 root 的零件（眼睛、手）一起塞进去，跑起来才是一整只
	for c in get_children():
		if c != root and c is MeshInstance3D:
			c.reparent(root)

	knight_base = Vector3.ZERO


## 出发：先原地站一秒（让人看清"它跑出来了"），再挑一块空地跑过去
func _knight_start(_at: Vector3) -> void:
	_k_path = []
	_k_i = 0
	_k_run = K_RUN
	_k_rest = K_REST
	knight_alive = true


## 这一格能不能踩：没房子、没装饰、不是水
func _knight_free(g: Vector2i) -> bool:
	if city_ref == null:
		return false
	if not city_ref.in_bounds(g):
		return false
	if city_ref.is_built(g):
		return false
	if city_ref.decor_at(g) != "":
		return false
	if city_ref.in_lake(g):
		return false
	return true


## 网格 BFS（四邻域），只走空地。437 格，很便宜。
func _knight_path(from: Vector2i, to: Vector2i) -> Array:
	if city_ref == null or from == to:
		return []
	if not city_ref.in_bounds(from) or not city_ref.in_bounds(to):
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
			if prev.has(nx) or not _knight_free(nx):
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


func _knight_plan() -> void:
	if city_ref == null:
		return
	var here: Vector2i = city_ref.world_to_grid(position)
	# 在鸡窝周围 2~4 格里挑一个落脚点：太近的话看起来还是"原地打转"
	var target := Vector2i.ZERO
	var ok := false
	for attempt in 24:
		var dx := (randi() % 9) - 4
		var dz := (randi() % 9) - 4
		var cand: Vector2i = home + Vector2i(dx, dz)
		if maxi(absi(dx), absi(dz)) < 2:
			continue
		if not _knight_free(cand):
			continue
		target = cand
		ok = true
		break
	if not ok:
		return
	var cells := _knight_path(here, target)
	if cells.is_empty():
		return
	_k_path = []
	for c in cells:
		_k_path.append(city_ref.world_pos(c))
	_k_i = 0


func _tick_knight(dt: float) -> void:
	if _parts.is_empty():
		return
	var root := _parts[0] as Node3D
	if t > life:
		dead = true
		return

	# ---- 收场：不是"啪"地消失，而是原地一蹲、踩着空气跳出这张纸 ----
	#
	# 之前是到点直接 queue_free，看起来像被人从画面里抠掉了一块。
	# 现在先蹲 0.25 秒蓄力，再往上窜：越跳越高、越跳越小，
	# 最后从纸面上方离开 —— 这张纸是斜着看的，所以"往上跳"就是
	# "跳出这页纸"。
	if t > life - K_EXIT:
		var k: float = clampf((t - (life - K_EXIT)) / K_EXIT, 0.0, 1.0)
		if k < 0.22:
			# 蓄力：往下蹲一点
			root.position.y = -0.045 * (k / 0.22)
			root.rotation.z = -0.10 * (k / 0.22)
			return
		var j: float = (k - 0.22) / 0.78
		# 抛物线：初速大、越往上越慢，正好读作"跳"
		root.position.y = -0.045 + 4.6 * (j * 1.35 - j * j * 0.62)
		root.rotation.z = -0.10 + j * 0.55
		root.rotation.y += dt * 5.2
		root.scale = Vector3.ONE * (1.0 - 0.35 * j)
		if j >= 1.0:
			dead = true
		return

	# ---- 喘气：站着不动，脑袋一点一点 ----
	if _k_rest > 0.0:
		_k_rest -= dt
		root.position.y = 0.0
		root.rotation.z = sin(t * 9.0) * 0.05
		if _k_rest <= 0.0:
			_k_run = K_RUN
			root.rotation.z = 0.0
			_knight_plan()
		return

	# ---- 跑：跑满 5 秒就停半秒 ----
	_k_run -= dt
	if _k_run <= 0.0:
		_k_rest = K_REST
		_k_path = []
		_k_i = 0
		return

	if _k_i >= _k_path.size():
		_knight_plan()          # 这条路走完了，接着挑下一块
		if _k_i >= _k_path.size():
			_k_rest = K_REST
			return

	var wp: Vector3 = _k_path[_k_i]
	var to := wp - position
	to.y = 0.0
	if to.length() < 0.06:
		_k_i += 1
		return
	var dir := to.normalized()
	_k_dir = dir
	position += dir * 2.6 * dt
	# 模型朝 +X：绕 Y 转 atan2(-z, x) 才让鸡嘴对着跑的方向
	root.rotation.y = atan2(-dir.z, dir.x)
	_k_walk += dt * 15.0
	root.position.y = absf(sin(_k_walk)) * 0.05
	root.rotation.z = 0.0


# --------------------------------------------------------------------------
# 烟：被点中之后"啪"地散掉
# --------------------------------------------------------------------------

func _build_smoke() -> void:
	life = 1.15
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		var p := _ball(Vector3(cos(a) * 0.06, 0.14, sin(a) * 0.06),
			Vector3(0.010, 0.010, 0.010), Color(0.96, 0.94, 0.89))
		_puffs.append({
			"node": p,
			"dir": Vector3(cos(a), 1.15 + 0.5 * float(i % 3), sin(a)),
		})


## 一大团烟：乌龟"做法"的时候从壳上炸开，把整只龟罩住，散掉之后人已经坐起来了。
## 十八团大小不一的球，分两层：底下几团贴着壳滚，上面几团往上翻。
func _build_smoke_big() -> void:
	life = 1.9
	_smoke_rad0 = 0.10
	_smoke_rad1 = 0.30
	_smoke_rise = 0.78
	_smoke_y = 0.36
	for i in 18:
		var a: float = TAU * float(i) / 18.0 * 3.0
		var layer: float = float(i % 3) * 0.16
		var rr: float = 0.16 + 0.10 * float(i % 2)
		var p := _ball(Vector3(cos(a) * rr, _smoke_y + layer, sin(a) * rr),
			Vector3(0.012, 0.012, 0.012), Color(0.97, 0.95, 0.91))
		_puffs.append({
			"node": p,
			"dir": Vector3(cos(a) * 1.25, 0.55 + 0.45 * float(i % 4),
				sin(a) * 1.25),
		})


func _tick_smoke(_dt: float) -> void:
	var k: float = clampf(t / life, 0.0, 1.0)
	for item in _puffs:
		var d: Dictionary = item
		var node: MeshInstance3D = d["node"]
		var dir: Vector3 = d["dir"]
		node.position = Vector3(0, _smoke_y, 0) + dir * (k * _smoke_rise)
		var r: float = _smoke_rad0 + k * (_smoke_rad1 - _smoke_rad0)
		node.scale = Vector3(r, r, r)
		var m := node.material_override as StandardMaterial3D
		if m != null:
			m.albedo_color.a = clampf(1.0 - k * 1.25, 0.0, 1.0)
	if k >= 1.0:
		dead = true


## 被玩家点中：先散成一团烟，再消失。返回 true = 这次点到了
func poof() -> bool:
	if not knight_alive:
		return false
	knight_alive = false
	dead = true
	if get_parent() != null:
		var g := global_position
		spawn(get_parent() as Node3D, g + Vector3(0, 0, 0), SMOKE)
	return true


# --------------------------------------------------------------------------

func _process(delta: float) -> void:
	if dead:
		queue_free()
		return
	t += delta
	match mode:
		MILK:
			_tick_milk(delta)
			if t > life:
				dead = true
		CAT:
			_tick_cat(delta)
			if t > life:
				dead = true
		KNIGHT:
			_tick_knight(delta)
		SMOKE:
			_tick_smoke(delta)
