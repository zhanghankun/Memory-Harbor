# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends RefCounted

## 柏油路上的小汽车。
##
## 路格本身就是一张四邻接图：车沿着「格子中心 → 相邻路格中心」的直线走，
## 走到路口时优先直行、其次随机拐弯，绝不掉头（除非是断头路）。
## 位置每帧由两格之间线性插值算出来，不用寻路、不用导航网格 ——
## 这个镇子的路本来只有横竖两个方向，用不上 A*。
##
## 车是独立的一层（`Cars` 节点），重建城镇时整层丢掉重建。
##
## 不穿模靠三件事：
##   1. **包围盒互斥**：每帧先在"推进后的位置"上对一次 AABB，会撞就不推。
##      对向车靠右各走一道，横向离 0.34 > 两个半宽之和，所以能正常会车；
##      同向车与十字路口则会真的挡住（这才是玩家看到的"车让车"）。
##   2. **斑马线前收油**：快到线时减速、并在线前短暂停顿一下。
##   3. **线上有人就停**：行人踩在斑马线上时，车停在线外等它过去。

const CAR_COLORS := [
	Color("d9705f"), Color("7fa3b8"), Color("e0b25e"), Color("8fae7c"),
	Color("c9c3b4"), Color("a97f9e"),
]

const WHEEL := Color("413d37")
const GLASS := Color("55636b")
const NO_CELL := Vector2i(9999, 9999)

## 车的碰撞盒：沿行进方向半长 / 侧向半宽。
## 侧向 0.14 是刻意压小的 —— 对向会车时两个车心只差 0.34，
## 给太宽会让对向车互相让个不停（现实里它们本来就各走各的道）。
const HALF_LEN := 0.30
const HALF_WID := 0.14
## 斑马线前停车的位置（t 是"从本格中心到下一格中心"的进度，0.5 正好是格线）
const STOP_T := 0.26
const HESITATE := 0.26
## 行人站在斑马线上时，车最多等这么久（之后慢慢蹭过去）
const PED_PATIENCE := 2.6
## 两辆车互相挡住超过这个时间 → 按 rank 定先后，解开死锁
const JAM_BREAK := 1.2

var root: Node3D
var _cars: Array = []
var _road := {}
var _cross := {}
var _travelled := 0.0        # 诊断：一共跑了多少格（验"车有没有在动"）
var _stop_max := 0.0         # 诊断：整个模拟里最长的一次"停着不动"
var _rng := RandomNumberGenerator.new()


func build(parent: Node3D, city: GridCity, want: int = 5) -> void:
	if root != null and is_instance_valid(root):
		root.free()
	root = Node3D.new()
	root.name = "Cars"
	parent.add_child(root)
	_cars.clear()
	_road.clear()
	for g in city.decors:
		if str(city.decors[g]) == "path_road":
			_road[g] = true
	_cross = city.crosswalks.duplicate()
	if _road.size() < 2:
		return

	var n: int = mini(want, maxi(1, _road.size() / 3))
	_rng.randomize()

	# --- 选车位：洗牌后每隔一段才放一辆，车才不会一开局就挤成一条线 ---
	# 以前是按 `i * 7 % 路格数` 取格，路格数一变，就有几辆车落到同一段路上；
	# 更糟的是"哪辆车在哪"每次启动都一样 —— 玩家第二次进来，看到的还是那三辆。
	var cells: Array = _road.keys()
	for i in range(cells.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp

	var placed: Array = []
	for g in cells:
		if placed.size() >= n:
			break
		if _dirs_at(g).is_empty():
			continue
		var far := true
		for p in placed:
			# 曼哈顿距离：两个车位至少隔三格，起步就不会并排
			if absi(g.x - (p as Vector2i).x) + absi(g.y - (p as Vector2i).y) < 3:
				far = false
				break
		if far:
			placed.append(g)

	for i in placed.size():
		var g: Vector2i = placed[i]
		var dirs := _dirs_at(g)
		var d: Vector2i = dirs[_rng.randi_range(0, dirs.size() - 1)]
		var car_rng := RandomNumberGenerator.new()
		car_rng.seed = _rng.randi()
		var node := _make_car(i)
		root.add_child(node)
		var car := {
			"node": node, "cell": g, "dir": d, "seed": i,
			"t": _rng.randf_range(0.05, 0.9),
			"speed": _rng.randf_range(0.70, 1.12),
			"wait": 0.0,            # 还要停多久（秒）
			"paused_at": NO_CELL,   # 这一格斑马线已经"微停"过了
			"rng": car_rng,         # 每辆车自己的骰子：路线不再全镇同一个模子
			"rank": car_rng.randi(),# 死锁时谁先走（小的先走）
			"stuck": 0.0,           # 连续被挡了多久
			"stop": 0.0,            # 连续不动了多久（含让行、等灯）
			"ped_wait": 0.0,        # 这一条斑马线已经为行人等了多久
			"arrive_dir": d,        # 到下一格之后要朝哪（每格只掷一次）
		}
		# 进这一格之后的方向先定下来：预测位置和真正拐弯必须用同一个答案，
		# 否则车会在格线上"抖"一下换个方向
		car["arrive_dir"] = _choose_dir(car, g + d, d)
		_cars.append(car)
	_place()
	if "--cardebug" in OS.get_cmdline_user_args():
		var names: Array = []
		for c in _cars:
			names.append("%s>%s" % [str(c["cell"]), str(c["dir"])])
		print("CARS road=%d cars=%d %s" % [_road.size(), _cars.size(), ", ".join(names)])


func has_cars() -> bool:
	return not _cars.is_empty()


## 取「最东边那辆车」的世界坐标，出「柏油路」那张图时当镜头锚点。
##
## 不用第一辆：镇子中心那一段路两侧挨着民居和大树，镜头怼上去常常被树冠
## 挡掉半辆车；路的最东头伸进空地，视野最干净，是拍车最合适的一段。
func focus_world() -> Vector3:
	var best := Vector3.ZERO
	var found := false
	for c in _cars:
		var node: Node3D = c["node"]
		if node == null or not is_instance_valid(node):
			continue
		if not found or node.position.x > best.x:
			best = node.position
			found = true
	return best


func tick(delta: float, peds: Array = []) -> void:
	if root == null or _cars.is_empty():
		return
	for c in _cars:
		# 停着的车（让行 / 微停）先走表
		if float(c["wait"]) > 0.0:
			c["wait"] = float(c["wait"]) - delta
			c["stop"] = float(c["stop"]) + delta
			_stop_max = maxf(_stop_max, float(c["stop"]))
			c["stuck"] = maxf(0.0, float(c["stuck"]) - delta)
			continue

		var cell: Vector2i = c["cell"]
		var dir: Vector2i = c["dir"]
		var nxt: Vector2i = cell + dir
		var t := float(c["t"])
		var speed := float(c["speed"])

		# --- 斑马线：快到线前收油；没人的话也在线前轻轻点一下刹车 ---
		if _cross.has(nxt):
			speed *= 0.55
			if t > 0.10 and t < STOP_T and c["paused_at"] != nxt:
				c["paused_at"] = nxt
				c["wait"] = HESITATE
				c["stop"] = float(c["stop"]) + delta
				continue
			# 线上 / 线边有人 → 停在线外
			# 但要有个上限：行人偶尔会站在斑马线边上发呆，车不能因此堵一辈子
			# （截图里"三辆车排成一串停死在路口"，一半是这么来的）
			if t < STOP_T and _ped_near(nxt, peds) and float(c["ped_wait"]) < PED_PATIENCE:
				c["ped_wait"] = float(c["ped_wait"]) + delta
				c["wait"] = 0.12
				c["stop"] = float(c["stop"]) + delta
				continue
		elif _cross.has(cell):
			# 已经压在斑马线上：这时如果有人上来，也不能硬开过去
			if _ped_near(cell, peds) and float(c["ped_wait"]) < PED_PATIENCE:
				c["ped_wait"] = float(c["ped_wait"]) + delta
				c["wait"] = 0.10
				c["stop"] = float(c["stop"]) + delta
				continue
			speed *= 1.5       # 线上没人就快点让开

		# 换了一条线 / 走过了：耐心重新攒
		if not _ped_near(nxt, peds) and not _ped_near(cell, peds):
			c["ped_wait"] = 0.0

		var want := t + speed * delta / GridCity.CELL

		# 预演这一帧结束时的位置：跨格时连"要不要拐弯"一起算出来，
		# 因为车的长边跟着行进方向转，方向不同、防撞盒的方向也不同。
		# 拐弯的方向**在进格那一刻就掷好了**（arrive_dir），
		# 预演与真正执行必须用同一个答案，否则车会在格线上抖一下。
		var pc := cell
		var pd := dir
		var pt := want
		if want >= 1.0:
			pc = nxt
			pd = c["arrive_dir"]
			pt = want - 1.0
		if pc != cell and not _road.has(pc):
			pd = -dir
			pt = 0.0
		var probe := _pos_of(pc, pd, pt)
		if _blocked_at(c, probe, pd):
			# 站住：t 一点都不推进，车就停在原地等前车走
			c["stuck"] = float(c["stuck"]) + delta
			c["stop"] = float(c["stop"]) + delta
			continue
		if want >= 1.0:
			_advance(c)
			c["t"] = want - 1.0
		else:
			c["t"] = want
		_travelled += want - t
		c["stuck"] = 0.0
		c["stop"] = 0.0
		_stop_max = maxf(_stop_max, float(c["stop"]))

	_place()


## 行人是不是就在这条斑马线上（或正走到线边）
func _ped_near(g: Vector2i, peds: Array) -> bool:
	var c := _world(g)
	for p in peds:
		var v: Vector3 = p
		if absf(v.x - c.x) < 0.62 and absf(v.z - c.z) < 0.62:
			return true
	return false


## 把车摆到 probe 这个位置，会不会和别的车叠上。
## 已经叠着的一对放行 —— 否则一旦卡进去就永远出不来。
func _blocked_at(c: Dictionary, probe: Vector3, pdir: Vector2i) -> bool:
	var mine_now := _pos_of(c["cell"], c["dir"], float(c["t"]))
	for o in _cars:
		if o == c:
			continue
		var op := _pos_of(o["cell"], o["dir"], float(o["t"]))
		if not _hit(probe, pdir, op, o["dir"]):
			continue
		if _hit(mine_now, c["dir"], op, o["dir"]):
			continue     # 现在就叠着 → 别拦它，让它挪出去
		# 两边都卡了一会儿 → 按 rank 分先后，不然会在路口对着等到天荒地老。
		# 只拦"比我更该等"的那辆；两辆里必定有一辆先走，死锁就解开了。
		if float(c["stuck"]) > JAM_BREAK and float(o["stuck"]) > JAM_BREAK:
			if int(c["rank"]) < int(o["rank"]):
				continue
		return true
	return false


## 两个矩形（xz 平面）相交？
func _hit(pa: Vector3, da: Vector2i, pb: Vector3, db: Vector2i) -> bool:
	return _box(pa, da).intersects(_box(pb, db))


func _box(p: Vector3, dir: Vector2i) -> Rect2:
	var hx := HALF_LEN if dir.x != 0 else HALF_WID
	var hz := HALF_WID if dir.x != 0 else HALF_LEN
	return Rect2(p.x - hx, p.z - hz, hx * 2.0, hz * 2.0)


## 某格、某方向、进度 t 处的车心世界坐标（不含 y）
func _pos_of(cell: Vector2i, dir: Vector2i, t: float) -> Vector3:
	var a := _world(cell)
	var b := _world(cell + dir)
	var p := a.lerp(b, clampf(t, 0.0, 1.0))
	# 靠右行驶：沿行进方向的右侧偏半个车道
	var right := Vector3(float(dir.y), 0.0, -float(dir.x))
	return p + right * 0.17


## 一辆车在某格某方向、进度 t 处的包围盒（xz 平面）
func _box_at(cell: Vector2i, dir: Vector2i, t: float,
		hl: float = HALF_LEN, hw: float = HALF_WID) -> Rect2:
	var p := _pos_of(cell, dir, t)
	var hx := hl if dir.x != 0 else hw
	var hz := hw if dir.x != 0 else hl
	return Rect2(p.x - hx, p.z - hz, hx * 2.0, hz * 2.0)


## 诊断用：有没有两辆车真的叠在一起。
## 用的是**车身真实尺寸**（0.50 × 0.206），比防撞盒还小一圈 ——
## 拿防撞盒本身去量等于自己证明自己。
func overlaps() -> int:
	var n := 0
	for i in _cars.size():
		for j in range(i + 1, _cars.size()):
			var a: Dictionary = _cars[i]
			var b: Dictionary = _cars[j]
			var ra := _box_at(a["cell"], a["dir"], float(a["t"]), 0.25, 0.103)
			var rb := _box_at(b["cell"], b["dir"], float(b["t"]), 0.25, 0.103)
			if ra.intersects(rb):
				n += 1
	return n


## 诊断用：某一刻停在斑马线前等行人的车有几辆
func waiting() -> int:
	var n := 0
	for c in _cars:
		if float(c["wait"]) > 0.0:
			n += 1
	return n


## 诊断用：这一段时间里所有车一共走了多少格
func travelled() -> float:
	return _travelled


## 诊断 / 出图用：有没有车正停在 g 附近让行
func waiting_near(g: Vector2i, radius: float) -> bool:
	var c := _world(g)
	for car in _cars:
		if float(car["wait"]) <= 0.0:
			continue
		var p := _pos_of(car["cell"], car["dir"], float(car["t"]))
		if Vector2(p.x - c.x, p.z - c.z).length() < radius:
			return true
	return false


# --------------------------------------------------------------------------
# 路网
# --------------------------------------------------------------------------

func _dirs_at(g: Vector2i) -> Array:
	var out: Array = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _road.has(g + d):
			out.append(d)
	return out


func _advance(c: Dictionary) -> void:
	c["paused_at"] = NO_CELL      # 进了新格子：下一条斑马线重新算"点刹"次数
	var cell: Vector2i = c["cell"]
	var dir: Vector2i = c["dir"]
	var next: Vector2i = cell + dir
	if not _road.has(next):
		# 断头路：原地掉头
		c["dir"] = -dir
		c["arrive_dir"] = _choose_dir(c, cell + c["dir"], c["dir"])
		return
	c["cell"] = next
	c["dir"] = c["arrive_dir"]
	# 到站之后再掷下下格的方向：每格只掷一次，写进 arrive_dir
	c["arrive_dir"] = _choose_dir(c, next + (c["dir"] as Vector2i), c["dir"])


## 到了 g 这个格子、从 dir 方向进来，接下来往哪走：
## 偏向直行（55%），否则随机拐 —— 不偏向直行的话，车会在路口一直转圈；
## 完全直行的话，路线又变成铁轨。掷骰子用的是**这辆车自己**的 rng，
## 所以同在一条街上的车不会像复制粘贴一样走同一条路线。
func _choose_dir(c: Dictionary, g: Vector2i, dir: Vector2i) -> Vector2i:
	var options: Array = []
	for d in _dirs_at(g):
		if d == -dir:
			continue
		options.append(d)
	if options.is_empty():
		return -dir
	var r: RandomNumberGenerator = c["rng"]
	if options.has(dir) and r.randf() < 0.55:
		return dir
	return options[r.randi_range(0, options.size() - 1)]


## 诊断：最长的一次"连续不动"有多久（秒）。用来验车会不会永远停在一个地方。
func longest_stop() -> float:
	return _stop_max


func car_count() -> int:
	return _cars.size()


## 诊断：停住超过 secs 秒的车有几辆
func stopped_over(secs: float) -> int:
	var n := 0
	for c in _cars:
		if float(c["stop"]) > secs:
			n += 1
	return n


func _world(g: Vector2i) -> Vector3:
	# 铺地抬起来了 2.2cm，车跟着抬，不然轮子会陷进路面
	return Vector3(float(g.x) * GridCity.CELL, 0.0, float(g.y) * GridCity.CELL)


func _place() -> void:
	for c in _cars:
		var p := _pos_of(c["cell"], c["dir"], float(c["t"]))
		var d: Vector2i = c["dir"]
		var node: Node3D = c["node"]
		node.position = p + Vector3(0.0, 0.0244, 0.0)
		node.rotation.y = atan2(-float(d.x), -float(d.y))


# --------------------------------------------------------------------------
# 车模
# --------------------------------------------------------------------------

func _make_car(i: int) -> Node3D:
	var car := Node3D.new()
	car.name = "Car%d" % i
	var body_c: Color = CAR_COLORS[i % CAR_COLORS.size()]

	# 一辆车要能被认出来，靠的是「侧影」：低而长的车身 + 明显更窄更矮的车厢。
	# 三件套，从下往上：裙边（压暗）→ 车身（本色）→ 车厢（深色玻璃）+ 薄薄的车顶盖。

	# 裙边：比车身窄一圈、压暗，做出"车身离地"的那道阴影缝
	var skirt := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.192, 0.036, 0.430)
	skirt.mesh = sb
	skirt.position = Vector3(0.0, 0.038, 0.0)
	skirt.material_override = GhibliStyle.flat(body_c.darkened(0.30))
	car.add_child(skirt)

	# 车身：整个车最宽的一层，四角（轮子）从它两侧探出来
	var body := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.206, 0.070, 0.500)
	body.mesh = bb
	body.position = Vector3(0.0, 0.083, 0.0)
	body.material_override = GhibliStyle.flat(body_c)
	car.add_child(body)

	# 车厢：明显比车身窄（两侧各让 8mm），玻璃盒整体偏后
	var glass := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.190, 0.080, 0.276)
	glass.mesh = gb
	glass.position = Vector3(0.0, 0.151, 0.018)
	glass.material_override = GhibliStyle.flat(GLASS)
	car.add_child(glass)

	# 车顶盖：**必须比玻璃舱小一圈**。这是从等距视角能不能认出"车"的关键 ——
	# 顶盖若是比玻璃大，从上往下看就只剩一整块车身色，读作一个方箱子；
	# 内缩之后，顶上会露出"车身色 → 一圈深色玻璃 → 车顶"三层，
	# 一眼就是辆带风挡的车。顶盖用车身本色，不用提亮 —— 提亮会把视线
	# 吸到那块顶板上，反而更像"盖了个盖子"。
	var roof := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(0.158, 0.017, 0.238)
	roof.mesh = rb
	roof.position = Vector3(0.0, 0.198, 0.018)
	roof.material_override = GhibliStyle.flat(body_c)
	car.add_child(roof)

	# 前后窗：贴着玻璃舱的前后两面，稍浅一点，让"窗"有层次
	for sz in [-1.0, 1.0]:
		var win := MeshInstance3D.new()
		var wmb := BoxMesh.new()
		wmb.size = Vector3(0.148, 0.054, 0.004)
		win.mesh = wmb
		win.position = Vector3(0.0, 0.153, 0.018 + sz * 0.139)
		win.material_override = GhibliStyle.flat(GLASS.lightened(0.18))
		car.add_child(win)

	# 四个轮子：轮心推到车身半宽（0.103）之外，加半厚的 0.020，
	# 保证从任何水平角看都有一整圈黑轮胎露在车身外面。
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var w := MeshInstance3D.new()
			var wm := CylinderMesh.new()
			wm.top_radius = 0.054
			wm.bottom_radius = 0.054
			wm.height = 0.040
			w.mesh = wm
			w.rotation_degrees = Vector3(0, 0, 90)
			w.position = Vector3(sx * 0.114, 0.054, sz * 0.172)
			w.material_override = GhibliStyle.flat(WHEEL)
			car.add_child(w)

	# 车头灯：夜里跟着一起亮（GhibliStyle.glow 的材质会被 set_night 统一提亮）
	for sx in [-1.0, 1.0]:
		var l := MeshInstance3D.new()
		var lm := SphereMesh.new()
		lm.radius = 0.019
		lm.height = 0.038
		l.mesh = lm
		l.position = Vector3(sx * 0.066, 0.098, -0.248)
		l.material_override = GhibliStyle.glow(Color("ffe9b8"))
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(l)

	# 尾灯：一小条暗红，车尾才不像"另一头车头"
	for sx in [-1.0, 1.0]:
		var t := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.030, 0.014, 0.006)
		t.mesh = tm
		t.position = Vector3(sx * 0.074, 0.100, 0.249)
		t.material_override = GhibliStyle.flat(Color("b8564e"))
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(t)

	for m in car.get_children():
		if m is MeshInstance3D:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return car
