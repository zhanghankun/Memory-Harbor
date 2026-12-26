# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 花店 · 消消乐
##
## 8×8 的糖罐，五种颜色的花。点两颗相邻的交换位置，三颗以上连成一条就消掉。
## 内部分攒到 500 就算这一局赢了（+5 外部港湾货币）；
## 一局 46 次交换，交换完这一局就收尾。乱点只是赚不到分，不会扣你的港湾货币。

const W := 8
const H := 8
const CELL := 46.0

const COLORS := [
	Color("e88fa2"), Color("f0c86a"), Color("8fb571"),
	Color("7fa3c8"), Color("b9a0d8"),
]

var _g: Array = []
var _sel := -1
var _combo := 0
var _hint := ""


func game_title() -> String:
	return "花店 · 消消乐"


func game_rule() -> String:
	return "点两颗相邻的花交换 · 一局 46 次 · 三连 +2、四连 +4、五连 +6，攒到 500 算赢"


func game_win_score() -> int:
	return 500


func game_budget() -> int:
	return 46


func score_name() -> String:
	return "花束"


func _new_game() -> void:
	super()
	_g.clear()
	for i in W * H:
		_g.append(0)
	# 开局先把现成的三连洗掉，不然一进来就在自动消
	for y in H:
		for x in W:
			var pick := 0
			var guard := 0
			while guard < 40:
				pick = randi() % COLORS.size()
				# 左边两颗同色 / 上面两颗同色 → 换一个
				if x >= 2 and int(_g[y * W + x - 1]) == pick and int(_g[y * W + x - 2]) == pick:
					guard += 1
					continue
				if y >= 2 and int(_g[(y - 1) * W + x]) == pick and int(_g[(y - 2) * W + x]) == pick:
					guard += 1
					continue
				break
			_g[y * W + x] = pick
	_sel = -1
	_combo = 0
	_hint = ""
	queue_redraw()


func _process(_delta: float) -> void:
	# 分数/港湾货币只在操作时变，这里不需要每帧刷新
	pass


func _origin() -> Vector2:
	return Vector2(BOARD.position.x + (BOARD.size.x - W * CELL) * 0.5,
		BOARD.position.y + (BOARD.size.y - H * CELL) * 0.5)


func _cell_rect(i: int) -> Rect2:
	var x := i % W
	var y := i / W
	var o := _origin()
	return Rect2(o.x + x * CELL + 2.0, o.y + y * CELL + 2.0, CELL - 4.0, CELL - 4.0)


func _draw() -> void:
	_board_bg()
	var f := _font()
	for i in W * H:
		var r := _cell_rect(i)
		var c: Color = COLORS[int(_g[i])]
		if over:
			c = c.lerp(Color.WHITE, 0.45)
		# 花瓣：一颗圆 + 三颗小圆围出来的花头，比一个方块像"花"
		var ctr := r.get_center()
		draw_circle(ctr, r.size.x * 0.30, c.darkened(0.05))
		for k in 4:
			var a: float = TAU * float(k) / 4.0 + PI * 0.25
			draw_circle(ctr + Vector2(cos(a), sin(a)) * r.size.x * 0.21,
				r.size.x * 0.155, c.lightened(0.16))
		draw_circle(ctr, r.size.x * 0.105, Color("fff6dc"))
		if i == _sel:
			draw_rect(r.grow(1.0), Color(0.35, 0.30, 0.22), false, 2.5)
	# 底部一行提示
	if _hint != "":
		_text(Vector2(BOARD.position.x + 14, BOARD.position.y + BOARD.size.y - 12),
			_hint, 13, INK_SOFT)
	else:
		_text(Vector2(BOARD.position.x + 14, BOARD.position.y + BOARD.size.y - 12),
			"选中一颗花，再点它旁边的一颗", 13, INK_SOFT)
	if over:
		_round_rect(BOARD.grow(-70.0), Color(1, 1, 1, 0.86), 12.0)
		_text(Vector2(BOARD.position.x, BOARD.position.y + 176),
			"本局结束", 26, INK, HORIZONTAL_ALIGNMENT_CENTER, BOARD.size.x)


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var p: Vector2 = event.position
	var o := _origin()
	var x := int(floor((p.x - o.x) / CELL))
	var y := int(floor((p.y - o.y) / CELL))
	if x < 0 or x >= W or y < 0 or y >= H:
		return
	var i := y * W + x
	if _sel < 0:
		_sel = i
		queue_redraw()
		return
	if i == _sel:
		_sel = -1
		queue_redraw()
		return
	if not _adjacent(_sel, i):
		_sel = i
		queue_redraw()
		return
	_attempt(_sel, i)
	_sel = -1
	queue_redraw()


func _adjacent(a: int, b: int) -> bool:
	var ax := a % W
	var ay := a / W
	var bx := b % W
	var by := b / W
	return absi(ax - bx) + absi(ay - by) == 1


func _attempt(a: int, b: int) -> void:
	if over:
		return
	# 先看这次交换能不能连上：连不上也算走了一步，但不得分
	_swap(a, b)
	if _matches().is_empty():
		_swap(a, b)
		_hint = "这一步连不上，白走一步"
		_status_lbl.text = _hint
		_spend(1)
		return
	_hint = ""
	_combo = 0
	_resolve()
	_spend(1)


func _swap(a: int, b: int) -> void:
	var t: int = int(_g[a])
	_g[a] = _g[b]
	_g[b] = t


## 找出所有三连：返回 {"cells": 去重的下标集合, "runs": 每条的长度}
func _matches() -> Dictionary:
	var cells := {}
	var runs: Array = []
	# 横向
	for y in H:
		var x := 0
		while x < W:
			var v: int = int(_g[y * W + x])
			var n := 1
			while x + n < W and int(_g[y * W + x + n]) == v:
				n += 1
			if n >= 3:
				runs.append(n)
				for k in n:
					cells[y * W + x + k] = true
			x += n
	# 纵向
	for x in W:
		var y := 0
		while y < H:
			var v: int = int(_g[y * W + x])
			var n := 1
			while y + n < H and int(_g[(y + n) * W + x]) == v:
				n += 1
			if n >= 3:
				runs.append(n)
				for k in n:
					cells[(y + k) * W + x] = true
			y += n
	return {"cells": cells, "runs": runs}


func _resolve() -> void:
	var guard := 0
	while guard < 16:
		guard += 1
		var m := _matches()
		var cells: Dictionary = m["cells"]
		if cells.is_empty():
			break
		var runs: Array = m["runs"]
		var earned_pts := 0
		for n in runs:
			earned_pts += n * 10 + maxi(0, n - 3) * 15
		_combo += 1
		# 吃掉
		for i in cells.keys():
			_g[int(i)] = -1
		var n_clear: int = cells.size()
		_add(earned_pts)
		if not won:
			_status_lbl.text = "消掉 %d 颗%s · +%d 分" % [
				n_clear, ("　连锁 ×%d" % _combo) if _combo > 1 else "", earned_pts]
		_collapse()
	queue_redraw()


## 下落 + 从顶上补新的
func _collapse() -> void:
	for x in W:
		var write := H - 1
		for y in range(H - 1, -1, -1):
			var v: int = int(_g[y * W + x])
			if v >= 0:
				_g[write * W + x] = v
				write -= 1
		while write >= 0:
			_g[write * W + x] = randi() % COLORS.size()
			write -= 1
