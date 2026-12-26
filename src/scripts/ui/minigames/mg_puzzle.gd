# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 警察局 · 合作拼图 / 共建地标
##
## 一张 4×4 的拼图（雕塑 / 大榕树 两种，每次随机一种）打散了放在右边。
## 点一块碎片，再点它该在的格子 —— 放对了就嵌进去，放错了退回去。
## 共建港湾里两个人同时打开这一局：拼上哪一块会同步给对方，两个人一起拼完，
## 城里就永久多出那座雕塑 / 那棵大榕树（game_reward_landmark 落到最近的空地）。

const G := 4
const CELL := 62.0

## 两种地标各自的 16 块配色（按 4×4 行序）
const PALETTES := {
	"statue": [
		"c9ccd4", "b7bcc8", "b7bcc8", "c9ccd4",
		"b7bcc8", "9fa6b6", "9fa6b6", "b7bcc8",
		"a9afbd", "d8d2c4", "d8d2c4", "a9afbd",
		"8f96a8", "8f96a8", "8f96a8", "8f96a8",
	],
	"banyan": [
		"6f9e63", "7fae6f", "7fae6f", "6f9e63",
		"7fae6f", "5c8a54", "5c8a54", "7fae6f",
		"8a6a4a", "7a5a3e", "7a5a3e", "8a6a4a",
		"8a6a4a", "6d4f35", "6d4f35", "8a6a4a",
	],
}
const PUZZLE_NAMES := {"statue": "雕塑", "banyan": "大榕树"}

var _puzzle := "statue"
var _seed_v := 1
var _tray: Array = []          # 打乱后的碎片编号（每块属于 slot = 编号）
var _placed: Array = []        # 16 个 bool
var _sel := -1
var _rng := RandomNumberGenerator.new()
var _done := false
var _wrong_t := 0.0
var _wrong_slot := -1
var _pulse_t := 0.0
var _hi_t := 0.0


func is_online() -> bool:
	return true


func game_title() -> String:
	return "警察局 · 合作拼图"


func game_rule() -> String:
	return "点右边一块碎片 → 点它该在的格子 · 两个人一起拼完（16 块）＝ 城里落成永久地标"


func game_win_score() -> int:
	return 0


func score_name() -> String:
	return "拼图"


func is_endless() -> bool:
	return true


func game_budget() -> int:
	return 9999


func _new_game() -> void:
	super()
	_done = false
	_sel = -1
	_wrong_t = 0.0
	_wrong_slot = -1
	_rng.randomize()
	_puzzle = "banyan" if _rng.randf() < 0.5 else "statue"
	_seed_v = _rng.randi_range(1, 999999)
	_shuffle_tray()
	_score_lbl.text = "拼图 0 / %d" % (G * G)
	_status_lbl.text = "点右边一块碎片，再点它该去的位置（已拼 0 / 16）"
	if _net_active() and not _net_peer.is_empty() and _net_self() < _net_peer:
		_net_send({"t": "sync", "seed": _seed_v, "puzzle": _puzzle, "placed": []})
	queue_redraw()


func _shuffle_tray() -> void:
	_rng.seed = _seed_v
	_tray = []
	for i in G * G:
		_tray.append(i)
		_placed.append(false)
	# Fisher-Yates（seed 固定 → 两边打乱顺序一样）
	for i in range(_tray.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t: int = _tray[i]
		_tray[i] = _tray[j]
		_tray[j] = t


func _placed_count() -> int:
	var n := 0
	for b in _placed:
		if bool(b):
			n += 1
	return n


func _on_net_peer() -> void:
	if _done:
		return
	if _net_self() < _net_peer:
		var pl: Array = []
		for i in _placed.size():
			if bool(_placed[i]):
				pl.append(i)
		_net_send({"t": "sync", "seed": _seed_v, "puzzle": _puzzle, "placed": pl})
	else:
		_status_lbl.text = "和 %s 一起拼！（已拼 %d / 16）" % [_net_peer, _placed_count()]


func _on_net_msg(d: Dictionary) -> void:
	if _done:
		return
	match str(d.get("t", "")):
		"sync":
			if _placed_count() == 0:
				_puzzle = str(d.get("puzzle", _puzzle))
				var sd := int(d.get("seed", _seed_v))
				if sd != _seed_v:
					_seed_v = sd
					_tray = []
					_placed = []
					_shuffle_tray()
				var pl: Variant = d.get("placed", [])
				if typeof(pl) == TYPE_ARRAY:
					for v in pl:
						var k := int(v)
						if k >= 0 and k < _placed.size():
							_placed[k] = true
				_refresh_hud_text()
				queue_redraw()
		"put":
			var k2 := int(d.get("i", -1))
			if k2 >= 0 and k2 < _placed.size() and not bool(_placed[k2]):
				_placed[k2] = true
				_refresh_hud_text()
				_check_done()
				queue_redraw()


func _refresh_hud_text() -> void:
	var n := _placed_count()
	_score_lbl.text = "拼图 %d / %d" % [n, G * G]
	if not _done:
		if _net_peer.is_empty() and _net_active():
			_status_lbl.text = "自己先拼着 —— 好友同时也打开警察局，就能一起拼（已拼 %d / 16）" % n
		else:
			_status_lbl.text = "和 %s 一起拼！（已拼 %d / 16）" % [_peer_name(), n]


func _process(delta: float) -> void:
	if over:
		return
	_net_handshake_tick(delta)
	if _wrong_t > 0.0:
		_wrong_t -= delta
		if _wrong_t <= 0.0:
			_wrong_slot = -1
			queue_redraw()
	if _pulse_t > 0.0:
		_pulse_t -= delta
		if _pulse_t <= 0.0:
			queue_redraw()
	if _net_active() and not _net_peer.is_empty() and _net_self() < _net_peer \
			and not _done and _placed_count() == 0:
		_hi_t -= delta
		if _hi_t <= 0.0:
			_hi_t = 2.0
			_net_send({"t": "sync", "seed": _seed_v, "puzzle": _puzzle, "placed": []})


func _grid_origin() -> Vector2:
	return Vector2(BOARD.position.x + 14.0, BOARD.position.y + 56.0)


func _slot_center(i: int) -> Vector2:
	var o := _grid_origin()
	return o + Vector2((i % G + 0.5) * CELL, (i / G + 0.5) * CELL)


func _tray_rect(pos: int) -> Rect2:
	# 右边 4 列 × 4 行的小碎片
	var ox := BOARD.position.x + 292.0
	var oy := BOARD.position.y + 56.0
	var s := 34.0
	return Rect2(ox + (pos % 4) * (s + 6.0), oy + (pos / 4) * (s + 6.0), s, s)


func _color_of(slot: int) -> Color:
	var pal: Array = PALETTES.get(_puzzle, PALETTES["statue"])
	return Color(str(pal[clampi(slot, 0, 15)]))


func _tap_pos(pos: Vector2) -> void:
	if over or _done:
		return
	# 先看格子
	var o := _grid_origin()
	for i in G * G:
		if Rect2(o + Vector2((i % G) * CELL, (i / G) * CELL), Vector2(CELL, CELL)).has_point(pos):
			_try_place(i)
			return
	# 再看右边碎片盘
	for p in _tray.size():
		var slot := int(_tray[p])
		if bool(_placed[slot]):
			continue
		if _tray_rect(p).has_point(pos):
			_sel = slot
			_pulse_t = 0.3
			_status_lbl.text = "选中碎片 %d 号 —— 点它该在的格子" % (slot + 1)
			queue_redraw()
			return


func _try_place(slot: int) -> void:
	if over or _done:
		return
	if _sel < 0:
		_status_lbl.text = "先在右边点一块碎片"
		return
	if bool(_placed[slot]):
		_status_lbl.text = "这一格已经拼好了"
		return
	if _sel != slot:
		_wrong_t = 0.35
		_wrong_slot = slot
		_status_lbl.text = "这块放不进这一格，再看看"
		_sel = -1
		queue_redraw()
		return
	# 放对了
	_placed[slot] = true
	_sel = -1
	_net_send({"t": "put", "i": slot})
	_refresh_hud_text()
	_check_done()
	queue_redraw()


func _check_done() -> void:
	if _done or _placed_count() < G * G:
		return
	_done = true
	var pname := str(PUZZLE_NAMES.get(_puzzle, "地标"))
	if host != null and host.has_method("game_reward_landmark"):
		host.call("game_reward_landmark", _puzzle)
	_status_lbl.text = "拼好了！「%s」已经立在城里啦。" % pname
	_declare_win(5)
	_end_game("和搭档一起拼成了「%s」。" % pname, true)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if event is InputEventScreenTouch:
		if not (event as InputEventScreenTouch).pressed:
			return
		_tap_pos((event as InputEventScreenTouch).position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_tap_pos(mb.position)


func _draw() -> void:
	_board_bg()
	var o := _grid_origin()
	_text(Vector2(o.x, o.y - 14.0), "目标：%s（%d 块）" % [
		str(PUZZLE_NAMES.get(_puzzle, "地标")), G * G], 14, Color(0.42, 0.36, 0.27))
	# 格子
	for i in G * G:
		var r := Rect2(o + Vector2((i % G) * CELL, (i / G) * CELL), Vector2(CELL - 4.0, CELL - 4.0))
		if bool(_placed[i]):
			var col := _color_of(i)
			draw_rect(r, col)
			draw_rect(r, col.darkened(0.25), false, 1.5)
		else:
			draw_rect(r, Color(1, 1, 1, 0.55))
			draw_rect(r, Color(0.72, 0.66, 0.55, 0.9), false, 1.2)
			if _wrong_slot == i and _wrong_t > 0.0:
				draw_rect(r, Color(0.84, 0.32, 0.26, 0.55), false, 2.6)
	# 拼好的外框
	draw_rect(Rect2(o - Vector2(3, 3), Vector2(G * CELL + 2.0, G * CELL + 2.0)),
		Color(0.55, 0.47, 0.36, 0.6), false, 1.4)
	# 右边碎片盘
	for p in _tray.size():
		var slot := int(_tray[p])
		if bool(_placed[slot]):
			continue
		var rr := _tray_rect(p)
		var c := _color_of(slot)
		var is_sel := _sel == slot
		if is_sel:
			rr = rr.grow(2.0 + (0.8 if _pulse_t > 0.0 else 0.0))
		draw_rect(rr, c)
		draw_rect(rr, Color(0.98, 0.82, 0.35) if is_sel else c.darkened(0.25), false, 2.4 if is_sel else 1.2)
	# 小提示
	if _sel >= 0:
		_text(Vector2(o.x, BOARD.end.y - 14.0), "已选 %d 号碎片 → 点左边格子放下" % (_sel + 1),
			13, Color(0.62, 0.42, 0.22))
	else:
		_text(Vector2(o.x, BOARD.end.y - 14.0), "搭档：%s" % _peer_name(), 13,
			Color(0.47, 0.42, 0.34))
