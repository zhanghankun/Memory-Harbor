# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 杂货店 · 推箱子
##
## 三只货箱，三个收货标记。你只能推、不能拉 —— 把三只箱子都推到圈里就算赢。
## 方向键 / WASD 走一步；每走一步花 1 步，一局 60 步。
## 每把一只箱子推进圈里 +34 分，推不出去也能反复试（走错一步不会把分数吃掉）。
##
## 只有一关，但这一关特意留了一个"必须先推哪只"的次序：
## 先推下面那只，人才绕得到最右下角。

## '#' 墙 / ' ' 地 / '.' 目标 / '$' 箱子 / '@' 人 / '*' 箱子在目标上 / '+' 人在目标上
const LEVELS := [
	[
		"#######",
		"#     #",
		"# .$@ #",
		"#     #",
		"# .$  #",
		"#  .$ #",
		"#######",
	],
	[
		"########",
		"#      #",
		"# .$   #",
		"#  $@  #",
		"# . $  #",
		"#      #",
		"########",
	],
	[
		"########",
		"#   .  #",
		"# $$   #",
		"#  @.  #",
		"#  $ . #",
		"#      #",
		"########",
	],
]
var LEVEL: Array = LEVELS[0]


func level_count() -> int:
	return LEVELS.size()


func load_level(i: int) -> void:
	LEVEL = LEVELS[clampi(i, 0, LEVELS.size() - 1)]

const TILE := 52.0

var _walls: Array = []      # Vector2i 集合（用字典存，查得快）
var _goals: Array = []
var _boxes: Array = []
var _player := Vector2i(1, 1)
var _settled: Array = []    # 已经报过分的箱子下标
var _pushes := 0


func game_title() -> String:
	return "杂货店 · 推箱子"


func game_win_score() -> int:
	return 100


func game_budget() -> int:
	return 60


func game_rule() -> String:
	return "方向键 / WASD 走一步 · 把三只箱子推进圈里 · 每只 +34 · 一局 60 步"


func score_name() -> String:
	return "归位"


func _new_game() -> void:
	super()
	_walls = []
	_goals = []
	_boxes = []
	_settled = []
	_pushes = 0
	_player = Vector2i(1, 1)
	for y in LEVEL.size():
		var row: String = str(LEVEL[y])
		for x in row.length():
			var ch := row[x]
			var g := Vector2i(x, y)
			if ch == "#":
				_walls.append(g)
			if ch == "." or ch == "*" or ch == "+":
				_goals.append(g)
			if ch == "$" or ch == "*":
				_boxes.append(g)
			if ch == "@" or ch == "+":
				_player = g
	_status_lbl.text = "把三只箱子推进圈里"
	queue_redraw()


func _has(arr: Array, g: Vector2i) -> bool:
	return arr.has(g)


func _box_index_at(g: Vector2i) -> int:
	for i in _boxes.size():
		if (_boxes[i] as Vector2i) == g:
			return i
	return -1


func _can_stand(g: Vector2i) -> bool:
	return not _has(_walls, g)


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
	_move(d)


func _move(d: Vector2i) -> void:
	if over or d == Vector2i.ZERO:
		return
	var np := _player + d
	if not _can_stand(np):
		return
	var bi := _box_index_at(np)
	if bi >= 0:
		var beyond := np + d
		if not _can_stand(beyond) or _box_index_at(beyond) >= 0:
			_status_lbl.text = "推不动 —— 后面堵住了"
			return
		_boxes[bi] = beyond
		_pushes += 1
		# 刚推进圈里的那只：当场给分（只给一次）
		if _has(_goals, beyond) and not _settled.has(bi):
			_settled.append(bi)
			_add(34)
			_status_lbl.text = "一只箱子归位 · +34"
	_player = np
	_spend(1)
	queue_redraw()
	if over:
		return
	if _settled.size() >= _goals.size():
		if not won:
			_declare_win()
		_end_game("三只箱子都归位了 · 共推了 %d 下。" % _pushes)


func _draw() -> void:
	var w: int = str(LEVEL[0]).length()
	var h: int = LEVEL.size()
	var side: float = minf(BOARD.size.x, BOARD.size.y) - 24.0
	var tile: float = floor(minf(side / float(w), side / float(h)))
	var origin := BOARD.position + (BOARD.size - Vector2(tile * w, tile * h)) * 0.5

	_round_rect(BOARD, Color(0.90, 0.86, 0.76), 10.0)
	draw_rect(BOARD, LINE, false, 1.0)

	for y in h:
		for x in w:
			var g := Vector2i(x, y)
			var r := Rect2(origin + Vector2(float(x) * tile, float(y) * tile),
				Vector2(tile, tile))
			if _has(_walls, g):
				_round_rect(r.grow(-1.0), Color(0.42, 0.36, 0.28), 4.0)
				_round_rect(r.grow(-5.0), Color(0.50, 0.43, 0.34), 3.0)
			else:
				draw_rect(r.grow(-0.5), Color(0.96, 0.93, 0.86))
			if _has(_goals, g):
				draw_circle(r.get_center(), tile * 0.20, Color(0.36, 0.55, 0.40, 0.75))
				draw_arc(r.get_center(), tile * 0.28, 0, TAU, 20,
					Color(0.36, 0.55, 0.40, 0.55), 1.6)

	# 箱子
	for i in _boxes.size():
		var b: Vector2i = _boxes[i]
		var r2 := Rect2(origin + Vector2(float(b.x) * tile, float(b.y) * tile),
			Vector2(tile, tile)).grow(-6.0)
		var on := _has(_goals, b)
		var col := Color(0.74, 0.58, 0.38) if not on else Color(0.55, 0.72, 0.52)
		_round_rect(r2, col, 5.0)
		draw_rect(r2.grow(-4.0), col.darkened(0.22), false, 1.6)
		# 一道封箱带，让箱子看起来是"货箱"不是色块
		draw_line(r2.position + Vector2(0, r2.size.y * 0.5),
			r2.position + Vector2(r2.size.x, r2.size.y * 0.5),
			col.darkened(0.14), 3.0)

	# 人
	var pr := Rect2(origin + Vector2(float(_player.x) * tile, float(_player.y) * tile),
		Vector2(tile, tile))
	var pc := pr.get_center()
	draw_circle(pc, tile * 0.30, Color(0.94, 0.83, 0.66))
	draw_circle(pc + Vector2(-tile * 0.09, -tile * 0.04), 2.4, INK)
	draw_circle(pc + Vector2(tile * 0.09, -tile * 0.04), 2.4, INK)
	draw_arc(pc + Vector2(0, tile * 0.03), tile * 0.14, 0.25, PI - 0.25, 10, INK, 1.8)

	_text(Vector2(BOARD.position.x + 12, BOARD.position.y + 20),
		"归位 %d / %d" % [_settled.size(), _goals.size()], 12, INK_SOFT)
