# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 学校 · 五子棋
##
## 你是黑子，对面是坐在窗边的同桌。棋盘 11×11，先连成五子的人赢。
## 这一局不扣港湾货币（它是下棋，不是街机），赢了 +5 点，和棋 +2。

const N := 11
const CELL := 34.0

var _b: Array = []          # 0 空 / 1 玩家 / 2 电脑
var _turn := 1
var _ai_t := -1.0
var _moves := 0
## 共建港湾里的双人模式（true = 和好友对下；false = 单人时和同桌电脑下）
var _net_mode := false
var _my_stone := 0            # 联机时我执什么：1 黑 / 2 白


func is_online() -> bool:
	return true


func game_title() -> String:
	return "学校 · 双人五子棋"


func game_rule() -> String:
	return "共建港湾里和好友对下（黑先白后）· 单人时和同桌电脑下 · 先连成五子者赢 · 赢 +2、和 +1、输不扣分"


func game_win_score() -> int:
	return 0


func score_name() -> String:
	return "棋局"


func _new_game() -> void:
	super()
	_b.clear()
	for i in N * N:
		_b.append(0)
	_turn = 1
	_ai_t = -1.0
	_moves = 0
	_my_stone = 0
	_net_mode = _net_active()
	if _net_mode:
		if not _net_peer.is_empty():
			_bind_stone()
		else:
			_status_lbl.text = "等好友也打开学校 · 两个人就能对下"
	else:
		_status_lbl.text = "你先走（单人模式 · 共建港湾里可以和好友双人对下）"
	queue_redraw()


func _bind_stone() -> void:
	# 名字靠前的执黑先走
	_my_stone = 1 if _net_self() < _net_peer else 2
	_turn = 1
	if _my_stone == 1:
		_status_lbl.text = "对手 %s 来了 · 你执黑，先走" % _net_peer
	else:
		_status_lbl.text = "对手 %s 来了 · 你执白，等对面落子" % _net_peer


func _on_net_peer() -> void:
	if _net_mode and _my_stone == 0:
		_bind_stone()
		queue_redraw()


func _on_net_msg(d: Dictionary) -> void:
	if not _net_mode or over:
		return
	match str(d.get("t", "")):
		"mv":
			var x := int(d.get("x", -1))
			var y := int(d.get("y", -1))
			var s := int(d.get("s", 0))
			if x < 0 or x >= N or y < 0 or y >= N or (s != 1 and s != 2):
				return
			if int(_b[y * N + x]) != 0:
				return
			_place(x, y, s)
			if _five(x, y, s):
				_win(s)
				return
			if _moves >= N * N:
				_end_game("棋盘满了，和棋。", true)
				return
			_turn = _my_stone
			_status_lbl.text = "轮到你了（你执%s）" % ("黑" if _my_stone == 1 else "白")
			queue_redraw()


func _process(delta: float) -> void:
	if over:
		return
	if _net_mode:
		_net_handshake_tick(delta)
		return
	if _turn != 2 or _ai_t < 0.0:
		return
	_ai_t -= delta
	if _ai_t <= 0.0:
		_ai_t = -1.0
		_ai_play()


func _origin() -> Vector2:
	return Vector2(BOARD.position.x + (BOARD.size.x - (N - 1) * CELL) * 0.5,
		BOARD.position.y + (BOARD.size.y - (N - 1) * CELL) * 0.5)


func _draw() -> void:
	_board_bg()
	var o := _origin()
	# 棋盘格线
	for i in N:
		var p0 := o + Vector2(0, i * CELL)
		var p1 := o + Vector2((N - 1) * CELL, i * CELL)
		draw_line(p0, p1, Color(0.62, 0.56, 0.45), 1.0)
		var q0 := o + Vector2(i * CELL, 0)
		var q1 := o + Vector2(i * CELL, (N - 1) * CELL)
		draw_line(q0, q1, Color(0.62, 0.56, 0.45), 1.0)
	# 五个星位
	for sx in [3, 7]:
		for sy in [3, 7]:
			draw_circle(o + Vector2(sx * CELL, sy * CELL), 2.6, Color(0.45, 0.40, 0.32))
	draw_circle(o + Vector2(5 * CELL, 5 * CELL), 2.6, Color(0.45, 0.40, 0.32))
	# 棋子
	for y in N:
		for x in N:
			var v: int = int(_b[y * N + x])
			if v == 0:
				continue
			var c := o + Vector2(x * CELL, y * CELL)
			draw_circle(c, CELL * 0.40, Color(0.24, 0.21, 0.17) if v == 1 else Color(0.97, 0.94, 0.87))
			draw_circle(c - Vector2(CELL * 0.10, CELL * 0.10), CELL * 0.12,
				Color(1, 1, 1, 0.22) if v == 1 else Color(0.72, 0.66, 0.55, 0.5))
	# 最后一手的小红点
	if _moves > 0:
		pass
	if over:
		_round_rect(Rect2(BOARD.position.x + 90, BOARD.position.y + 150,
			BOARD.size.x - 180, 76), Color(1, 1, 1, 0.92), 12.0)
		_text(Vector2(BOARD.position.x + 90, BOARD.position.y + 200),
			"本局结束", 24, INK, HORIZONTAL_ALIGNMENT_CENTER, BOARD.size.x - 180)


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if _net_mode:
		if _my_stone == 0 or _turn != _my_stone:
			return
	elif _turn != 1:
		return
	# 手机触摸（尤其缩放后的 UI）走的是 InputEventScreenTouch，不是鼠标按钮。
	# 以前只认鼠标，导致手指点在交叉点上没反应 —— 顶两行最靠边，最容易"点了没落子"。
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
	_tap(pos)


## 落子命中：把整个棋盘按"最近交叉点"吸附，并留出半格容差。
## 顶两行的中心离棋盘上沿只有 CELL*0.5，手指稍偏就被 round 判成 -1 行，
## 于是"点了却没落子"；现在钳在 [0,N-1]，贴近就落。
func _tap(pos: Vector2) -> void:
	var o := _origin()
	var x := int(round((pos.x - o.x) / CELL))
	var y := int(round((pos.y - o.y) / CELL))
	x = clampi(x, 0, N - 1)
	y = clampi(y, 0, N - 1)
	# 超出棋盘半个格以上就不算（免得点在标题上也在角落落子）
	if absf(pos.x - (o.x + float(x) * CELL)) > CELL * 0.62 \
			or absf(pos.y - (o.y + float(y) * CELL)) > CELL * 0.62:
		return
	if int(_b[y * N + x]) != 0:
		return
	if _net_mode:
		var st := _my_stone
		_place(x, y, st)
		_net_send({"t": "mv", "x": x, "y": y, "s": st})
		queue_redraw()
		if _five(x, y, st):
			_win(st)
			return
		if _moves >= N * N:
			_end_game("棋盘满了，和棋。", true)
			return
		_turn = 3 - st
		_status_lbl.text = "等 %s 落子…" % _net_peer
		queue_redraw()
		return
	_place(x, y, 1)
	if over:
		return
	if _five(x, y, 1):
		_win(1)
		return
	if _moves >= N * N:
		_declare_win(2)
		_end_game("棋盘满了，和棋。")
		return
	_turn = 2
	_ai_t = 0.28
	_status_lbl.text = "同桌在想…"
	queue_redraw()


func _ai_play() -> void:
	var best := _best_cell(2)
	if best.x < 0:
		return
	_place(best.x, best.y, 2)
	if _five(best.x, best.y, 2):
		_win(2)
		return
	if _moves >= N * N:
		_declare_win(2)
		_end_game("棋盘满了，和棋。")
		return
	_turn = 1
	_status_lbl.text = "轮到你了"
	queue_redraw()


func _win(who: int) -> void:
	if _net_mode:
		if who == _my_stone:
			_status_lbl.text = "你赢了！"
			_declare_win()
			_end_game("你赢了！", true)
		else:
			_status_lbl.text = "%s 连成五子了。" % _peer_name()
			_end_game("%s 连成五子了。" % _peer_name(), true)
		queue_redraw()
		return
	if who == 1:
		_declare_win()
		_end_game("你赢了！")
	else:
		_end_game("同桌连成五子了。")
	queue_redraw()


func _place(x: int, y: int, who: int) -> void:
	_b[y * N + x] = who
	_moves += 1


## 五连判定：从落点向四个方向各数一遍
func _five(x: int, y: int, who: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
		var n := 1
		for s in [1, -1]:
			var cx: int = x + (d as Vector2i).x * int(s)
			var cy: int = y + (d as Vector2i).y * int(s)
			while cx >= 0 and cx < N and cy >= 0 and cy < N and int(_b[cy * N + cx]) == who:
				n += 1
				cx += (d as Vector2i).x * int(s)
				cy += (d as Vector2i).y * int(s)
		if n >= 5:
			return true
	return false


## 电脑选点：先看自己能不能连成，再看要不要堵玩家。
## 打分是一个很朴素的"这条线现在有多长、两头有没有空"，
## 够用，而且不会下得太蠢（会堵活三、会抢先手）。
func _best_cell(who: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_s := -1.0
	var other := 3 - who
	for y in N:
		for x in N:
			if int(_b[y * N + x]) != 0:
				continue
			if not _near_stone(x, y):
				continue
			var s := _point_score(x, y, who) * 1.0 + _point_score(x, y, other) * 0.92
			if s > best_s:
				best_s = s
				best = Vector2i(x, y)
	if best.x < 0:
		best = Vector2i(N / 2, N / 2)
	return best


func _near_stone(x: int, y: int) -> bool:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var cx: int = x + int(dx)
			var cy: int = y + int(dy)
			if cx >= 0 and cx < N and cy >= 0 and cy < N and int(_b[cy * N + cx]) != 0:
				return true
	return false


## 假设 who 落在 (x,y)，四个方向合起来值多少分
func _point_score(x: int, y: int, who: int) -> float:
	var total := 0.0
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
		var n := 1
		var open := 0
		for s in [1, -1]:
			var cx: int = x + (d as Vector2i).x * int(s)
			var cy: int = y + (d as Vector2i).y * int(s)
			while cx >= 0 and cx < N and cy >= 0 and cy < N and int(_b[cy * N + cx]) == who:
				n += 1
				cx += (d as Vector2i).x * int(s)
				cy += (d as Vector2i).y * int(s)
			if cx >= 0 and cx < N and cy >= 0 and cy < N and int(_b[cy * N + cx]) == 0:
				open += 1
		total += _run_value(n, open)
	return total


func _run_value(n: int, open: int) -> float:
	if n >= 5:
		return 1000000.0
	if n == 4:
		return 12000.0 if open >= 1 else 900.0
	if n == 3:
		return 1200.0 if open == 2 else (260.0 if open == 1 else 40.0)
	if n == 2:
		return 120.0 if open == 2 else (26.0 if open == 1 else 6.0)
	return 8.0 if open >= 1 else 1.0
