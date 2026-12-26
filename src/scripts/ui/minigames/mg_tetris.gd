# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 书店 · 俄罗斯方块
##
## 每落下一块扣 1 分；消掉一行把分赚回来。分花光，书架就塌了 —— 这一局结束。
## 操作：← → 移动，↑ 旋转，↓ 加速，空格直接落底。

const W := 10
const H := 18
const CELL := 21.0

const SHAPES := [
	# 4×4 的方框，1 就是这一块占的格
	[[0,0,0,0],[1,1,1,1],[0,0,0,0],[0,0,0,0]],  # I
	[[1,0,0,0],[1,1,1,0],[0,0,0,0],[0,0,0,0]],  # J
	[[0,0,1,0],[1,1,1,0],[0,0,0,0],[0,0,0,0]],  # L
	[[0,1,1,0],[0,1,1,0],[0,0,0,0],[0,0,0,0]],  # O
	[[0,1,1,0],[1,1,0,0],[0,0,0,0],[0,0,0,0]],  # S
	[[0,1,0,0],[1,1,1,0],[0,0,0,0],[0,0,0,0]],  # T
	[[1,1,0,0],[0,1,1,0],[0,0,0,0],[0,0,0,0]],  # Z
]

const COLORS := [
	Color("7fa3c8"), Color("8fae7c"), Color("e0b25e"), Color("f0c86a"),
	Color("b9a0d8"), Color("d9705f"), Color("e88fa2"),
]

var _board: Array = []
var _shape := 0
var _rot := 0
var _px := 3
var _py := 0
var _grav := 0.0
var _lines := 0
var _next := 0


func game_title() -> String:
	return "书店 · 俄罗斯方块"


func game_win_score() -> int:
	return 9


func game_budget() -> int:
	return 18


func game_rule() -> String:
	return "← → 移动 · ↑ 旋转 · ↓ 加速 · 空格落底 · 一局 18 块 · 消行攒到 9 分算赢"


func score_name() -> String:
	return "整理"


func _new_game() -> void:
	super()
	_board.clear()
	for i in W * H:
		_board.append(-1)
	_lines = 0
	_grav = 0.0
	_next = randi() % SHAPES.size()
	_spawn()


func _spawn() -> void:
	if over:
		return
	# 一局 14 块：第 15 块不再出现，这一局就收尾
	if budget <= 0:
		_end_game("这一局的 %d 块放完了。" % game_budget())
		return
	budget -= 1
	_shape = _next
	_next = randi() % SHAPES.size()
	_rot = 0
	_px = 3
	_py = 0
	if _collides(_px, _py, _rot):
		_end_game("堆到顶了 —— 这一局到此为止。")
	queue_redraw()


func _cells(shape: int, rot: int) -> Array:
	var out: Array = []
	var m: Array = SHAPES[shape]
	var r := rot % 4
	for y in 4:
		for x in 4:
			var v: int = int(m[y][x])
			if v == 0:
				continue
			var cx := x
			var cy := y
			for k in r:
				var t := cx
				cx = 3 - cy
				cy = t
			out.append(Vector2i(cx, cy))
	return out


func _collides(px: int, py: int, rot: int) -> bool:
	for c in _cells(_shape, rot):
		var x: int = px + (c as Vector2i).x
		var y: int = py + (c as Vector2i).y
		if x < 0 or x >= W or y >= H:
			return true
		if y >= 0 and int(_board[y * W + x]) >= 0:
			return true
	return false


func _process(delta: float) -> void:
	if over:
		return
	_grav += delta
	# 0.85 秒一格：原来 0.55 太快，方块还没看清就落底了
	var step := 0.85
	if _grav < step:
		return
	_grav = 0.0
	_step_down()


func _step_down() -> void:
	if not _collides(_px, _py + 1, _rot):
		_py += 1
		queue_redraw()
		return
	_lock()


func _lock() -> void:
	for c in _cells(_shape, _rot):
		var x: int = _px + (c as Vector2i).x
		var y: int = _py + (c as Vector2i).y
		if y >= 0 and y < H and x >= 0 and x < W:
			_board[y * W + x] = _shape
	_clear_lines()
	if not over:
		_spawn()


func _clear_lines() -> void:
	var keep: Array = []
	var cleared := 0
	for y in H:
		var full := true
		for x in W:
			if int(_board[y * W + x]) < 0:
				full = false
				break
		if full:
			cleared += 1
		else:
			for x in W:
				keep.append(int(_board[y * W + x]))
	while keep.size() < W * H:
		keep.insert(0, -1)
	_board = keep
	if cleared == 0:
		return
	_lines += cleared
	var pts: int = int([0, 3, 7, 11, 16][clampi(cleared, 0, 4)])
	_add(pts)
	if not won:
		_status_lbl.text = "消掉 %d 行 · +%d 分" % [cleared, pts]
	queue_redraw()


func _input(event: InputEvent) -> void:
	if over or not is_visible_in_tree():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).keycode
	if k == KEY_LEFT:
		if not _collides(_px - 1, _py, _rot):
			_px -= 1
	elif k == KEY_RIGHT:
		if not _collides(_px + 1, _py, _rot):
			_px += 1
	elif k == KEY_UP:
		if not _collides(_px, _py, (_rot + 1) % 4):
			_rot = (_rot + 1) % 4
	elif k == KEY_DOWN:
		_step_down()
	elif k == KEY_SPACE:
		while not _collides(_px, _py + 1, _rot):
			_py += 1
		_lock()
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _origin() -> Vector2:
	return Vector2(BOARD.position.x + (BOARD.size.x - W * CELL) * 0.5 - 40.0,
		BOARD.position.y + (BOARD.size.y - H * CELL) * 0.5)


func _draw() -> void:
	_board_bg()
	var o := _origin()
	# 格子底
	for y in H:
		for x in W:
			var r := Rect2(o + Vector2(x * CELL, y * CELL), Vector2(CELL - 1, CELL - 1))
			var v: int = int(_board[y * W + x])
			if v < 0:
				draw_rect(r, Color(0.93, 0.92, 0.88))
			else:
				draw_rect(r, COLORS[v % COLORS.size()])
	# 正在落的这一块
	if not over:
		for c in _cells(_shape, _rot):
			var x: int = _px + (c as Vector2i).x
			var y: int = _py + (c as Vector2i).y
			if y < 0:
				continue
			draw_rect(Rect2(o + Vector2(x * CELL, y * CELL), Vector2(CELL - 1, CELL - 1)),
				COLORS[_shape % COLORS.size()])
			draw_rect(Rect2(o + Vector2(x * CELL + 2, y * CELL + 2),
				Vector2(CELL - 5, CELL - 5)), Color(1, 1, 1, 0.18))
	# 框
	draw_rect(Rect2(o, Vector2(W * CELL, H * CELL)), LINE, false, 1.5)
	# 下一个
	var nx := o.x + W * CELL + 24.0
	_text(Vector2(nx, o.y + 14), "下一个", 12, INK_SOFT)
	for c in _cells(_next, 0):
		var p := Vector2(nx + (c as Vector2i).x * CELL * 0.8, o.y + 28 + (c as Vector2i).y * CELL * 0.8)
		draw_rect(Rect2(p, Vector2(CELL * 0.8 - 1, CELL * 0.8 - 1)), COLORS[_next % COLORS.size()])
	_text(Vector2(nx, o.y + 150), "已消 %d 行" % _lines, 12, INK_SOFT)
	if over:
		_round_rect(Rect2(o.x - 8, o.y + 150, W * CELL + 16, 60), Color(1, 1, 1, 0.88), 10.0)
		_text(Vector2(o.x, o.y + 188), "本局结束", 22, INK, HORIZONTAL_ALIGNMENT_CENTER, W * CELL)
