# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 邮局 · 邮车大冒险（横板 2D 赛跑）
##
## 像马里奥一样从左往右跑：邮车自己往前开，按跳跃（空格 / ↑ / 点一下屏幕）
## 跳过木箱、路障和邮筒；撞上会被弹回去、慢半拍。终点是一面邮局的旗子。
## 共建港湾里好友同时打开这一局 → 两个人各开一辆邮车比赛，谁先到旗子谁赢。
## 单人也能跑（当作练习，跑完照样 +5 港湾货币）。
##
## **这一局没有"攒够多少分算赢"**：金币只是顺手捡的，胜负只在冲到终点旗那一刻定
## （`_on_finish` → `_finished_win` → `_declare_win(5)`）。
## 所以这里覆写了 `_add()`，不接父类那套"分数够到 `_target` 就判赢" —— 父类
## `_target = maxi(game_win_score(), 1)` 恒为 1，照它走的话吃到第一枚金币就
## `_declare_win()` → `over = true`，`_process` 立刻 return，比赛在 x≈380 冻住，
## 永远跑不到旗子（设计负责人审读时抓到的现网缺陷）。

const TRACK := 2300.0
const GRAV := 1250.0
const JUMP_V := 470.0
const SPEED := 235.0
const SLOW_SECS := 0.75
const COIN_R := 11.0

## 固定赛道：木箱 / 路障 / 邮筒（x 为世界坐标，h 为要跳过去的高度）
const OBSTACLES := [
	{"x": 380.0, "w": 42.0, "h": 34.0, "kind": "crate"},
	{"x": 600.0, "w": 36.0, "h": 44.0, "kind": "cone"},
	{"x": 840.0, "w": 46.0, "h": 40.0, "kind": "crate"},
	{"x": 1080.0, "w": 34.0, "h": 52.0, "kind": "post"},
	{"x": 1330.0, "w": 44.0, "h": 38.0, "kind": "crate"},
	{"x": 1560.0, "w": 36.0, "h": 46.0, "kind": "cone"},
	{"x": 1800.0, "w": 40.0, "h": 42.0, "kind": "post"},
	{"x": 2000.0, "w": 44.0, "h": 36.0, "kind": "crate"},
]
## 赛道上的金币（浮在半空，跳起来顺手吃）
const COINS := [
	[380.0, 74.0], [600.0, 88.0], [840.0, 80.0], [1080.0, 100.0],
	[1330.0, 78.0], [1560.0, 92.0], [1800.0, 86.0], [2000.0, 74.0],
	[1200.0, 40.0], [1700.0, 40.0],
]

var _px := 0.0
var _py := 0.0
var _vy := 0.0
var _on_ground := true
var _slow_t := 0.0
var _hit_t := 0.0
var _coins: Array = []        # 还没吃掉的金币下标
var _cam_x := 0.0
var _finished := false
var _peer_x := -1.0
var _peer_py := 0.0
var _peer_fin := false
var _send_t := 0.0
var _t := 0.0
var _wheel := 0.0


func is_online() -> bool:
	return true


func game_title() -> String:
	return "邮局 · 邮车大冒险"


func game_rule() -> String:
	return "邮车自动往前开 · 按跳跃（空格 / ↑ / 点屏幕）跳过木箱路障 · 先冲到终点旗子的人赢"


## 这一局不是"分数够就赢"，所以这里返回 0（父类拿它当达标线，见文件头）。
func game_win_score() -> int:
	return 0


func score_name() -> String:
	return "金币"


## 一局定胜负：冲过终点旗就结束（不续排）。
## 以前返回 true，成功页会给出「继续挑战」—— 但赛跑没有"再攒一轮"这回事，
## 按了只是把线抬高再跑一遍；改回 false，成功页就是「再来一局 / 关上」。
func is_endless() -> bool:
	return false


func game_budget() -> int:
	return 9999


## 吃金币：只记分、刷 HUD，**不判赢**（判赢只在 `_on_finish`）。
## 父类 `_add()` 会拿 `score >= _target` 去 `_declare_win()`，见文件头。
func _add(pts: int) -> void:
	if over or pts <= 0:
		return
	score += pts
	_refresh_hud()


## HUD 上这一局写的是"金币 + 已跑多少米"，不是父类那套"分数 / 目标"
## （`_target` 在这里恒为 1，照父类写出来会是"金币 3 / 1"）。
func _refresh_hud() -> void:
	if _score_lbl != null:
		_score_lbl.text = "金币 %d　·　进度 %d / %d m" % [
			score, int(_px / 100.0), int(TRACK / 100.0)]
	if _wallet_lbl != null:
		_wallet_lbl.text = "✦ %d　·　今天还能赢 %d 次" % [_wallet(), _wins_left()]


func _new_game() -> void:
	super()
	_px = 0.0
	_py = 0.0
	_vy = 0.0
	_on_ground = true
	_slow_t = 0.0
	_hit_t = 0.0
	_coins = []
	for i in COINS.size():
		_coins.append(i)
	_cam_x = 0.0
	_finished = false
	_peer_x = -1.0
	_peer_py = 0.0
	_peer_fin = false
	_send_t = 0.0
	_t = 0.0
	_wheel = 0.0
	_score_lbl.text = "金币 0　·　进度 0 / %d m" % int(TRACK / 100.0)
	if _net_active():
		_status_lbl.text = "按跳跃出发！和好友比谁先到终点旗"
	else:
		_status_lbl.text = "按跳跃出发（单人练习 · 到共建港湾里就是两人赛跑）"
	queue_redraw()


func _ground_y() -> float:
	return BOARD.end.y - 34.0


func _jump() -> bool:
	if over or _finished or not _on_ground:
		return false
	_vy = -JUMP_V
	_on_ground = false
	return true


func _process(delta: float) -> void:
	if over:
		return
	_net_handshake_tick(delta)
	if not _finished:
		_t += delta
		var sp := SPEED
		if _slow_t > 0.0:
			_slow_t -= delta
			sp *= 0.28
		# 重力 / 跳跃
		_py -= _vy * delta
		_vy += GRAV * delta
		if _py <= 0.0:
			_py = 0.0
			_vy = 0.0
			_on_ground = true
		_wheel += sp * delta * 0.25
		_px += sp * delta
		if _hit_t > 0.0:
			_hit_t -= delta
		# 撞到障碍：弹回去一点点 + 慢半拍
		var half := 20.0
		for ob in OBSTACLES:
			var ox := float(ob["x"])
			var ow := float(ob["w"])
			if _px + half > ox and _px - half < ox + ow:
				if _py < float(ob["h"]) - 4.0:
					_px = ox - half - 1.0
					_slow_t = SLOW_SECS
					_hit_t = 0.3
					_status_lbl.text = "撞到啦！退回去一点，重新跳过去"
		# 金币
		for ci in _coins.duplicate():
			var cx := float(COINS[int(ci)][0])
			var cy := float(COINS[int(ci)][1])
			if absf(_px - cx) < 26.0 and absf(_py - cy) < 40.0:
				_coins.erase(ci)
				_add(1)
		_score_lbl.text = "金币 %d　·　进度 %d / %d m" % [
			score, int(_px / 100.0), int(TRACK / 100.0)]
		# 终点
		if _px >= TRACK:
			_px = TRACK
			_finished = true
			_on_finish()
		# 同步位置给好友
		if _net_active() and not _net_peer.is_empty():
			_send_t -= delta
			if _send_t <= 0.0:
				_send_t = 0.12
				_net_send({"t": "p", "x": int(_px), "y": int(_py)})
	# 镜头跟着自己，但别超出赛道
	_cam_x = clampf(_px - 120.0, 0.0, maxf(0.0, TRACK + 120.0 - BOARD.size.x))
	queue_redraw()


func _on_finish() -> void:
	_net_send({"t": "f"})
	if not _net_active() or _net_peer.is_empty():
		_finished_win(true)          # 单人练习 / 城里还没别人：跑完就算赢
	else:
		_finished_win(not _peer_fin)


func _finished_win(first: bool) -> void:
	if over:
		return
	if first:
		_status_lbl.text = "你第一个冲过终点旗！"
		_declare_win(5)
		_end_game("第一个冲过终点！", true)
	else:
		_status_lbl.text = "到终点啦 —— %s 先到一步。" % _peer_name()
		_end_game("到终点了，%s 先到一步。" % _peer_name(), true)
	queue_redraw()


func _on_net_peer() -> void:
	if _finished:
		_net_send({"t": "f"})
	else:
		_status_lbl.text = "对手 %s 来了 —— 先到终点旗的赢！" % _net_peer


func _on_net_msg(d: Dictionary) -> void:
	match str(d.get("t", "")):
		"p":
			_peer_x = float(d.get("x", _peer_x))
			_peer_py = float(d.get("y", 0))
		"f":
			_peer_fin = true
			if _finished:
				return
			_status_lbl.text = "%s 已经到终点了 —— 快冲！" % _net_peer


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			_jump()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_jump()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode in [KEY_SPACE, KEY_UP, KEY_W, KEY_ENTER]:
			_jump()


func _draw_car(sx: float, sy: float, body: Color, ghost: bool) -> void:
	# 小邮车：圆角车身 + 车窗 + 两只轮子
	var w := 48.0
	var h := 26.0
	var r := Rect2(sx - w * 0.5, sy - h, w, h)
	if ghost:
		body.a = 0.42
	draw_rect(r, body)
	draw_rect(Rect2(sx - w * 0.5 + 8.0, sy - h - 12.0, w * 0.5, 13.0),
		Color(body.r, body.g, body.b, 0.85 if ghost else 1.0))
	draw_rect(Rect2(sx - w * 0.5 + 11.0, sy - h - 9.0, w * 0.5 - 6.0, 8.0),
		Color(0.90, 0.95, 0.98, 0.6 if ghost else 1.0))
	draw_circle(Vector2(sx - w * 0.28, sy), 6.0, Color(0.20, 0.19, 0.18))
	draw_circle(Vector2(sx + w * 0.28, sy), 6.0, Color(0.20, 0.19, 0.18))


func _draw() -> void:
	_board_bg()
	var gy := _ground_y()
	var bx := BOARD.position.x
	var bw := BOARD.size.x
	var by := BOARD.position.y
	# 画面里只画 Board 范围：简单的裁剪（地形都在 Board 内）
	draw_rect(BOARD, PAPER)
	# 远景山丘 + 云（随镜头缓慢移动）
	for k in 3:
		var hx := bx + fposmod(float(k) * 210.0 - _cam_x * 0.35, bw + 160.0) - 80.0
		draw_circle(Vector2(hx, gy - 12.0), 62.0, Color(0.82, 0.88, 0.82, 0.75))
	for k in 2:
		var hx := bx + fposmod(float(k) * 240.0 - _cam_x * 0.55, bw + 200.0) - 100.0
		draw_circle(Vector2(hx, gy - 8.0), 46.0, Color(0.72, 0.82, 0.70, 0.75))
	# 路面
	draw_rect(Rect2(bx, gy, bw, 34.0), Color(0.80, 0.74, 0.62))
	draw_line(Vector2(bx, gy), Vector2(bx + bw, gy), Color(0.60, 0.53, 0.42), 2.0)
	# 路边的虚线
	var dash := fposmod(-_cam_x, 44.0)
	while dash < bw:
		draw_rect(Rect2(bx + dash, gy + 18.0, 20.0, 4.0), Color(0.95, 0.92, 0.84, 0.9))
		dash += 44.0
	# 障碍
	for ob in OBSTACLES:
		var ox := float(ob["x"]) - _cam_x
		var ow := float(ob["w"])
		if ox < -60.0 or ox > bw + 60.0:
			continue
		var oh := float(ob["h"])
		var r := Rect2(bx + ox, gy - oh, ow, oh)
		match str(ob["kind"]):
			"crate":
				draw_rect(r, Color(0.66, 0.48, 0.30))
				draw_rect(r, Color(0.42, 0.30, 0.18), false, 2.0)
				draw_line(r.position, r.end, Color(0.42, 0.30, 0.18), 1.2)
				draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y),
					Color(0.42, 0.30, 0.18), 1.2)
			"cone":
				draw_colored_polygon(PackedVector2Array([
					Vector2(r.position.x, r.end.y), Vector2(r.get_center().x, r.position.y),
					Vector2(r.end.x, r.end.y)]), Color(0.88, 0.47, 0.26))
				draw_rect(Rect2(r.position.x - 3.0, r.end.y - 5.0, ow + 6.0, 5.0),
					Color(0.55, 0.30, 0.18))
			_:
				draw_rect(r, Color(0.30, 0.50, 0.40))
				draw_rect(Rect2(r.position.x - 3.0, r.position.y - 5.0, ow + 6.0, 7.0),
					Color(0.24, 0.40, 0.32))
	# 金币
	for ci in _coins:
		var cx := float(COINS[int(ci)][0]) - _cam_x
		var cy := float(COINS[int(ci)][1])
		if cx < -30.0 or cx > bw + 30.0:
			continue
		draw_circle(Vector2(bx + cx, gy - cy), COIN_R, Color(0.95, 0.75, 0.28))
		draw_arc(Vector2(bx + cx, gy - cy), COIN_R, 0.0, TAU, 20, Color(0.72, 0.52, 0.16), 1.6)
	# 终点旗
	var fx := TRACK - _cam_x
	if fx > -40.0 and fx < bw + 40.0:
		draw_line(Vector2(bx + fx, gy), Vector2(bx + fx, gy - 96.0), Color(0.36, 0.30, 0.24), 3.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(bx + fx, gy - 96.0), Vector2(bx + fx + 46.0, gy - 82.0),
			Vector2(bx + fx, gy - 68.0)]), Color(0.85, 0.33, 0.28))
	# 对手邮车（同屏才画）
	if _peer_x >= 0.0:
		var px2 := _peer_x - _cam_x
		if px2 > -40.0 and px2 < bw + 40.0:
			_draw_car(bx + px2, gy - _peer_py, Color(0.32, 0.55, 0.52), true)
	# 我的邮车
	var myx := _px - _cam_x
	var shake := 0.0
	if _hit_t > 0.0:
		shake = sin(_hit_t * 60.0) * 2.5
	_draw_car(bx + myx + shake, gy - _py, Color(0.24, 0.40, 0.62), false)
	# 棋盘外的进度条（Board 顶部）
	var bar_r := Rect2(bx + 10.0, by + 10.0, bw - 20.0, 8.0)
	draw_rect(bar_r, Color(0.82, 0.78, 0.70))
	var f0 := clampf(_px / TRACK, 0.0, 1.0)
	draw_rect(Rect2(bar_r.position, Vector2(bar_r.size.x * f0, bar_r.size.y)),
		Color(0.32, 0.55, 0.42))
	if _peer_x >= 0.0:
		var f1 := clampf(_peer_x / TRACK, 0.0, 1.0)
		draw_circle(Vector2(bar_r.position.x + bar_r.size.x * f1, bar_r.position.y + 4.0),
			7.0, Color(0.32, 0.55, 0.52))
	draw_circle(Vector2(bar_r.position.x + bar_r.size.x * f0, bar_r.position.y + 4.0),
		7.0, Color(0.24, 0.40, 0.62))
	# 画面裁剪：只保留 Board 里的内容（简单遮住边框外溢出的路）
	draw_rect(Rect2(bx, by, bw, 10.0), PAPER)
