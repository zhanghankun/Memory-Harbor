# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 养殖场 · 贪吃蛇
##
## 蛇每走三格扣 1 分，吃一颗果子 +4 分。**碰边不会死** —— 从对面那条边钻出来
## （用户："蛇不应该碰到边界就直接死了，应该是在碰到边界的时候从对面的边出来"）。
## 只有咬到自己、或者分数走完，这一局才结束 —— 所以"能走多远"取决于你吃得够不够快。
## 方向键 / WASD 转方向；也可以直接点蛇头四周，让它朝那边走。

const W := 16
const H := 13
const CELL := 24.0
## 底部那排方向键占掉的高度：格子区只用上半截，键才压不到格子和小字
const PAD_H := 56.0

var _snake: Array = []
var _dir := Vector2i(1, 0)
var _food := Vector2i(8, 6)
var _t := 0.0
var _step_i := 0
var _ate := 0
var _rng := RandomNumberGenerator.new()
var _note_sb: StyleBoxTexture


func game_title() -> String:
	return "养殖场 · 贪吃蛇"


func game_win_score() -> int:
	return 80


func game_budget() -> int:
	# 无限局：只要不咬到自己就一直玩，没有"步数用完"这一说
	return 9999


## 贪吃蛇可以一直玩下去，达标只停一下问"继续 / 收手"
func is_endless() -> bool:
	return true


func game_rule() -> String:
	return "方向键 / 屏幕下方◀▲▼▶ / WASD 转向 · 吃一颗 +10 · 攒到 80 算赢 · 碰边会从对面钻出来 · 咬到自己才结束"


func score_name() -> String:
	return "果子"


func _new_game() -> void:
	super()
	_rng.randomize()
	_snake = [Vector2i(6, 6), Vector2i(5, 6), Vector2i(4, 6)]
	_dir = Vector2i(1, 0)
	_t = 0.0
	_step_i = 0
	_ate = 0
	_place_food()
	_status_lbl.text = "去追那颗红果子　·　身体 %d 节" % _snake.size()
	queue_redraw()


func _place_food() -> void:
	var guard := 0
	while guard < 200:
		guard += 1
		var p := Vector2i(_rng.randi_range(0, W - 1), _rng.randi_range(0, H - 1))
		if not _snake.has(p):
			_food = p
			return


func _process(delta: float) -> void:
	if over:
		return
	_t += delta
	# 0.32 秒一格：原来 0.20 一眨眼就撞墙
	if _t < 0.32:
		return
	_t = 0.0
	_step()


func _step() -> void:
	var head: Vector2i = _snake[0]
	# 穿墙：出左边从右边回来，出上边从下边回来（用户要的"循环下去"）
	var nh := Vector2i(wrapi(head.x + _dir.x, 0, W), wrapi(head.y + _dir.y, 0, H))
	# 咬到自己才结束（碰边不再算死）
	if _snake.has(nh):
		_end_game("咬到自己了 —— 本局 %d 颗果子。" % _ate)
		queue_redraw()
		return
	# 每格算一步；一局的步子走完就收尾
	_step_i += 1
	if not _spend(1):
		queue_redraw()
		return
	_snake.insert(0, nh)
	if nh == _food:
		_ate += 1
		_add(10)
		_place_food()
		_status_lbl.text = "吃到一颗 · 共 %d 颗　·　身体 %d 节" % [_ate, _snake.size()]
	else:
		_snake.pop_back()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if over or not is_visible_in_tree():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).keycode
	var nd := Vector2i.ZERO
	match k:
		KEY_LEFT, KEY_A:
			nd = Vector2i(-1, 0)
		KEY_RIGHT, KEY_D:
			nd = Vector2i(1, 0)
		KEY_UP, KEY_W:
			nd = Vector2i(0, -1)
		KEY_DOWN, KEY_S:
			nd = Vector2i(0, 1)
		_:
			return
	# 不许直接掉头
	if nd != -_dir:
		_dir = nd
	get_viewport().set_input_as_handled()


## 格子区：画板去掉底部方向键那一条，格子在这一块里居中
func _grid_area() -> Rect2:
	return Rect2(BOARD.position, Vector2(BOARD.size.x, BOARD.size.y - PAD_H))


## 屏幕上那排方向键：底部四个大按钮，手机上按一下就转方向。
## 只有点在这四个矩形里才吃这一下；其余地方仍按"点蛇头四周"处理。
func _pad_rects() -> Array:
	var area := _grid_area()
	var w := 64.0
	var h := 48.0
	var gap := 8.0
	var total := w * 4.0 + gap * 3.0
	var x0 := area.position.x + (area.size.x - total) * 0.5
	var y := area.position.y + area.size.y + 3.0
	return [
		{"d": Vector2i(-1, 0), "r": Rect2(x0, y, w, h), "t": "◀"},
		{"d": Vector2i(0, -1), "r": Rect2(x0 + w + gap, y, w, h), "t": "▲"},
		{"d": Vector2i(0, 1), "r": Rect2(x0 + (w + gap) * 2.0, y, w, h), "t": "▼"},
		{"d": Vector2i(1, 0), "r": Rect2(x0 + (w + gap) * 3.0, y, w, h), "t": "▶"},
	]


func _turn(nd: Vector2i) -> void:
	if nd != Vector2i.ZERO and nd != -_dir:
		_dir = nd


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch:
		if not (event as InputEventScreenTouch).pressed:
			return
		pos = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton:
		if not (event as InputEventMouseButton).pressed \
				or (event as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
			return
		pos = (event as InputEventMouseButton).position
	else:
		return
	# ① 屏幕方向键
	for item in _pad_rects():
		if (item["r"] as Rect2).has_point(pos):
			_turn(item["d"] as Vector2i)
			return
	# ② 老办法：点蛇头四周也能转
	var o := _origin()
	var head0: Vector2i = _snake[0]
	var head_screen := o + Vector2(head0.x + 0.5, head0.y + 0.5) * CELL
	var d: Vector2 = pos - head_screen
	var nd := Vector2i.ZERO
	if absf(d.x) > absf(d.y):
		nd = Vector2i(1 if d.x > 0.0 else -1, 0)
	else:
		nd = Vector2i(0, 1 if d.y > 0.0 else -1)
	_turn(nd)


func _origin() -> Vector2:
	var area := _grid_area()
	return Vector2(area.position.x + (area.size.x - W * CELL) * 0.5,
		area.position.y + (area.size.y - H * CELL) * 0.5)


## 方向键的底：用户给的那张蓝便签（和选项框、按钮同一张纸）
func _note_box() -> StyleBoxTexture:
	if _note_sb == null:
		_note_sb = StyleBoxTexture.new()
		_note_sb.texture = MiniGame.NOTE_TEX
		# 只取便签本体那一块（整张素材里便签只占中间一小片）
		_note_sb.region_rect = Rect2(119, 43, 200, 82)
		# 左下角有个折角：左、下多留一点，折角才不会被拉花
		_note_sb.texture_margin_left = 22
		_note_sb.texture_margin_right = 10
		_note_sb.texture_margin_top = 10
		_note_sb.texture_margin_bottom = 24
	return _note_sb


func _draw() -> void:
	_board_bg()
	var o := _origin()
	# 草方格
	for y in H:
		for x in W:
			var c := Color(0.93, 0.95, 0.90) if (x + y) % 2 == 0 else Color(0.90, 0.93, 0.87)
			draw_rect(Rect2(o + Vector2(x * CELL, y * CELL), Vector2(CELL, CELL)), c)
	# 果子
	var fc := o + (Vector2(_food) + Vector2(0.5, 0.5)) * CELL
	draw_circle(fc, CELL * 0.32, Color("d9705f"))
	draw_circle(fc + Vector2(-3, -3), CELL * 0.10, Color(1, 1, 1, 0.45))
	# 蛇：身体一节一节，头上有两只眼睛
	for i in range(_snake.size() - 1, -1, -1):
		var p: Vector2i = _snake[i]
		var r := Rect2(o + Vector2(p) * CELL + Vector2(2, 2), Vector2(CELL - 4, CELL - 4))
		var col: Color = Color("7fa663") if i > 0 else Color("5f8a4a")
		_round_rect(r, col, 7.0)
		if i == 0:
			var ctr := r.get_center()
			var side := Vector2(-_dir.y, _dir.x)
			for s in [-1.0, 1.0]:
				draw_circle(ctr + side * 4.5 * s + Vector2(_dir) * 3.0, 2.4, Color("2f3a2a"))
	draw_rect(Rect2(o, Vector2(W * CELL, H * CELL)), LINE, false, 1.5)
	# 屏幕方向键：四个蓝便签，箭头压在正中间（用户："上下左右键压根没在选项框框里面"）
	var f := _font()
	for item in _pad_rects():
		var r: Rect2 = item["r"]
		draw_style_box(_note_box(), r)
		var glyph := str(item["t"])
		var fh: float = f.get_height(23)
		var base := r.position.y + (r.size.y - fh) * 0.5 + f.get_ascent(23)
		draw_string(f, Vector2(r.position.x, base), glyph,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 23, INK)
	if over:
		_round_rect(Rect2(o.x, o.y + 130, W * CELL, 70), Color(1, 1, 1, 0.9), 12.0)
		_text(Vector2(o.x, o.y + 176), "本局结束", 24, INK, HORIZONTAL_ALIGNMENT_CENTER, W * CELL)
