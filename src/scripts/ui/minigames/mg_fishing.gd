# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends "res://scripts/ui/minigames/mini_game.gd"

## 捕鱼小屋 · 钓鱼
##
## 一池水分三层：**上层浅、鱼慢、分少；下层深、鱼快、分多**。
## 越往下越难钩 —— 想要大分就得往深处赌。
##
## 钩子不再自己上下摆：
##   1. 平时悬在水面正中（轻轻晃）；
##   2. 玩家在水里点一个位置，钩子以恒定速度**沿直线**走过去；
##   3. 到了就原路返回；
##   4. 来回这一路上碰到谁就钩谁 —— 一条直线能串好几条鱼。
##
## 点一次花 1 步，一局 26 竿。

const WATER := Color(0.62, 0.76, 0.78)
const WATER_DEEP := Color(0.34, 0.52, 0.62)
const HOOK_SPEED := 330.0        # 钩子移动速度（像素/秒），去和回一样快
const HOOK_R := 9.0

var _hook_from := Vector2.ZERO
var _hook_pos := Vector2.ZERO
var _cast_dir := Vector2.DOWN
var _cast_len := 0.0
var _cast_travel := 0.0
## 0 = 待命，1 = 出去，2 = 回来
var _cast_state := 0
var _cast_gain := 0              # 这一竿钩上来的分（回程结束时报给玩家）
var _t := 0.0
var _fish: Array = []
var _caught := 0
var _pops: Array = []            # 钓上来时飘起来的 "+12"
var _rng := RandomNumberGenerator.new()

## 三层：从上到下。speed 越大越难钩，分数也越高。
const LAYERS := [
	{"y0": 0.09, "y1": 0.33, "kind": 0, "speed": 44.0},
	{"y0": 0.41, "y1": 0.65, "kind": 1, "speed": 96.0},
	{"y0": 0.73, "y1": 0.94, "kind": 2, "speed": 158.0},
]


func game_title() -> String:
	return "捕鱼小屋 · 钓鱼"


func game_win_score() -> int:
	return 140


func game_budget() -> int:
	return 26


func game_rule() -> String:
	return "点水里一个位置 · 钩子直线去、原路回 · 路上碰到几条钓几条 · 越深越快、分越多"


func score_name() -> String:
	return "鱼获"


func _new_game() -> void:
	super()
	_rng.randomize()
	_t = 0.0
	_caught = 0
	_pops = []
	_fish = []
	_hook_from = Vector2(BOARD.position.x + BOARD.size.x * 0.5, BOARD.position.y + 30.0)
	_hook_pos = _hook_from
	_cast_state = 0
	_cast_travel = 0.0
	for i in 5:
		# 开局就放进水里，别让人对着一池空水等鱼游过来
		var ff := _spawn(-1)
		ff["x"] = BOARD.position.x + 150.0 + float(i) * 62.0
		_fish.append(ff)
	_status_lbl.text = "点水里一个位置 —— 钩子会直线过去，把路上的鱼都钩回来"
	queue_redraw()


## 一条新鱼：`lane` 给 -1 就随机挑一层
func _spawn(lane: int) -> Dictionary:
	var li: int = _rng.randi_range(0, LAYERS.size() - 1) if lane < 0 else lane
	var L: Dictionary = LAYERS[li]
	var y0: float = BOARD.position.y + BOARD.size.y * float(L["y0"])
	var y1: float = BOARD.position.y + BOARD.size.y * float(L["y1"])
	return {
		# 从右岸外面一点点下水，进水面后才开始画（见 _draw 的裁剪）
		"x": BOARD.end.x + 12.0 + _rng.randf_range(0.0, 90.0),
		"y": _rng.randf_range(y0, y1),
		"kind": int(L["kind"]),
		"speed": float(L["speed"]),
		"wobble": _rng.randf_range(0.0, TAU),
	}


func _fish_score(kind: int) -> int:
	return [6, 12, 22][kind]


func _fish_size(kind: int) -> Vector2:
	return [Vector2(24, 14), Vector2(32, 18), Vector2(42, 24)][kind]


func _fish_color(kind: int) -> Color:
	return [Color(0.72, 0.80, 0.62), Color(0.88, 0.66, 0.36), Color(0.44, 0.58, 0.70)][kind]


func _fish_name(kind: int) -> String:
	return ["小鲫鱼", "草鱼", "大青鱼"][kind]


func _process(delta: float) -> void:
	if over:
		return
	_t += delta
	# 待命时钩子在水面轻轻晃
	if _cast_state == 0:
		_hook_pos = _hook_from + Vector2(0, sin(_t * 2.2) * 3.5)

	# 鱼往左游（头和游的方向一致：眼睛在左边，尾巴在右边）
	for f in _fish:
		var d: Dictionary = f
		d["x"] = float(d["x"]) - float(d["speed"]) * delta
		if float(d["x"]) < BOARD.position.x - 26.0:
			var fresh := _spawn(-1)
			for k in fresh:
				d[k] = fresh[k]

	# 钩子沿直线走 / 回，路上顺便把碰到的鱼钩上来
	if _cast_state != 0:
		var step: float = HOOK_SPEED * delta
		_cast_travel += step
		if _cast_state == 1:
			_hook_pos += _cast_dir * step
			if _cast_travel >= _cast_len:
				_hook_pos = _hook_from + _cast_dir * _cast_len
				_cast_state = 2
		else:
			_hook_pos -= _cast_dir * step
			if _cast_travel >= _cast_len * 2.0:
				_hook_pos = _hook_from
				_cast_state = 0
				_cast_travel = 0.0
				if _cast_gain <= 0:
					_status_lbl.text = "空竿 —— 这一趟什么都没碰到"
				else:
					_status_lbl.text = "这一竿 +%d　共钓上 %d 条" % [_cast_gain, _caught]
				_cast_gain = 0
		_hook_catch()

	# 飘起来的分数
	for p in _pops:
		var pd: Dictionary = p
		pd["t"] = float(pd["t"]) + delta
	queue_redraw()


## 钩子此刻碰到的鱼全部上钩（一条直线可以串好几条）
func _hook_catch() -> void:
	for i in _fish.size():
		var f: Dictionary = _fish[i]
		var sz := _fish_size(int(f["kind"]))
		var dx: float = absf(float(f["x"]) - _hook_pos.x)
		var dy: float = absf(float(f["y"]) - _hook_pos.y)
		if dx > sz.x * 0.62 + HOOK_R * 0.5:
			continue
		if dy > sz.y * 0.85 + HOOK_R * 0.5:
			continue
		var kind := int(f["kind"])
		var pts := _fish_score(kind)
		_add(pts)
		_cast_gain += pts
		_caught += 1
		_pops.append({"t": 0.0, "x": float(f["x"]), "y": float(f["y"]),
			"txt": "+%d" % pts})
		_status_lbl.text = "钩上一条%s · +%d　共 %d 条" % [_fish_name(kind), pts, _caught]
		var fresh := _spawn(-1)
		for k in fresh:
			f[k] = fresh[k]


## 点水里一个位置：花一竿，钩子以恒定速度沿直线过去，到点再原路回来
func _cast_to(target: Vector2) -> void:
	if over or _cast_state != 0:
		return
	# 目标点夹在水面里，别让钩子跑到卡片外面去
	var tx: float = clampf(target.x, BOARD.position.x + 14.0, BOARD.end.x - 14.0)
	var ty: float = clampf(target.y, _hook_from.y + 26.0, BOARD.end.y - 14.0)
	var p := Vector2(tx, ty)
	var v := p - _hook_from
	if v.length() < 12.0:
		return
	if not _spend(1):
		queue_redraw()
		return
	_cast_dir = v.normalized()
	_cast_len = v.length()
	_cast_travel = 0.0
	_cast_gain = 0
	_cast_state = 1
	_hook_pos = _hook_from
	_status_lbl.text = "钩子出去了 —— 路上碰到什么就钩什么"
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if BOARD.has_point(event.position):
			_cast_to(event.position)
	elif event is InputEventScreenTouch and event.pressed:
		if BOARD.has_point(event.position):
			_cast_to(event.position)


func _draw() -> void:
	# 水：上浅下深，横着一层层的波
	_round_rect(BOARD, WATER, 10.0)
	for i in 8:
		var k := float(i) / 7.0
		var yy := BOARD.position.y + BOARD.size.y * k
		var hh := BOARD.size.y / 7.0
		draw_rect(Rect2(BOARD.position.x, yy, BOARD.size.x, hh),
			Color(WATER_DEEP.r, WATER_DEEP.g, WATER_DEEP.b, 0.07 + k * k * 0.42))
	# 三层之间的分界：让人看得出"越往下越深"
	for i in 2:
		var ly := BOARD.position.y + BOARD.size.y * float(LAYERS[i]["y1"])
		draw_line(Vector2(BOARD.position.x + 12, ly), Vector2(BOARD.end.x - 12, ly),
			Color(1, 1, 1, 0.22), 1.2)
	for i in 4:
		var yy2 := BOARD.position.y + 52.0 + float(i) * 92.0
		draw_line(Vector2(BOARD.position.x + 16, yy2),
			Vector2(BOARD.end.x - 16, yy2),
			Color(1, 1, 1, 0.13), 1.4)
	draw_rect(BOARD, LINE, false, 1.0)

	# 左边一列小字：告诉玩家哪层慢、哪层快
	for i in LAYERS.size():
		var L: Dictionary = LAYERS[i]
		var cy: float = BOARD.position.y + BOARD.size.y * (float(L["y0"]) + float(L["y1"])) * 0.5
		_text(Vector2(BOARD.position.x + 8, cy + 4.0),
			["慢", "中", "快"][i], 12, Color(1, 1, 1, 0.78))

	# 鱼：一团身子 + 一片尾鳍。鱼往左游，所以眼睛在左、尾巴在右
	var left := BOARD.position.x + 6.0
	var right := BOARD.end.x - 6.0
	for f in _fish:
		var ff: Dictionary = f
		var kind := int(ff["kind"])
		var sz := _fish_size(kind)
		var p := Vector2(float(ff["x"]) + sin(_t * 2.4 + float(ff["wobble"])) * 4.0,
			float(ff["y"]))
		# 靠岸渐隐：鱼的任何一半都不会画到水面外面去
		var alpha: float = clampf(minf(p.x - left, right - p.x) / (sz.x * 0.95),
			0.0, 1.0)
		if alpha <= 0.02:
			continue
		var col := _fish_color(kind)
		col.a = alpha
		draw_set_transform(p, 0.0, Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([
			Vector2(sz.x * 0.48, 0), Vector2(sz.x * 0.98, -sz.y * 0.55),
			Vector2(sz.x * 0.98, sz.y * 0.55)]), col.darkened(0.10))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 身子（椭圆用缩放画圆）
		draw_set_transform(p, 0.0, Vector2(sz.x * 0.5, sz.y * 0.5))
		draw_circle(Vector2.ZERO, 1.0, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 眼睛
		draw_circle(p + Vector2(-sz.x * 0.27, -sz.y * 0.16), 2.2,
			Color(INK.r, INK.g, INK.b, alpha))

	# 钓线：从水面正中的浮标拉到钩子（它走的就是这条直线）
	if _hook_pos.distance_to(_hook_from) > 1.0:
		draw_line(_hook_from, _hook_pos, Color(0.99, 0.97, 0.90, 0.9), 1.6)
	# 浮标：水面正中的那颗红白小球 —— 待命时它就在这儿等，像个真的竿梢
	draw_circle(_hook_from, 6.0, Color(0.99, 0.98, 0.94))
	draw_circle(_hook_from - Vector2(0, 1.6), 4.2, Color(0.82, 0.34, 0.30))
	draw_arc(_hook_from, 6.0, 0, TAU, 14, Color(0.62, 0.56, 0.46, 0.9), 1.2)
	# 钩子：一段弯钩 + 一颗红豆当饵
	draw_arc(_hook_pos, HOOK_R, PI * 0.15, PI * 1.05, 12,
		Color(0.32, 0.30, 0.26), 2.4)
	draw_circle(_hook_pos + Vector2(7.0, 2.0), 4.0, Color(0.80, 0.36, 0.32))
	# 待命时在浮标外面套一圈呼吸的提示，告诉玩家"现在可以点了"
	if _cast_state == 0:
		draw_arc(_hook_from, 11.0 + sin(_t * 3.0) * 2.6, 0, TAU, 20,
			Color(1, 1, 1, 0.42), 1.6)

	# 钓上来时飘起来的 +N
	for p2 in _pops:
		var pd: Dictionary = p2
		var pv: float = float(pd["t"])
		if pv > 0.9:
			continue
		var a: float = clampf(1.0 - pv / 0.9, 0.0, 1.0)
		draw_string(_font(), Vector2(float(pd["x"]) - 12.0, float(pd["y"]) - 14.0 - pv * 26.0),
			str(pd["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color(GOLD.r, GOLD.g, GOLD.b, a))
