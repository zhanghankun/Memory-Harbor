# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 天文台 · 连连看
##
## 8×8 的星图，八种星象各四对。点两颗一样的，如果它们之间能画出一条
## **拐不超过两个弯**、且不穿过别的星星的线，就一起消失。
##
## 为什么是星星而不是水果：这间是天文台，牌面上一律画星象（圆、三角、
## 六芒、月牙……），颜色各不一样。
##
## 每消一对 +12，点错也花一步（但不扣分）；一局 40 步，攒到 120 算赢。

const N := 8
const PAD := 10.0

const TYPES := [
	{"col": Color(0.86, 0.66, 0.38)},   # 圆 · 琥珀
	{"col": Color(0.55, 0.70, 0.78)},   # 三角 · 雾蓝
	{"col": Color(0.72, 0.80, 0.58)},   # 方 · 苔绿
	{"col": Color(0.85, 0.60, 0.60)},   # 六芒 · 陶红
	{"col": Color(0.70, 0.62, 0.80)},   # 月牙 · 藕紫
	{"col": Color(0.90, 0.80, 0.55)},   # 环 · 麦黄
	{"col": Color(0.60, 0.78, 0.72)},   # 水滴 · 青瓷
	{"col": Color(0.78, 0.70, 0.62)},   # 菱形 · 灰褐
]

var _grid: Array = []          # int，-1 = 空
var _sel := Vector2i(-1, -1)
var _flash: Array = []         # 刚消掉的两格，画一个圈提示
var _flash_t := 0.0
var _pairs := 0
var _rng := RandomNumberGenerator.new()


func game_title() -> String:
	return "天文台 · 连连看"


func game_win_score() -> int:
	return 120


func game_budget() -> int:
	return 40


func game_rule() -> String:
	return "点两颗一样的星象 · 连线拐弯不超过两次就能消 · 一对 +12 · 一局 40 步 · 攒到 120 算赢"


func score_name() -> String:
	return "连线"


func _new_game() -> void:
	super()
	_rng.randomize()
	_sel = Vector2i(-1, -1)
	_flash = []
	_flash_t = 0.0
	_pairs = 0
	_grid = []
	for i in N * N:
		_grid.append(-1)
	# 每 4 格一种，正好每种 8 颗 = 4 对
	var pool: Array = []
	for t in TYPES.size():
		for k in 8:
			pool.append(t)
	pool.shuffle()
	for i in pool.size():
		_grid[i] = int(pool[i])
	_status_lbl.text = "找两颗一样的星，连线拐弯不超过两次"
	queue_redraw()


func _cell_at(pos: Vector2) -> Vector2i:
	var inner := _board_rect()
	if not inner.has_point(pos):
		return Vector2i(-1, -1)
	var cell := inner.size.x / float(N)
	var gx := int((pos.x - inner.position.x) / cell)
	var gy := int((pos.y - inner.position.y) / cell)
	if gx < 0 or gx >= N or gy < 0 or gy >= N:
		return Vector2i(-1, -1)
	return Vector2i(gx, gy)


func _board_rect() -> Rect2:
	var side: float = minf(BOARD.size.x, BOARD.size.y) - PAD * 2.0
	side = floor(side / float(N)) * float(N)
	return Rect2(BOARD.position + (BOARD.size - Vector2(side, side)) * 0.5,
		Vector2(side, side))


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if not (event is InputEventMouseButton and event.pressed):
		return
	if (event as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
		return
	var g := _cell_at(event.position)
	if g.x < 0:
		return
	_tap(g)


func _tap(g: Vector2i) -> void:
	if int(_grid[g.y * N + g.x]) < 0:
		return
	if _sel.x < 0:
		_sel = g
		queue_redraw()
		return
	if _sel == g:
		_sel = Vector2i(-1, -1)
		queue_redraw()
		return
	var a := _sel
	var b := g
	_sel = Vector2i(-1, -1)
	if int(_grid[a.y * N + a.x]) != int(_grid[b.y * N + b.x]):
		_status_lbl.text = "这两颗不一样"
		_spend(1)
		queue_redraw()
		return
	if not _can_connect(a, b):
		_status_lbl.text = "连不上 —— 中间挡着了，或者要拐三次"
		_spend(1)
		queue_redraw()
		return
	# 消掉这一对
	_grid[a.y * N + a.x] = -1
	_grid[b.y * N + b.x] = -1
	_flash = [a, b]
	_flash_t = 0.5
	_pairs += 1
	_add(12)
	_status_lbl.text = "连上了 · +12　已消 %d 对" % _pairs
	_spend(1)
	queue_redraw()


# --------------------------------------------------------------------------
# 连线判定：从 A 一格一格走出去，最多拐两次弯
# --------------------------------------------------------------------------

## 这一格能不能站人（空、或者是终点、或者是棋盘外面那一圈）
func _passable(g: Vector2i, target: Vector2i) -> bool:
	if g == target:
		return true
	# 允许走到棋盘外的一圈：连连看的线可以从外面绕
	if g.x < 0 or g.x >= N or g.y < 0 or g.y >= N:
		return g.x >= -1 and g.x <= N and g.y >= -1 and g.y <= N
	return int(_grid[g.y * N + g.x]) < 0


func _can_connect(a: Vector2i, b: Vector2i) -> bool:
	# 记录"到这一格、朝这个方向、拐了几次"，同一状态不重复走
	var seen := {}
	var queue: Array = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		queue.append({"p": a, "d": d, "t": 0})
	while not queue.is_empty():
		var cur: Dictionary = queue.pop_front()
		var p: Vector2i = cur["p"]
		var d: Vector2i = cur["d"]
		var t: int = cur["t"]
		var np := p + d
		if np == b:
			return true
		if not _passable(np, b):
			continue
		var key := "%d,%d,%d,%d,%d" % [np.x, np.y, d.x, d.y, t]
		if seen.has(key):
			continue
		seen[key] = true
		# 直着走
		queue.append({"p": np, "d": d, "t": t})
		# 拐弯（还有拐弯额度的话）
		if t < 2:
			for nd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nv: Vector2i = nd
				if nv == d or nv == -d:
					continue
				queue.append({"p": np, "d": nv, "t": t + 1})
	return false


func _process(delta: float) -> void:
	if _flash_t <= 0.0:
		return
	_flash_t -= delta
	queue_redraw()


func _draw() -> void:
	var inner := _board_rect()
	_round_rect(BOARD, Color(0.94, 0.94, 0.96), 10.0)
	draw_rect(BOARD, LINE, false, 1.0)
	_round_rect(inner, Color(0.12, 0.14, 0.22), 8.0)

	var cell := inner.size.x / float(N)
	for gy in N:
		for gx in N:
			var v := int(_grid[gy * N + gx])
			var c := inner.position + Vector2((float(gx) + 0.5) * cell,
				(float(gy) + 0.5) * cell)
			var sel := _sel == Vector2i(gx, gy)
			if v < 0:
				# 空格：一颗很淡的星点，让人看得出网格
				draw_circle(c, 1.6, Color(1, 1, 1, 0.13))
				continue
			var col: Color = (TYPES[v] as Dictionary)["col"]
			if sel:
				draw_circle(c, cell * 0.46, Color(1, 1, 1, 0.22))
			_draw_glyph(c, cell * 0.30, v, col)

	# 刚消掉的两格：画一圈
	if _flash_t > 0.0:
		for f in _flash:
			var g: Vector2i = f
			var c := inner.position + Vector2((float(g.x) + 0.5) * cell,
				(float(g.y) + 0.5) * cell)
			draw_arc(c, cell * 0.42, 0, TAU, 18, Color(1, 1, 1, _flash_t * 1.6), 2.0)


## 八种星象：圆 / 三角 / 方 / 六芒 / 月牙 / 环 / 水滴 / 菱形
func _draw_glyph(c: Vector2, r: float, v: int, col: Color) -> void:
	match v:
		0:
			draw_circle(c, r, col)
		1:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -r), c + Vector2(r * 0.92, r * 0.78),
				c + Vector2(-r * 0.92, r * 0.78)]), col)
		2:
			draw_rect(Rect2(c - Vector2(r, r) * 0.86, Vector2(r, r) * 1.72), col)
		3:
			for k in 2:
				var rot := PI / 3.0 * float(k)
				var pts := PackedVector2Array()
				for i in 3:
					var a := TAU * float(i) / 3.0 - PI * 0.5 + rot
					pts.append(c + Vector2(cos(a), sin(a)) * r)
				draw_colored_polygon(pts, col)
		4:
			draw_circle(c, r, col)
			draw_circle(c + Vector2(r * 0.52, -r * 0.42), r * 0.86,
				Color(0.12, 0.14, 0.22))
		5:
			draw_arc(c, r * 0.86, 0, TAU, 22, col, r * 0.34)
		6:
			var pts2 := PackedVector2Array()
			for i in 13:
				var a2 := TAU * float(i) / 12.0
				# 上尖下圆的水滴：越往上越收
				var rr := r * (1.0 - 0.55 * maxf(0.0, -sin(a2)))
				pts2.append(c + Vector2(cos(a2) * rr, sin(a2) * rr * 1.15))
			draw_colored_polygon(pts2, col)
		7:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -r), c + Vector2(r * 0.80, 0),
				c + Vector2(0, r), c + Vector2(-r * 0.80, 0)]), col)
