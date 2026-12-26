# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 邮局 · 邮车夜路
##
## 俯视的三车道：邮车在最下面，障碍从上面滚下来，左右换道躲开。
## 撑满一分钟就算赢 —— 分数就是"坚持了多少秒"，所以卡片上写的是 0/60。
##
## 三条硬规矩：
##   1. 障碍只在路面里画。出生在路面外一点点，但绘制时按路面裁剪，
##      不会像上一版那样跑到卡片的白纸上。
##   2. 速度越跑越快（150 → 300 像素/秒），但每一排之间**留够竖直距离** ——
##      变道要时间，两排贴在一起就不是"躲"而是"赌"。
##   3. 迎面车的车速各自差一点点（0~5%），但**后车绝不会追上并撞上前车**：
##      新出生的那辆，速度被压在"同车道前面所有障碍里最慢的那一个"之下。

const LANES := 3
const CAR_W := 34.0
const CAR_H := 54.0
const SAFE_SECS := 60.0

## 一排障碍与下一排之间的竖直距离（像素）。越到后面越紧，但不低于 235。
## 上一版是 138~174 —— 车速 300 时只有半秒，换道换到一半就贴脸了。
const GAP_FAR := 300.0
const GAP_NEAR := 235.0

## 三类障碍：施工路障 / 迎面驶来的车 / 锥桶
const KINDS := [
	{"w": 56.0, "h": 30.0},
	{"w": 42.0, "h": 68.0},
	{"w": 26.0, "h": 32.0},
]
## 迎面车的几种车漆
const CAR_PAINT := [
	Color("7d92ab"), Color("9a6a72"), Color("6f8f7a"), Color("8b7f9e"),
]

var _lane := 1
var _px := 0.0
var _t := 0.0
var _speed := 150.0
var _obs: Array = []
var _spawn_t := 0.9
var _rng := RandomNumberGenerator.new()
var _dash := 0.0
var _crash := -1.0        # 撞车后的一小段抖动
var _last_sec := 0


func game_title() -> String:
	return "邮局 · 邮车夜路"


func game_win_score() -> int:
	return int(SAFE_SECS)


func game_budget() -> int:
	return 9999


## 邮车夜路是无限局：撑满一程算赢，然后问要不要接着开
func is_endless() -> bool:
	return true


func game_rule() -> String:
	return "← → / A D 换道（也可以点车道）· 躲开障碍 · 撑满 60 秒算赢 · 车速会越来越快"


func score_name() -> String:
	return "坚持"


func _new_game() -> void:
	super()
	_rng.randomize()
	_lane = 1
	_px = _lane_x(1)
	_t = 0.0
	_speed = 150.0
	_obs = []
	_spawn_t = 0.9
	_dash = 0.0
	_crash = -1.0
	_last_sec = 0
	_status_lbl.text = "撑满 60 秒"
	queue_redraw()


func _ready() -> void:
	super()
	# 把画布裁到路面：障碍可以整辆整块地画，滚进滚出的边角由 GPU 裁掉，
	# 既不会有一块"纯色补丁"顶在路面上，也不会把半个车头画到白纸上。
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, BOARD.grow(1.0))
	RenderingServer.canvas_item_set_clip(get_canvas_item(), true)


func _lane_x(i: int) -> float:
	var w := BOARD.size.x / float(LANES)
	return BOARD.position.x + w * (float(i) + 0.5)


func _lane_w() -> float:
	return BOARD.size.x / float(LANES)


func _car_y() -> float:
	return BOARD.end.y - 74.0


func _process(delta: float) -> void:
	if over:
		return
	if _crash >= 0.0:
		_crash += delta
		if _crash > 0.55:
			_crash = -1.0
		queue_redraw()
		return

	_t += delta
	# 越跑越快：60 秒里 150 → 300
	_speed = lerpf(150.0, 300.0, clampf(_t / SAFE_SECS, 0.0, 1.0))
	_dash = fmod(_dash + _speed * delta, 46.0)

	# 一秒一分：攒到 60 分就是"坚持满一分钟"
	var sec := int(floor(_t))
	if sec > _last_sec:
		_last_sec = sec
		_add(1)
		if over:
			queue_redraw()
			return
		if _t >= SAFE_SECS:
			_end_game("撑满一分钟 —— 邮车到站了。")
			queue_redraw()
			return
		_status_lbl.text = "已经撑了 %d 秒 · 还差 %d 秒" % [
			sec, maxi(0, int(SAFE_SECS) - sec)]

	# 换道：位置追着目标车道走（13 比原来的 11 更跟手，换道窗口才够用）
	_px = lerpf(_px, _lane_x(_lane), clampf(delta * 13.0, 0.0, 1.0))

	# 出生：间隔按"距离"算，不是按"秒"算 —— 车速变快时，
	# 如果按固定秒数出生，两排会越挤越近。
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn()
		var gap := lerpf(GAP_FAR, GAP_NEAR, clampf(_t / SAFE_SECS, 0.0, 1.0))
		_spawn_t = gap / maxf(_speed, 1.0) * _rng.randf_range(1.0, 1.15)

	# 障碍往下滚：每一件按自己的速度因子走（迎面车会稍微快一点）
	var keep: Array = []
	for o in _obs:
		var d: Dictionary = o
		d["y"] = float(d["y"]) + _speed * float(d["mul"]) * delta
		if float(d["y"]) < BOARD.end.y + 80.0:
			keep.append(d)
	_obs = keep

	# 撞车
	var car := Rect2(Vector2(_px - CAR_W * 0.5 + 4.0, _car_y() - CAR_H * 0.5 + 6.0),
		Vector2(CAR_W - 8.0, CAR_H - 12.0))
	for o in _obs:
		var d: Dictionary = o
		var pad: float = 5.0 if int(d["kind"]) == 2 else 4.0
		var r := Rect2(Vector2(float(d["x"]) - float(d["w"]) * 0.5 + pad,
			float(d["y"]) + pad),
			Vector2(float(d["w"]) - pad * 2.0, float(d["h"]) - pad * 2.0))
		if car.intersects(r):
			_crash = 0.0
			_end_game("撞上了 —— 本局坚持 %d 秒。" % sec)
			break

	queue_redraw()


## 同车道里，前面所有障碍中最慢的那个速度因子。
## 新出生的一件绝不能比它快 —— 否则后车会追上前车，在画面上就是两辆车叠在一起。
func _lane_cap(ln: int) -> float:
	var cap := 1.05
	for o in _obs:
		if int(o["lane"]) != ln:
			continue
		cap = minf(cap, float(o["mul"]))
	return cap


## 一次出生 1~2 个障碍，但**至少留一条空车道**：
## 三车道同排全堵上，是躲不掉的，那不是难度是耍赖。
func _spawn() -> void:
	var lanes := [0, 1, 2]
	lanes.shuffle()
	var n := 1
	if _t > 18.0 and _rng.randf() < 0.42:
		n = 2
	if _t > 40.0 and _rng.randf() < 0.22:
		n = 2
	for i in n:
		var ln: int = lanes[i]
		var kind := _rng.randi() % 3
		var spec: Dictionary = KINDS[kind]
		var mul := 1.0
		if kind == 1:
			# 迎面车：每辆差一点点，最多 5%
			mul = 1.0 + _rng.randf_range(0.0, 0.05)
		# 不许追上前面那一辆：压到同车道最慢的那一个之下
		mul = minf(mul, _lane_cap(ln))
		_obs.append({
			"lane": ln,
			"kind": kind,
			"x": _lane_x(ln) + _rng.randf_range(-7.0, 7.0),
			"y": BOARD.position.y - 78.0,
			"w": float(spec["w"]),
			"h": float(spec["h"]),
			"mul": mul,
			"tint": _rng.randi() % CAR_PAINT.size() if kind == 1 else 0,
		})


func _go(d: int) -> void:
	_lane = clampi(_lane + d, 0, LANES - 1)


func _input(event: InputEvent) -> void:
	if over or not is_visible_in_tree():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).keycode:
		KEY_LEFT, KEY_A:
			_go(-1)
		KEY_RIGHT, KEY_D:
			_go(1)
		_:
			return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if over:
		return
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not BOARD.has_point(mb.position):
		return
	var w := _lane_w()
	_lane = clampi(int((mb.position.x - BOARD.position.x) / w), 0, LANES - 1)


func _draw() -> void:
	# 路面
	_round_rect(BOARD, Color(0.26, 0.27, 0.30), 10.0)
	var inner := Rect2(BOARD.position + Vector2(4, 0), BOARD.size - Vector2(8, 0))
	draw_rect(inner, Color(0.31, 0.32, 0.35))
	# 车道虚线（跟着车速流动）
	for i in range(1, LANES):
		var x := BOARD.position.x + _lane_w() * float(i)
		var y := BOARD.position.y - 40.0 + _dash
		while y < BOARD.end.y:
			var seg := Rect2(Vector2(x - 1.5, y), Vector2(3, 24))
			draw_rect(seg.intersection(BOARD), Color(0.85, 0.83, 0.74, 0.85))
			y += 46.0
	# 路肩
	draw_rect(Rect2(BOARD.position, Vector2(5, BOARD.size.y)), Color(0.78, 0.74, 0.64))
	draw_rect(Rect2(Vector2(BOARD.end.x - 5, BOARD.position.y), Vector2(5, BOARD.size.y)),
		Color(0.78, 0.74, 0.64))
	draw_rect(BOARD, LINE, false, 1.0)

	# 障碍：整件画出来，边角交给画布裁剪（_ready 里设过 BOARD 裁切）
	for o in _obs:
		var d: Dictionary = o
		var w := float(d["w"])
		var h := float(d["h"])
		var r := Rect2(Vector2(float(d["x"]) - w * 0.5, float(d["y"])), Vector2(w, h))
		if not r.intersects(BOARD):
			continue
		match int(d["kind"]):
			0:
				_draw_barrier(r)
			1:
				_draw_oncoming(r, d)
			_:
				_draw_cone(r)

	# 邮车
	var shake := 0.0
	if _crash >= 0.0:
		shake = sin(_crash * 70.0) * 4.0 * (1.0 - _crash / 0.55)
	var cx := _px + shake
	var cy := _car_y()
	var cr := Rect2(Vector2(cx - CAR_W * 0.5, cy - CAR_H * 0.5), Vector2(CAR_W, CAR_H))
	_draw_mail_car(cr)

	# 顶部一行：还剩几秒
	_text(Vector2(BOARD.position.x + 10, BOARD.position.y + 16),
		"夜路 · %d 秒" % int(_t), 12, Color(0.92, 0.90, 0.82))

	if over:
		_round_rect(Rect2(BOARD.position.x, BOARD.position.y + 150, BOARD.size.x, 76),
			Color(1, 1, 1, 0.92), 12.0)
		_text(Vector2(BOARD.position.x, BOARD.position.y + 200), "本局结束", 26, INK,
			HORIZONTAL_ALIGNMENT_CENTER, BOARD.size.x)


# --------------------------------------------------------------------------
# 障碍的画
# --------------------------------------------------------------------------

## 施工路障：两块斜条纹的板子架在两条腿上，顶上一盏黄灯一闪一闪。
func _draw_barrier(r: Rect2) -> void:
	var leg := Color(0.35, 0.33, 0.30)
	var board := Color("d9705a")
	# 腿
	for s in [0.18, 0.72]:
		draw_rect(Rect2(r.position + Vector2(r.size.x * s, r.size.y * 0.52),
			Vector2(5, r.size.y * 0.48)), leg)
	# 板：上沿留出灯的位置
	var br := Rect2(r.position + Vector2(0, r.size.y * 0.16),
		Vector2(r.size.x, r.size.y * 0.62))
	_round_rect(br, board, 5.0)
	# 斜白条：三条平行四边形
	for i in 3:
		var x0: float = br.position.x + br.size.x * (0.06 + 0.30 * float(i))
		var bw: float = br.size.x * 0.15
		var pts := PackedVector2Array([
			Vector2(x0 + 6, br.position.y + 2),
			Vector2(x0 + bw + 6, br.position.y + 2),
			Vector2(x0 + bw, br.end.y - 2),
			Vector2(x0, br.end.y - 2),
		])
		draw_colored_polygon(pts, Color(0.96, 0.94, 0.87))
	# 顶上一盏灯：一亮一暗
	var on: bool = fmod(_t * 3.2 + r.position.y * 0.01, 1.0) < 0.5
	var lamp := Color("ffd45e") if on else Color(0.55, 0.45, 0.20)
	draw_circle(Vector2(r.position.x + r.size.x * 0.5, r.position.y + 5), 4.0, lamp)


## 迎面驶来的车：车头朝下（朝着玩家），有挡风玻璃、后视镜、两只亮着的大灯。
func _draw_oncoming(r: Rect2, d: Dictionary) -> void:
	var paint: Color = CAR_PAINT[clampi(int(d.get("tint", 0)), 0, CAR_PAINT.size() - 1)]
	var dark := paint.darkened(0.34)
	var shade := paint.darkened(0.52)
	var glass := Color(0.52, 0.66, 0.75, 0.95)
	var w := r.size.x
	var h := r.size.y

	# 大灯周围一圈光晕（先画，压在车身下面）。
	# 试过朝玩家的梯形光束，10% 的暖色叠在深色路面上就是一块灰补丁 —— 不划算，
	# 只在灯的位置点两团很小很淡的光，夜里的"亮"就出来了。
	for s in [0.24, 0.76]:
		var hp0 := Vector2(r.position.x + w * s, r.end.y - 13.0)
		draw_circle(hp0, 9.0, Color(1.0, 0.90, 0.60, 0.07))
		draw_circle(hp0, 5.5, Color(1.0, 0.93, 0.68, 0.13))

	# 轮胎：四个小方块，每侧只探出车身一点点（以前是整条横杠，像长了两只耳朵）
	for yy in [0.17, 0.70]:
		for s in [-1.0, 1.0]:
			var tw := 4.5
			var tx := r.position.x - 2.0 if s < 0.0 else r.end.x - tw + 2.0
			_round_rect(Rect2(Vector2(tx, r.position.y + h * yy), Vector2(tw, h * 0.17)),
				Color(0.15, 0.15, 0.17), 2.0)

	# 车身
	_round_rect(r, paint, 9.0)
	# 车顶（比车身稍窄、偏后）
	_round_rect(Rect2(r.position + Vector2(w * 0.14, h * 0.08),
		Vector2(w * 0.72, h * 0.50)), dark, 6.0)
	# 引擎盖：一条浅色高光 + 中间折线，别让车头是一整块平色
	draw_rect(Rect2(Vector2(r.position.x + w * 0.10, r.end.y - 30.0),
		Vector2(w * 0.80, 1.6)), paint.lightened(0.22))
	draw_line(Vector2(r.position.x + w * 0.5, r.position.y + h * 0.56),
		Vector2(r.position.x + w * 0.5, r.end.y - 12.0), shade, 1.0)
	# 前挡风玻璃：上窄下宽的梯形
	draw_colored_polygon(PackedVector2Array([
		Vector2(r.position.x + w * 0.22, r.position.y + h * 0.30),
		Vector2(r.position.x + w * 0.78, r.position.y + h * 0.30),
		Vector2(r.position.x + w * 0.86, r.position.y + h * 0.52),
		Vector2(r.position.x + w * 0.14, r.position.y + h * 0.52),
	]), glass)
	# 雨刷：两道细斜线
	for s in [0.30, 0.56]:
		draw_line(Vector2(r.position.x + w * s, r.position.y + h * 0.50),
			Vector2(r.position.x + w * (s + 0.14), r.position.y + h * 0.35),
			Color(0.25, 0.28, 0.30), 1.2)
	# 后窗
	draw_colored_polygon(PackedVector2Array([
		Vector2(r.position.x + w * 0.24, r.position.y + h * 0.11),
		Vector2(r.position.x + w * 0.76, r.position.y + h * 0.11),
		Vector2(r.position.x + w * 0.70, r.position.y + h * 0.21),
		Vector2(r.position.x + w * 0.30, r.position.y + h * 0.21),
	]), dark.darkened(0.12))
	# 后视镜
	for s in [-1.0, 1.0]:
		_round_rect(Rect2(Vector2(r.position.x + (w - 0.5 if s > 0.0 else -4.5),
			r.position.y + h * 0.33), Vector2(5, 5.5)), dark, 2.0)
	# 保险杠 + 进气格栅
	draw_rect(Rect2(Vector2(r.position.x + w * 0.05, r.end.y - 9), Vector2(w * 0.90, 7)),
		shade)
	for i in 3:
		draw_line(Vector2(r.position.x + w * 0.32, r.end.y - 7 - float(i) * 2.0),
			Vector2(r.position.x + w * 0.68, r.end.y - 7 - float(i) * 2.0),
			Color(0.22, 0.22, 0.23), 1.0)
	# 两只大灯
	for s in [0.24, 0.76]:
		var hp := Rect2(Vector2(r.position.x + w * s - 5.0, r.end.y - 17.0),
			Vector2(10, 8))
		_round_rect(hp, Color(1.0, 0.95, 0.74), 3.0)
		draw_rect(Rect2(hp.position + Vector2(2, 2), Vector2(6, 2)),
			Color(1.0, 1.0, 0.92))
	# 车顶反光：一道很淡的斜条，夜里看着有立体感
	draw_line(Vector2(r.position.x + w * 0.30, r.position.y + h * 0.16),
		Vector2(r.position.x + w * 0.52, r.position.y + h * 0.16),
		paint.lightened(0.16), 1.4)


## 锥桶：橙色梯形 + 一圈白带 + 黑底座。
func _draw_cone(r: Rect2) -> void:
	var w := r.size.x
	var h := r.size.y
	draw_rect(Rect2(Vector2(r.position.x, r.end.y - 5.0), Vector2(w, 5.0)),
		Color(0.20, 0.20, 0.21))
	var tip := Vector2(r.position.x + w * 0.5, r.position.y)
	var bl := Vector2(r.position.x + w * 0.10, r.end.y - 5.0)
	var br := Vector2(r.position.x + w * 0.90, r.end.y - 5.0)
	draw_colored_polygon(PackedVector2Array([tip, br, bl]), Color("e08a3c"))
	# 白带：在锥体上裁一条，用窄一点的梯形叠上去
	var a := Vector2(r.position.x + w * 0.28, r.position.y + h * 0.34)
	var b := Vector2(r.position.x + w * 0.72, r.position.y + h * 0.34)
	var c := Vector2(r.position.x + w * 0.80, r.position.y + h * 0.52)
	var dd := Vector2(r.position.x + w * 0.20, r.position.y + h * 0.52)
	draw_colored_polygon(PackedVector2Array([a, b, c, dd]), Color(0.95, 0.93, 0.85))


## 玩家的邮车：绿车身 + 浅色车顶 + 车尾一只邮包（上面压着一个信封）
func _draw_mail_car(cr: Rect2) -> void:
	var body := Color("6f8f6a")
	_round_rect(Rect2(cr.position + Vector2(1, 2), Vector2(CAR_W + 2, CAR_H)),
		Color(0.10, 0.12, 0.10, 0.35), 9.0)
	# 轮胎就不画了：俯视这么小的车，露出来的那两小截只会像车身侧面的两个黑疙瘩
	_round_rect(cr, body, 8.0)
	# 车头（朝上）的一圈浅色引擎盖
	_round_rect(Rect2(cr.position + Vector2(5, 3), Vector2(CAR_W - 10, 14)),
		Color(0.53, 0.64, 0.51), 5.0)
	# 前挡风：在引擎盖下面，上窄下宽
	draw_colored_polygon(PackedVector2Array([
		Vector2(cr.position.x + 9, cr.position.y + 18),
		Vector2(cr.position.x + CAR_W - 9, cr.position.y + 18),
		Vector2(cr.position.x + CAR_W - 6, cr.position.y + 28),
		Vector2(cr.position.x + 6, cr.position.y + 28),
	]), Color(0.58, 0.70, 0.72, 0.92))
	# 车尾的邮包 + 信封
	var box := Rect2(cr.position + Vector2(6, CAR_H - 20), Vector2(CAR_W - 12, 13))
	_round_rect(box, Color(0.30, 0.36, 0.30), 4.0)
	var env := Rect2(box.position + Vector2(box.size.x * 0.22, 3.0),
		Vector2(box.size.x * 0.56, 7.0))
	_round_rect(env, Color(0.94, 0.92, 0.84), 1.5)
	draw_line(Vector2(env.position.x + 1, env.position.y + 1),
		Vector2(env.get_center().x, env.end.y - 1.5), Color(0.45, 0.42, 0.34), 0.8)
	draw_line(Vector2(env.end.x - 1, env.position.y + 1),
		Vector2(env.get_center().x, env.end.y - 1.5), Color(0.45, 0.42, 0.34), 0.8)
	# 车头一条细光灯带 —— 以前是左右两只圆灯摆在车头正中，俯瞰下去活像一对眼睛
	var bar := Rect2(Vector2(cr.position.x + CAR_W * 0.20, cr.position.y + 5.0),
		Vector2(CAR_W * 0.60, 3.2))
	_round_rect(bar, Color(0.97, 0.89, 0.58), 1.6)
	draw_rect(Rect2(bar.position + Vector2(bar.size.x * 0.14, 0.9),
		Vector2(bar.size.x * 0.72, 1.2)), Color(1.0, 1.0, 0.92))
