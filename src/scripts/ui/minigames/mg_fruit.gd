# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 水果店 · 切水果
##
## 水果从下面抛上来 —— 真的走抛物线：初速 + 每帧加重力，所以越高的果子
## 落下来越快，斜着抛的会画出一道弧。鼠标按住划过果子就是一刀。
##
## 切到 120 分算赢。掉到地上不扣分，但漏掉 12 个这一局就结束 ——
## 这样"手忙脚乱"会输，而"切得准不快"还有救。

const G := 880.0
const R := 24.0
const MISS_LIMIT := 12

const KINDS := [
	{"c": Color("5f9b56"), "flesh": Color("e2685f"), "p": 10, "r": 26.0},   # 西瓜
	{"c": Color("e08a3c"), "flesh": Color("f2b45e"), "p": 10, "r": 22.0},   # 橙子
	{"c": Color("cf5f52"), "flesh": Color("f0dcc0"), "p": 10, "r": 21.0},   # 苹果
	{"c": Color("e8c84e"), "flesh": Color("f6e6a2"), "p": 10, "r": 19.0},   # 柠檬
	{"c": Color("8a6a4a"), "flesh": Color("a8c86a"), "p": 15, "r": 20.0},   # 猕猴桃
	{"c": Color("f0cf5e"), "flesh": Color("fff3c4"), "p": 25, "r": 18.0},   # 金苹果
]

var _fruit: Array = []
var _halves: Array = []
var _juice: Array = []
var _trail: Array = []
var _spawn_t := 0.6
var _missed := 0
var _sliced := 0
var _rng := RandomNumberGenerator.new()
var _drag := false
var _last_pt := Vector2.ZERO
var _t := 0.0


func game_title() -> String:
	return "水果店 · 切水果"


func game_win_score() -> int:
	return 120


func game_budget() -> int:
	return 9999


## 切水果是无限局：漏 12 个才结束，达标先停一下问"继续 / 收手"
func is_endless() -> bool:
	return true


func game_rule() -> String:
	return "按住鼠标划过水果 · 西瓜橙子 +10、猕猴桃 +15、金苹果 +25 · 攒到 120 算赢 · 漏掉 12 个结束"


func score_name() -> String:
	return "切开"


func _new_game() -> void:
	super()
	_rng.randomize()
	_fruit = []
	_halves = []
	_juice = []
	_trail = []
	_spawn_t = 0.45
	_missed = 0
	_sliced = 0
	_t = 0.0
	_drag = false
	_status_lbl.text = "按住鼠标，划过水果"
	queue_redraw()


func _process(delta: float) -> void:
	if over:
		return
	_t += delta

	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_launch()
		_spawn_t = _rng.randf_range(0.55, 0.85) * lerpf(1.0, 0.82,
			clampf(_t / 60.0, 0.0, 1.0))

	# 水果：抛物线
	var keep: Array = []
	for f in _fruit:
		var d: Dictionary = f
		d["vy"] = float(d["vy"]) + G * delta
		d["x"] = float(d["x"]) + float(d["vx"]) * delta
		d["y"] = float(d["y"]) + float(d["vy"]) * delta
		d["rot"] = float(d["rot"]) + float(d["spin"]) * delta
		if float(d["y"]) > BOARD.end.y + 46.0:
			# 漏掉了
			_missed += 1
			_status_lbl.text = "漏掉一个 · 已经漏了 %d / %d 个" % [_missed, MISS_LIMIT]
			if _missed >= MISS_LIMIT:
				_end_game("漏掉太多了 —— 本局切开 %d 个。" % _sliced)
				return
			continue
		keep.append(d)
	_fruit = keep

	# 切开的两半 + 汁水，都受重力
	var hk: Array = []
	for h in _halves:
		var d: Dictionary = h
		d["vy"] = float(d["vy"]) + G * delta
		d["x"] = float(d["x"]) + float(d["vx"]) * delta
		d["y"] = float(d["y"]) + float(d["vy"]) * delta
		d["rot"] = float(d["rot"]) + float(d["spin"]) * delta
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) > 0.0 and float(d["y"]) < BOARD.end.y + 60.0:
			hk.append(d)
	_halves = hk

	var jk: Array = []
	for j in _juice:
		var d: Dictionary = j
		d["vy"] = float(d["vy"]) + G * delta
		d["x"] = float(d["x"]) + float(d["vx"]) * delta
		d["y"] = float(d["y"]) + float(d["vy"]) * delta
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) > 0.0:
			jk.append(d)
	_juice = jk

	# 刀光拖尾：0.18 秒就散
	var tk: Array = []
	for p in _trail:
		var d: Dictionary = p
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) > 0.0:
			tk.append(d)
	_trail = tk

	queue_redraw()


## 抛一个水果上来：从下沿出发，朝画面中间偏一点，画一道抛物线
func _launch() -> void:
	var roll := _rng.randf()
	var kind := 0
	if roll > 0.94:
		kind = 5
	elif roll > 0.80:
		kind = 4
	else:
		kind = _rng.randi() % 4
	var k: Dictionary = KINDS[kind]
	var x := _rng.randf_range(BOARD.position.x + 70.0, BOARD.end.x - 70.0)
	var vy := -_rng.randf_range(620.0, 760.0)
	# 落点尽量还在画面里：空中时间 ≈ 2|vy|/G，横向别飘太远
	var air := 2.0 * absf(vy) / G
	var vx := _rng.randf_range(-90.0, 90.0)
	_fruit.append({
		"x": x,
		"y": BOARD.end.y + 30.0,
		"vx": vx,
		"vy": vy,
		"r": float(k["r"]),
		"kind": kind,
		"rot": _rng.randf_range(0.0, TAU),
		"spin": _rng.randf_range(-2.0, 2.0),
		"air": air,
	})


func _slice_at(a: Vector2, b: Vector2) -> void:
	var dir := b - a
	var len2 := dir.length_squared()
	if len2 < 36.0:
		return
	var keep: Array = []
	for f in _fruit:
		var d: Dictionary = f
		var c := Vector2(float(d["x"]), float(d["y"]))
		# 点到线段的距离 < 半径就算切到
		var t := clampf((c - a).dot(dir) / len2, 0.0, 1.0)
		var near: Vector2 = a + dir * t
		if c.distance_to(near) <= float(d["r"]) * 0.95:
			_slice_one(d, dir.normalized())
		else:
			keep.append(d)
	_fruit = keep


func _slice_one(d: Dictionary, n: Vector2) -> void:
	var kind := int(d["kind"])
	var k: Dictionary = KINDS[kind]
	var c := Vector2(float(d["x"]), float(d["y"]))
	var pts := int(k["p"])
	_add(pts)
	_sliced += 1
	_status_lbl.text = "切开一个 · %d 分（%d 个）" % [score, _sliced]
	# 两半朝刀的两侧飞开
	var base := n.orthogonal()
	for s in [-1.0, 1.0]:
		_halves.append({
			"x": c.x,
			"y": c.y,
			"vx": base.x * s * 150.0 + n.x * 40.0,
			"vy": base.y * s * 150.0 + n.y * 40.0 - 60.0,
			"r": float(k["r"]),
			"rot": atan2(n.y, n.x) + (0.0 if s > 0 else PI),
			"spin": s * 2.4,
			"c": k["c"],
			"flesh": k["flesh"],
			"life": 1.5,
		})
	# 汁水
	for i in 6:
		var a: float = _rng.randf_range(0.0, TAU)
		_juice.append({
			"x": c.x, "y": c.y,
			"vx": cos(a) * _rng.randf_range(30.0, 130.0),
			"vy": sin(a) * _rng.randf_range(30.0, 130.0) - 60.0,
			"r": _rng.randf_range(1.6, 3.4),
			"c": k["flesh"],
			"life": _rng.randf_range(0.35, 0.7),
		})


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		_drag = mb.pressed
		_last_pt = mb.position
		if mb.pressed:
			_trail.append({"p": mb.position, "life": 0.18})
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not _drag:
			return
		var p := mm.position
		_trail.append({"p": p, "life": 0.18})
		if _trail.size() > 24:
			_trail.pop_front()
		_slice_at(_last_pt, p)
		_last_pt = p


func _draw() -> void:
	# 案板：一块暖色的木台，四周压一道深边
	_round_rect(BOARD, Color(0.86, 0.78, 0.64), 12.0)
	draw_rect(Rect2(BOARD.position + Vector2(6, 6), BOARD.size - Vector2(12, 12)),
		Color(0.90, 0.83, 0.70))
	# 木纹
	for i in 7:
		var y := BOARD.position.y + 30.0 + float(i) * 56.0
		draw_line(Vector2(BOARD.position.x + 12, y), Vector2(BOARD.end.x - 12, y),
			Color(0.80, 0.71, 0.56, 0.35), 1.2)
	draw_rect(BOARD, LINE, false, 1.0)

	# 果皮 + 高光
	for f in _fruit:
		var d: Dictionary = f
		var k: Dictionary = KINDS[int(d["kind"])]
		var c := Vector2(float(d["x"]), float(d["y"]))
		var r := float(d["r"])
		draw_circle(c, r, k["c"])
		draw_circle(c + Vector2(-r * 0.32, -r * 0.34), r * 0.24,
			Color(1, 1, 1, 0.38))
		# 梗
		var ang := float(d["rot"])
		var stem := c + Vector2(cos(ang), sin(ang)) * (r * 0.92)
		draw_line(stem, stem + Vector2(0, -r * 0.28), Color(0.42, 0.33, 0.22), 2.0)

	# 切开的两半：半圆 + 一刀亮边
	for h in _halves:
		var d: Dictionary = h
		var c := Vector2(float(d["x"]), float(d["y"]))
		var r := float(d["r"])
		var ang := float(d["rot"])
		var pts := PackedVector2Array()
		for i in 11:
			var a: float = -PI * 0.5 + PI * float(i) / 10.0
			pts.append(c + Vector2(cos(a), sin(a)).rotated(ang) * r * 0.94)
		draw_colored_polygon(pts, d["flesh"])
		draw_arc(c, r * 0.94, ang - PI * 0.5, ang + PI * 0.5, 10, d["c"], 3.0)
		# 籽
		for s in 3:
			var a2: float = ang + (float(s) - 1.0) * 0.35
			draw_circle(c + Vector2(cos(a2), sin(a2)) * (r * 0.45), 1.8,
				Color(0.25, 0.22, 0.18, 0.75))

	# 汁水
	for j in _juice:
		var d2: Dictionary = j
		draw_circle(Vector2(float(d2["x"]), float(d2["y"])), float(d2["r"]), d2["c"])

	# 刀光
	var n := _trail.size()
	for i in range(1, n):
		var p0: Vector2 = (_trail[i - 1] as Dictionary)["p"]
		var p1: Vector2 = (_trail[i] as Dictionary)["p"]
		var a: float = clampf(float((_trail[i] as Dictionary)["life"]) / 0.18, 0.0, 1.0)
		draw_line(p0, p1, Color(1, 1, 1, 0.72 * a), 3.0 + 4.0 * a)
		draw_line(p0, p1, Color(0.62, 0.79, 0.62, 0.60 * a), 1.4 + 1.6 * a)

	# 地板上的漏掉计数
	_text(Vector2(BOARD.position.x + 12, BOARD.end.y - 10),
		"漏掉 %d / %d" % [_missed, MISS_LIMIT], 13,
		Color(0.35, 0.30, 0.24))

	if over:
		_round_rect(Rect2(BOARD.position.x, BOARD.position.y + 150, BOARD.size.x, 76),
			Color(1, 1, 1, 0.92), 12.0)
		_text(Vector2(BOARD.position.x, BOARD.position.y + 200), "本局结束", 26, INK,
			HORIZONTAL_ALIGNMENT_CENTER, BOARD.size.x)
