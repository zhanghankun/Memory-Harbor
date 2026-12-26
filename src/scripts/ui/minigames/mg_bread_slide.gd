# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 面包房 · 面包出逃（华容道）
##
## 四乘四的烤盘上码着面包：一只占两格见方的大圆面包、两袋长棍、一条吐司、
## 四个小圆面包。右下角是"炉口"—— 把大圆面包挪到那儿，就算出炉。
##
## 面包只能整块推，不能从缝里挤过去；一步花 1 步，一局 60 步。
## 这盘的解法是 24 步（我算过最短解），够想一想，又不至于卡死人。
##
## 操作：拖一下面包（或点中它再按方向键）；贴着空位的才能动。

## 每一块：名字 / 左上角格 / 宽 / 高 / 画法
##   loaf  大圆面包（2×2）    baguette 长棍（1×2）    toast 吐司（2×1）
##   bun   小圆面包（1×1）
const LEVELS := [
[
	{"id": "big", "x": 0, "y": 0, "w": 2, "h": 2, "art": "loaf"},
	{"id": "d", "x": 2, "y": 0, "w": 2, "h": 1, "art": "toast"},
	{"id": "b", "x": 2, "y": 1, "w": 1, "h": 2, "art": "baguette"},
	{"id": "c", "x": 3, "y": 1, "w": 1, "h": 2, "art": "baguette"},
	{"id": "e", "x": 3, "y": 3, "w": 1, "h": 1, "art": "bun"},
	{"id": "f", "x": 0, "y": 3, "w": 1, "h": 1, "art": "bun"},
	{"id": "g", "x": 1, "y": 3, "w": 1, "h": 1, "art": "bun"},
	{"id": "h", "x": 2, "y": 3, "w": 1, "h": 1, "art": "bun"},
],
[
	{"id": "big", "x": 0, "y": 2, "w": 2, "h": 2, "art": "loaf"},
	{"id": "d", "x": 2, "y": 0, "w": 2, "h": 1, "art": "toast"},
	{"id": "b", "x": 2, "y": 1, "w": 1, "h": 2, "art": "baguette"},
	{"id": "c", "x": 3, "y": 1, "w": 1, "h": 2, "art": "baguette"},
	{"id": "e", "x": 0, "y": 0, "w": 1, "h": 1, "art": "bun"},
	{"id": "f", "x": 1, "y": 0, "w": 1, "h": 1, "art": "bun"},
	{"id": "g", "x": 0, "y": 1, "w": 1, "h": 1, "art": "bun"},
	{"id": "h", "x": 1, "y": 1, "w": 1, "h": 1, "art": "bun"},
],
[
	{"id": "big", "x": 0, "y": 1, "w": 2, "h": 2, "art": "loaf"},
	{"id": "d", "x": 2, "y": 0, "w": 1, "h": 2, "art": "baguette"},
	{"id": "b", "x": 3, "y": 0, "w": 1, "h": 2, "art": "baguette"},
	{"id": "c", "x": 2, "y": 2, "w": 2, "h": 1, "art": "toast"},
	{"id": "e", "x": 0, "y": 0, "w": 1, "h": 1, "art": "bun"},
	{"id": "f", "x": 1, "y": 0, "w": 1, "h": 1, "art": "bun"},
	{"id": "g", "x": 0, "y": 3, "w": 1, "h": 1, "art": "bun"},
	{"id": "h", "x": 1, "y": 3, "w": 1, "h": 1, "art": "bun"},
]
]

var START: Array = LEVELS[0]


func level_count() -> int:
	return LEVELS.size()


func load_level(i: int) -> void:
	START = LEVELS[clampi(i, 0, LEVELS.size() - 1)]

const W := 4
const H := 4
const GOAL := Vector2i(2, 2)     # 大圆面包的左上角要挪到这儿（右下角 2×2 = 炉口）

const CRUST := Color("c98a4b")
const CRUST_D := Color("8a5626")
const CRUMB := Color("f0cf9c")
const CRUMB_L := Color("f8e6c4")

var _parts: Array = []
var _sel := -1
var _moves := 0
var _drag := -1
var _drag_at := Vector2.ZERO
var _tile := 88.0
var _origin := Vector2.ZERO
## 提示：高亮哪一块、往哪边推、还差几步
var _hint_piece := -1
var _hint_dx := 0
var _hint_dy := 0
var _hint_steps := -1
var _hint_t := 0.0
var _hints := 0

const DIRS := [[1, 0], [-1, 0], [0, 1], [0, -1]]
## 一块面包最多挪几步还是找不到解就放弃（正常盘面三十几步就到底了）
const HINT_MAX_DEPTH := 40
const HINT_MAX_NODES := 90000


func game_title() -> String:
	return "面包房 · 面包出逃"


func game_rule() -> String:
	return "拖一下面包 / 点中后按方向键 · 把大圆面包推到右下角的炉口 · 卡住了点「提示」"


func game_win_score() -> int:
	return 100


func game_budget() -> int:
	return 60


func score_name() -> String:
	return "出炉"


func has_hint() -> bool:
	return true


func _new_game() -> void:
	super()
	_parts = []
	for p in START:
		_parts.append((p as Dictionary).duplicate())
	_sel = -1
	_moves = 0
	_hint_piece = -1
	_hint_steps = -1
	_hints = 0
	_status_lbl.text = "把大圆面包推到右下角的炉口 · 卡住了点「提示」"
	queue_redraw()


# --------------------------------------------------------------------------
# 规则
# --------------------------------------------------------------------------

func _occupant(x: int, y: int, skip: int) -> int:
	for i in _parts.size():
		if i == skip:
			continue
		var p: Dictionary = _parts[i]
		if x >= int(p["x"]) and x < int(p["x"]) + int(p["w"]) \
				and y >= int(p["y"]) and y < int(p["y"]) + int(p["h"]):
			return i
	return -1


func _can(piece: int, dx: int, dy: int) -> bool:
	var p: Dictionary = _parts[piece]
	var nx: int = int(p["x"]) + dx
	var ny: int = int(p["y"]) + dy
	if nx < 0 or ny < 0 or nx + int(p["w"]) > W or ny + int(p["h"]) > H:
		return false
	for a in int(p["w"]):
		for b in int(p["h"]):
			if _occupant(nx + a, ny + b, piece) >= 0:
				return false
	return true


func _try_move(piece: int, dx: int, dy: int) -> void:
	if over:
		return
	if piece < 0 or not _can(piece, dx, dy):
		return
	var p: Dictionary = _parts[piece]
	p["x"] = int(p["x"]) + dx
	p["y"] = int(p["y"]) + dy
	_moves += 1
	# 动过之后那个箭头就不作数了 —— 留着会指着已经挪开的面包
	_hint_piece = -1
	_hint_steps = -1
	if str(p["id"]) == "big":
		# 大面包一动，就离炉口近一点 —— 每一步都给分，卡住也能拿点
		_add(6)
	_spend(1)
	_status_lbl.text = "挪了 %d 下 · 把大圆面包推到右下角的炉口" % _moves
	queue_redraw()
	if over:
		return
	var big: Dictionary = _parts[0]
	if Vector2i(int(big["x"]), int(big["y"])) == GOAL:
		_add(60)
		if not won:
			_declare_win()
		_end_game("大圆面包出炉了 · 一共挪了 %d 下。" % _moves)


# --------------------------------------------------------------------------
# 提示：从当前盘面 BFS 到"大圆面包落在炉口"
# --------------------------------------------------------------------------
##
## 盘面很小（8 块 × 16 格），一次广度优先搜到底也就几万个状态 ——
## 点一下提示等几百毫秒，换回来的是"真的最短的那一步"，比随手给个方向靠谱。
## 搜不到（理论上不会）就什么都不做，让玩家自己再想想。

func _cells_now() -> PackedInt32Array:
	var cells := PackedInt32Array()
	for p in _parts:
		cells.append(int(p["y"]) * W + int(p["x"]))
	return cells


func _key(cells: PackedInt32Array) -> String:
	var s := ""
	for c in cells:
		s += String.chr(48 + int(c))
	return s


func _occ(cells: PackedInt32Array) -> PackedInt32Array:
	var occ := PackedInt32Array()
	occ.resize(W * H)
	occ.fill(-1)
	for i in cells.size():
		var pw: int = int(START[i]["w"])
		var ph: int = int(START[i]["h"])
		var cx: int = int(cells[i]) % W
		var cy: int = int(cells[i]) / W
		for a in pw:
			for b in ph:
				occ[(cy + b) * W + cx + a] = i
	return occ


## 返回 {steps, piece, dx, dy}；已经到炉口就 {steps: 0}；想不出来就 {}
func solve_hint() -> Dictionary:
	var root := _cells_now()
	var goal_cell: int = GOAL.y * W + GOAL.x
	if int(root[0]) == goal_cell:
		return {"steps": 0, "piece": -1, "dx": 0, "dy": 0}
	var dist := {_key(root): 0}
	var first := {}
	var q: Array = [root]
	var head := 0
	while head < q.size() and dist.size() < HINT_MAX_NODES:
		var cur: PackedInt32Array = q[head]
		head += 1
		var ck := _key(cur)
		var d: int = int(dist[ck])
		if d >= HINT_MAX_DEPTH:
			continue
		var occ := _occ(cur)
		for i in cur.size():
			var pw: int = int(START[i]["w"])
			var ph: int = int(START[i]["h"])
			var cx: int = int(cur[i]) % W
			var cy: int = int(cur[i]) / W
			for k in DIRS.size():
				var dx: int = DIRS[k][0]
				var dy: int = DIRS[k][1]
				var nx: int = cx + dx
				var ny: int = cy + dy
				if nx < 0 or ny < 0 or nx + pw > W or ny + ph > H:
					continue
				var free := true
				for a in pw:
					for b in ph:
						var oi: int = int(occ[(ny + b) * W + nx + a])
						if oi >= 0 and oi != i:
							free = false
							break
					if not free:
						break
				if not free:
					continue
				var np := cur.duplicate()
				np[i] = ny * W + nx
				var nk := _key(np)
				if dist.has(nk):
					continue
				dist[nk] = d + 1
				# 记住"从起点走的第一步"：后面的状态一路沿用它
				first[nk] = Vector3i(i, dx, dy) if d == 0 else first[ck]
				if i == 0 and int(np[0]) == goal_cell:
					var fm: Vector3i = first[nk]
					return {"steps": d + 1, "piece": fm.x, "dx": fm.y, "dy": fm.z}
				q.append(np)
	return {}


func _art_name(art: String) -> String:
	match art:
		"loaf":
			return "大圆面包"
		"baguette":
			return "长棍"
		"toast":
			return "吐司"
		_:
			return "小圆面包"


func _dir_name(dx: int, dy: int) -> String:
	if dx > 0:
		return "右"
	if dx < 0:
		return "左"
	if dy > 0:
		return "下"
	return "上"


func _on_hint() -> void:
	if over:
		return
	var h := solve_hint()
	if h.is_empty():
		_status_lbl.text = "这一步算不出来了 —— 换一块面包再点「提示」"
		return
	if int(h["steps"]) <= 0:
		_status_lbl.text = "大圆面包已经在炉口了"
		return
	_hint_piece = int(h["piece"])
	_hint_dx = int(h["dx"])
	_hint_dy = int(h["dy"])
	_hint_steps = int(h["steps"])
	_hint_t = 0.0
	_hints += 1
	_sel = _hint_piece
	var p: Dictionary = _parts[_hint_piece]
	_status_lbl.text = "提示 %d：把「%s」往%s推一格 · 还差 %d 步" % [
		_hints, _art_name(str(p["art"])), _dir_name(_hint_dx, _hint_dy), _hint_steps]
	queue_redraw()


## 把鼠标坐标换算成格子
func _cell_at(pos: Vector2) -> Vector2i:
	var d := (pos - _origin) / _tile
	return Vector2i(int(floor(d.x)), int(floor(d.y)))


func _piece_at(pos: Vector2) -> int:
	var g := _cell_at(pos)
	if g.x < 0 or g.y < 0 or g.x >= W or g.y >= H:
		return -1
	return _occupant(g.x, g.y, -1)


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			var i := _piece_at(mb.position)
			if i >= 0:
				_sel = i
				_drag = i
				_drag_at = mb.position
				queue_redraw()
		else:
			if _drag >= 0:
				var d := mb.position - _drag_at
				if absf(d.x) > _tile * 0.35 or absf(d.y) > _tile * 0.35:
					if absf(d.x) > absf(d.y):
						_try_move(_drag, 1 if d.x > 0 else -1, 0)
					else:
						_try_move(_drag, 0, 1 if d.y > 0 else -1)
				_drag = -1
			queue_redraw()


func _input(event: InputEvent) -> void:
	if over or not is_visible_in_tree():
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var d := Vector2i.ZERO
	match (event as InputEventKey).keycode:
		KEY_LEFT, KEY_A:
			d = Vector2i(-1, 0)
		KEY_RIGHT, KEY_D:
			d = Vector2i(1, 0)
		KEY_UP, KEY_W:
			d = Vector2i(0, -1)
		KEY_DOWN, KEY_S:
			d = Vector2i(0, 1)
		_:
			return
	get_viewport().set_input_as_handled()
	if _sel < 0:
		_sel = 0
		queue_redraw()
		_status_lbl.text = "先点一块面包，再按方向键"
		return
	_try_move(_sel, d.x, d.y)


# --------------------------------------------------------------------------
# 画
# --------------------------------------------------------------------------

func _draw() -> void:
	_tile = minf(BOARD.size.x / float(W), BOARD.size.y / float(H)) - 4.0
	_origin = BOARD.position + (BOARD.size - Vector2(_tile * W, _tile * H)) * 0.5

	# 烤盘：深色铁盘 + 一层油纸
	_round_rect(BOARD, Color(0.34, 0.30, 0.26), 12.0)
	var paper := Rect2(BOARD.position + Vector2(8, 8), BOARD.size - Vector2(16, 16))
	_round_rect(paper, Color(0.92, 0.86, 0.74), 8.0)

	# 每一格的浅线：像烤盘上的分隔
	for i in W + 1:
		var x: float = _origin.x + float(i) * _tile
		draw_line(Vector2(x, _origin.y), Vector2(x, _origin.y + _tile * H),
			Color(0.78, 0.70, 0.56, 0.55), 1.0)
	for j in H + 1:
		var y: float = _origin.y + float(j) * _tile
		draw_line(Vector2(_origin.x, y), Vector2(_origin.x + _tile * W, y),
			Color(0.78, 0.70, 0.56, 0.55), 1.0)

	# 炉口：右下角的 2×2，暖色底 + 一个淡淡的"炉"字水印。
	# 不写字样标签 —— 那一格本来就压着面包，标签只会跟面包糊在一起。
	var gr := Rect2(_origin + Vector2(GOAL.x, GOAL.y) * _tile, Vector2(_tile * 2, _tile * 2))
	_round_rect(gr.grow(-3.0), Color(0.99, 0.86, 0.58, 0.55), 10.0)
	draw_rect(gr.grow(-3.0), Color(0.86, 0.62, 0.30, 0.70), false, 2.0)
	_text(gr.get_center() + Vector2(-gr.size.x * 0.5, gr.size.y * 0.14), "炉",
		76, Color(0.72, 0.52, 0.26, 0.22), HORIZONTAL_ALIGNMENT_CENTER, gr.size.x)

	for i in _parts.size():
		_draw_piece(i)

	if _hint_piece >= 0 and _hint_piece < _parts.size():
		_draw_hint()


func _process(delta: float) -> void:
	if _hint_piece >= 0:
		_hint_t += delta
		queue_redraw()


## 提示的箭头：一圈会呼吸的金边 + 一个朝"该推的那一边"的箭头
func _draw_hint() -> void:
	var p: Dictionary = _parts[_hint_piece]
	var r := Rect2(_origin + Vector2(p["x"], p["y"]) * _tile,
		Vector2(int(p["w"]), int(p["h"])) * _tile).grow(-4.0)
	var pulse: float = 0.5 + 0.5 * sin(_hint_t * 5.0)
	var gold := Color(0.80, 0.52, 0.12, 0.95)
	draw_rect(r, Color(gold.r, gold.g, gold.b, 0.32 + 0.5 * pulse), false, 3.0)

	var dir := Vector2(float(_hint_dx), float(_hint_dy))
	var c := r.get_center()
	var half := r.size * 0.5
	var reach: float = absf(dir.x) * half.x + absf(dir.y) * half.y
	var base := c + dir * (reach + 7.0)
	var tip := base + dir * (15.0 + 7.0 * pulse)
	var nrm := Vector2(-dir.y, dir.x)
	draw_line(base, tip, gold, 3.4)
	draw_line(tip, tip - dir * 10.0 + nrm * 6.5, gold, 3.4)
	draw_line(tip, tip - dir * 10.0 - nrm * 6.5, gold, 3.4)


func _draw_piece(i: int) -> void:
	var p: Dictionary = _parts[i]
	var x: float = _origin.x + float(p["x"]) * _tile
	var y: float = _origin.y + float(p["y"]) * _tile
	var w: float = float(p["w"]) * _tile
	var h: float = float(p["h"]) * _tile
	var r := Rect2(Vector2(x, y), Vector2(w, h)).grow(-5.0)
	var art := str(p["art"])

	# 影子
	_round_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0.35, 0.24, 0.12, 0.20),
		radius_for(art, r))

	match art:
		"loaf":
			# 大圆面包：椭圆身 + 深色硬壳边 + 三道割口 + 芝麻
			var c := r.get_center()
			draw_circle(c + Vector2(0, 1.5), minf(r.size.x, r.size.y) * 0.46,
				CRUST_D)
			draw_circle(c, minf(r.size.x, r.size.y) * 0.43, CRUST)
			draw_circle(c + Vector2(-3, -5), minf(r.size.x, r.size.y) * 0.32, CRUMB)
			for k in 3:
				var yy: float = c.y - r.size.y * 0.16 + float(k) * r.size.y * 0.16
				draw_line(Vector2(c.x - r.size.x * 0.18, yy + 5),
					Vector2(c.x + r.size.x * 0.18, yy - 5),
					CRUST_D, 2.4)
			for k in 7:
				var a: float = TAU * float(k) / 7.0 + 0.4
				draw_circle(c + Vector2(cos(a), sin(a) * 0.7) * r.size.x * 0.24
					+ Vector2(0, -4), 1.7, Color(0.99, 0.95, 0.86))
		"baguette":
			# 长棍：一根圆头的长条，斜着四道割口
			_round_rect(r, CRUST, r.size.x * 0.5)
			_round_rect(r.grow(-4.0), CRUMB, (r.size.x - 8.0) * 0.5)
			for k in 4:
				var yy2: float = r.position.y + r.size.y * (0.18 + float(k) * 0.20)
				draw_line(Vector2(r.position.x + r.size.x * 0.22, yy2 + 6),
					Vector2(r.position.x + r.size.x * 0.78, yy2 - 6), CRUST_D, 2.2)
		"toast":
			# 吐司：方方的，顶上一道浅色的"山形"皮
			_round_rect(r, CRUST, 8.0)
			_round_rect(Rect2(r.position + Vector2(5, 4),
				Vector2(r.size.x - 10, r.size.y * 0.46)), CRUMB_L, 7.0)
			draw_line(Vector2(r.position.x + r.size.x * 0.5, r.position.y + 5),
				Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.44),
				Color(0.90, 0.78, 0.56), 1.4)
			for k in 2:
				draw_line(Vector2(r.position.x + r.size.x * (0.24 + float(k) * 0.34),
					r.position.y + r.size.y * 0.62),
					Vector2(r.position.x + r.size.x * (0.24 + float(k) * 0.34),
					r.position.y + r.size.y * 0.86), Color(0.72, 0.52, 0.28, 0.7), 1.4)
		"bun":
			var c2 := r.get_center()
			draw_circle(c2 + Vector2(0, 1), r.size.x * 0.42, CRUST_D)
			draw_circle(c2, r.size.x * 0.40, CRUST)
			draw_circle(c2 + Vector2(-2, -3), r.size.x * 0.26, CRUMB)
			# 十字割口
			draw_line(c2 + Vector2(-r.size.x * 0.14, -r.size.y * 0.10),
				c2 + Vector2(r.size.x * 0.14, -r.size.y * 0.02), CRUST_D, 2.0)
			draw_line(c2 + Vector2(-r.size.x * 0.02, -r.size.y * 0.16),
				c2 + Vector2(r.size.x * 0.06, r.size.y * 0.14), CRUST_D, 2.0)

	# 选中的那一块：一圈虚线似的描边
	if i == _sel:
		draw_rect(r.grow(2.0), Color(1.0, 0.95, 0.72, 0.95), false, 2.5)


func radius_for(art: String, r: Rect2) -> float:
	match art:
		"baguette":
			return r.size.x * 0.5
		"bun":
			return r.size.x * 0.42
		_:
			return 8.0
