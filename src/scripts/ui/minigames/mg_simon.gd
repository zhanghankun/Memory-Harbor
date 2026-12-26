# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 音乐厅 · 记忆回响（Simon）
##
## **只在共建港湾 / 多人模式里有这一局**：两个人一起玩。
## 规则：灯笼按顺序一盏盏亮过；轮到谁，谁就从第一盏开始照着顺序重念一遍。
## 念对了可以再添一盏灯（轮到对面）；谁先点错一盏，谁就输。
## 第一名拿到港湾货币 +5；输了不扣分。

const COLORS := [
	Color("e07a5f"),   # 橘灯
	Color("e9c46a"),   # 黄灯
	Color("6a9e7c"),   # 绿灯
	Color("6b8fd1"),   # 蓝灯
]
const NAMES := ["橘灯", "黄灯", "绿灯", "蓝灯"]
const START_LEN := 3
const LIT_SECS := 0.46
const DARK_SECS := 0.20

var _seq: Array = []
var _turn := ""
var _phase := "lobby"        # lobby / watch / input / wait_other / add / over
var _watch_t := 0.0
var _flash := -1
var _flash_t := 0.0
var _inp_i := 0
var _rng := RandomNumberGenerator.new()
var _ready_t := 0.0


func is_online() -> bool:
	return true


func needs_shared() -> bool:
	return true


func game_title() -> String:
	return "音乐厅 · 记忆回响"


func game_rule() -> String:
	return "两人轮流：照着亮灯顺序从第一盏开始点一遍，点对了再加一盏；先点错的人输"


func game_win_score() -> int:
	return 0


func score_name() -> String:
	return "灯序"


func is_endless() -> bool:
	return true


func game_budget() -> int:
	return 9999


func _new_game() -> void:
	super()
	_seq = []
	_turn = ""
	_phase = "lobby"
	_watch_t = 0.0
	_flash = -1
	_flash_t = 0.0
	_inp_i = 0
	_rng.randomize()
	_ready_t = 0.0
	_score_lbl.text = "要先念的灯：—"
	if not _net_active():
		_status_lbl.text = "记忆回响要两个人 —— 到「共建港湾」里，和同时在线的好友一起打开音乐厅"
		_phase = "over"
	else:
		_status_lbl.text = "等另一盏灯也亮起来…（要两个人同时在线）"
	queue_redraw()


func _on_net_peer() -> void:
	if _phase != "lobby":
		return
	if _net_self() < _net_peer:
		# 名字靠前的是出题方：等对方喊"准备好了"就发第一组灯
		_status_lbl.text = "对手 %s 来了，等他就位…" % _net_peer
	else:
		_status_lbl.text = "对手 %s 来了，准备开始…" % _net_peer
		_net_send({"t": "ready"})
		_ready_t = 0.7


func _on_net_msg(d: Dictionary) -> void:
	if _phase == "over" or over:
		return
	match str(d.get("t", "")):
		"ready":
			if _net_self() < _net_peer and _phase == "lobby":
				_start_as_host()
		"begin":
			if _phase == "lobby":
				var sq: Variant = d.get("seq", [])
				_seq = []
				if typeof(sq) == TYPE_ARRAY:
					for c in sq:
						_seq.append(int(c))
				_turn = str(d.get("turn", ""))
				_begin_watch()
		"add":
			var sq2: Variant = d.get("seq", [])
			_seq = []
			if typeof(sq2) == TYPE_ARRAY:
				for c in sq2:
					_seq.append(int(c))
			_turn = str(d.get("turn", ""))
			_begin_watch()
		"lose":
			_win_here("对面点错了一盏灯 —— 你赢了！")


func _start_as_host() -> void:
	_rng.randomize()
	_seq = []
	for i in START_LEN:
		_seq.append(_rng.randi_range(0, 3))
	# 出题方先出灯，客人先念
	_turn = _net_peer
	_net_send({"t": "begin", "seq": _seq, "turn": _turn})
	_begin_watch()


func _begin_watch() -> void:
	if _seq.is_empty():
		return
	_phase = "watch"
	_watch_t = 0.0
	_inp_i = 0
	_flash = -1
	_flash_t = 0.0
	if _turn == _net_self():
		_status_lbl.text = "看着灯 —— 等一下轮到你从第一盏开始念"
	else:
		_status_lbl.text = "看着灯 —— 等 %s 念" % _net_peer
	_score_lbl.text = "要先念的灯：%d 盏" % _seq.size()
	queue_redraw()


func _prev_line() -> String:
	var parts: Array = []
	for c in _seq:
		parts.append(NAMES[int(c)])
	return " → ".join(parts)


func _process(delta: float) -> void:
	if over:
		return
	_net_handshake_tick(delta)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash = -1
			queue_redraw()
	if _phase == "lobby":
		# 客人隔一会儿再喊一声"准备好了"（怕对面还没开始听）
		if _net_active() and not _net_peer.is_empty() and _net_self() > _net_peer:
			_ready_t -= delta
			if _ready_t <= 0.0:
				_ready_t = 0.8
				_net_send({"t": "ready"})
		return
	if _phase != "watch":
		return
	_watch_t += delta
	var step := LIT_SECS + DARK_SECS
	var idx := int(_watch_t / step)
	if idx >= _seq.size():
		_flash = -1
		if _turn == _net_self():
			_phase = "input"
			_inp_i = 0
			_status_lbl.text = "轮到你：照着刚才的顺序，从第一盏开始点（共 %d 盏）" % _seq.size()
		else:
			_phase = "wait_other"
			_status_lbl.text = "轮到 %s 念了…" % _net_peer
		queue_redraw()
		return
	var lit := fmod(_watch_t, step) < LIT_SECS
	var want := int(_seq[idx]) if lit else -1
	if want != _flash:
		_flash = want
		queue_redraw()


func _lantern_center(i: int) -> Vector2:
	var cx := BOARD.position.x + (BOARD.size.x * 0.29 if i % 2 == 0 else BOARD.size.x * 0.71)
	var cy := BOARD.position.y + (BOARD.size.y * 0.30 if i < 2 else BOARD.size.y * 0.72)
	return Vector2(cx, cy)


func _tap_lantern(i: int) -> void:
	if over or _phase == "over":
		return
	if _phase == "watch" or _phase == "lobby" or _phase == "wait_other":
		return
	if _phase == "input":
		if i == int(_seq[_inp_i]):
			_inp_i += 1
			_flash = i
			_flash_t = 0.22
			if _inp_i >= _seq.size():
				_phase = "add"
				_status_lbl.text = "念对了！再添一盏灯，然后轮到 %s" % _net_peer
				queue_redraw()
		else:
			# 点错了：对面赢
			_phase = "over"
			_net_send({"t": "lose"})
			_end_game("第 %d 盏点成了%s（应该是%s）… 对面赢了。" % [
				_inp_i + 1, NAMES[i], NAMES[int(_seq[_inp_i])]], true)
			queue_redraw()
		return
	if _phase == "add":
		_seq.append(i)
		_turn = _net_peer
		_net_send({"t": "add", "seq": _seq, "turn": _turn})
		_begin_watch()


func _win_here(text: String) -> void:
	if over or _phase == "over":
		return
	_phase = "over"
	_status_lbl.text = text
	_declare_win(5)
	_end_game(text, true)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	var pos := Vector2(-1, -1)
	if event is InputEventScreenTouch:
		if not (event as InputEventScreenTouch).pressed:
			return
		pos = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = mb.position
	else:
		return
	for i in 4:
		if pos.distance_to(_lantern_center(i)) <= 62.0:
			_tap_lantern(i)
			return


func _draw() -> void:
	_board_bg()
	for i in 4:
		var c := _lantern_center(i)
		var lit := _flash == i
		var col: Color = COLORS[i]
		if lit:
			draw_circle(c, 66.0, Color(col.r, col.g, col.b, 0.28))
			draw_circle(c, 54.0, col.lightened(0.18))
		else:
			draw_circle(c, 52.0, Color(col.r, col.g, col.b, 0.55))
		draw_arc(c, 54.0, 0.0, TAU, 40, Color(0.36, 0.30, 0.22, 0.55), 2.0)
		# 小灯穗
		draw_line(c + Vector2(0, 54), c + Vector2(0, 66), Color(0.45, 0.36, 0.25), 2.0)
		_text(c + Vector2(-50, 86), NAMES[i], 13, Color(0.42, 0.36, 0.27),
			HORIZONTAL_ALIGNMENT_CENTER, 100.0)
	# 顶部一行轮次 / 进度
	var head := "你  vs  %s" % _peer_name()
	_text(Vector2(BOARD.position.x + 6, BOARD.position.y - 8), head, 14,
		Color(0.42, 0.36, 0.27))
	if not _seq.is_empty() and _phase != "watch":
		_text(Vector2(BOARD.position.x + 6, BOARD.end.y + 12),
			"已念 %d / %d 盏" % [_inp_i, _seq.size()], 13,
			Color(0.47, 0.42, 0.34))
	if _phase == "lobby":
		_text(Vector2(BOARD.position.x + 20, BOARD.position.y + 220),
			"等第二位玩家…（共建港湾里两人同时打开音乐厅）", 15,
			Color(0.42, 0.36, 0.27), HORIZONTAL_ALIGNMENT_CENTER, BOARD.size.x - 40.0)
