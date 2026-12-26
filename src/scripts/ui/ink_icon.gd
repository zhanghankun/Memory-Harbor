# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Control

## 简笔画图标。
##
## 这个项目一张贴图都没有，图标也照样现画：`_draw()` 里用折线、圆弧、
## 填充多边形拼出"手绘小图标"的形状。比导入 PNG 更省事，也能跟着主题改色。
##
## 用法（main.gd 里）：
##     const InkIcon := preload("res://scripts/ui/ink_icon.gd")
##     var ic := InkIcon.new()
##     ic.set_icon("plant", INK)

var kind := "speech"
var tint := Color(0.28, 0.24, 0.19)
var weight := 2.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(24, 24)


func set_icon(k: String, c: Color = Color(0.28, 0.24, 0.19), w: float = 2.0) -> void:
	kind = k
	tint = c
	weight = w
	queue_redraw()


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	var o := Vector2(size.x * 0.5, size.y * 0.5)
	match kind:
		"drop":
			_drop(o, s)
		"sprout":
			_sprout(o, s)
		"plant":
			_plant(o, s)
		"speech":
			_speech(o, s)
		"book":
			_book(o, s)
		"game":
			_blocks(o, s)
		"star":
			_star(o, s)
		_:
			draw_circle(o, s * 0.28, tint)


# --------------------------------------------------------------------------
# 形状
# --------------------------------------------------------------------------

## 水滴：代表水质
func _drop(o: Vector2, s: float) -> void:
	var pts := PackedVector2Array([
		o + Vector2(0.00, -0.44) * s,
		o + Vector2(0.17, -0.10) * s,
		o + Vector2(0.27, 0.12) * s,
		o + Vector2(0.21, 0.33) * s,
		o + Vector2(0.00, 0.43) * s,
		o + Vector2(-0.21, 0.33) * s,
		o + Vector2(-0.27, 0.12) * s,
		o + Vector2(-0.17, -0.10) * s,
	])
	draw_colored_polygon(pts, tint)
	# 一点高光，读起来才像水而不是墨点
	draw_circle(o + Vector2(-0.08, 0.20) * s, 0.045 * s, Color(1, 1, 1, 0.55))


## 一株苗：代表农田
func _sprout(o: Vector2, s: float) -> void:
	draw_line(o + Vector2(0.0, 0.42) * s, o + Vector2(0.0, -0.04) * s, tint, weight * 0.9)
	draw_colored_polygon(PackedVector2Array([
		o + Vector2(-0.02, 0.10) * s,
		o + Vector2(-0.32, 0.02) * s,
		o + Vector2(-0.14, -0.26) * s,
		o + Vector2(-0.01, -0.08) * s,
	]), tint)
	draw_colored_polygon(PackedVector2Array([
		o + Vector2(0.02, 0.16) * s,
		o + Vector2(0.32, 0.08) * s,
		o + Vector2(0.15, -0.19) * s,
		o + Vector2(0.02, 0.00) * s,
	]), tint)
	draw_line(o + Vector2(-0.34, 0.42) * s, o + Vector2(0.34, 0.42) * s, tint, weight * 0.8)


## 一个张嘴说话的小人：代表社区。
## 缩小到 24px 时，"两只眼 + 一张嘴"会糊成一团，所以只留嘴，靠轮廓说话。
func _speech(o: Vector2, s: float) -> void:
	# 22px 见方的地方画"小人说话"，只能靠三笔：肩、头、嘴。
	# 两版踩过的坑：
	#   1. "一个圆头 + 右侧两道声波"，缩小后声波变成两个尖括号，
	#      整个图标读作"㊀≫"这样一个生僻符号；
	#   2. 肩弧的半径比头还大、圆心又抬得高，弧顶直接盖住整个头，
	#      读作一口钟。所以肩弧顶必须落在头的下沿**之下**。
	# 肩：上半圆（PI→TAU），圆心压到 0.42，弧顶 0.12 才刚好托住头
	draw_arc(o + Vector2(0.0, 0.42) * s, 0.30 * s, PI, TAU, 20, tint, weight * 1.05)
	# 脖子：把头和肩连起来，留空会看成"球浮在碗上"
	draw_line(o + Vector2(0.0, 0.04) * s, o + Vector2(0.0, 0.24) * s, tint, weight * 1.0)
	# 头
	draw_arc(o + Vector2(0.0, -0.12) * s, 0.20 * s, 0.0, TAU, 24, tint, weight * 1.05)
	# 张开的嘴：实心小椭圆。画成一条线就只是"一张脸"，读不出"在说话"
	draw_colored_polygon(_ell(o + Vector2(0.0, -0.10) * s, 0.050 * s, 0.064 * s, 0.0), tint)


## 一盆绿植：代表装饰。花盆是它的辨识点，叶子一定要和盆沿留出空隙。
func _plant(o: Vector2, s: float) -> void:
	# 花盆：上宽下窄的梯形
	draw_colored_polygon(PackedVector2Array([
		o + Vector2(-0.27, 0.20) * s,
		o + Vector2(0.27, 0.20) * s,
		o + Vector2(0.19, 0.46) * s,
		o + Vector2(-0.19, 0.46) * s,
	]), tint)
	# 盆沿
	draw_line(o + Vector2(-0.30, 0.18) * s, o + Vector2(0.30, 0.18) * s, tint, weight * 0.9)
	# 茎
	draw_line(o + Vector2(0.0, 0.17) * s, o + Vector2(0.0, -0.06) * s, tint, weight * 0.85)
	# 三片叶：椭圆形，和盆沿之间留白
	draw_colored_polygon(_ell(o + Vector2(-0.16, -0.24) * s, 0.085 * s, 0.150 * s, -0.75), tint)
	draw_colored_polygon(_ell(o + Vector2(0.16, -0.24) * s, 0.085 * s, 0.150 * s, 0.75), tint)
	draw_colored_polygon(_ell(o + Vector2(0.0, -0.36) * s, 0.078 * s, 0.140 * s, 0.0), tint)


## 一本摊开的笔记本：代表"笔记时间线"。
## 两页 + 中缝 + 三条横线，缩到 24px 也读得出是"本子"而不是方块。
func _book(o: Vector2, s: float) -> void:
	# 两页：左边略低，像一本摊在桌上的本子
	var l := PackedVector2Array([
		o + Vector2(-0.40, -0.28) * s,
		o + Vector2(-0.02, -0.20) * s,
		o + Vector2(-0.02, 0.34) * s,
		o + Vector2(-0.40, 0.26) * s,
	])
	var r := PackedVector2Array([
		o + Vector2(0.02, -0.20) * s,
		o + Vector2(0.40, -0.28) * s,
		o + Vector2(0.40, 0.26) * s,
		o + Vector2(0.02, 0.34) * s,
	])
	draw_colored_polygon(l, tint)
	draw_colored_polygon(r, tint)
	# 中缝压一道纸色的暗线，两页才不会糊成一块
	draw_line(o + Vector2(0.0, -0.21) * s, o + Vector2(0.0, 0.33) * s,
		Color(1, 1, 1, 0.55), weight * 0.9)
	# 两页上的字迹
	for k in 3:
		var y := (-0.10 + float(k) * 0.13) * s
		draw_line(o + Vector2(-0.31, y) * s, o + Vector2(-0.08, y + 0.012 * s) * s,
			Color(1, 1, 1, 0.62), weight * 0.75)
		draw_line(o + Vector2(0.08, y + 0.012 * s) * s, o + Vector2(0.31, y) * s,
			Color(1, 1, 1, 0.62), weight * 0.75)


# --------------------------------------------------------------------------
# 工具
# --------------------------------------------------------------------------
func _ell(c: Vector2, rx: float, ry: float, ang: float, n: int = 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(ang))
	return pts


## 四块小方块摆成一个 S —— "小游戏"的通用记号（俄罗斯方块那一眼）
func _blocks(o: Vector2, s: float) -> void:
	var u: float = s * 0.19
	var gap: float = s * 0.035
	var cells := [
		Vector2(-1, -1), Vector2(0, -1),
		Vector2(0, 0), Vector2(1, 0),
	]
	for c in cells:
		var p: Vector2 = o + (c as Vector2) * (u + gap) - Vector2(u, u) * 0.5
		var r := Rect2(p, Vector2(u, u))
		draw_rect(r, tint, false, weight * 0.9)


## 五角星：成就
func _star(o: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a: float = -PI * 0.5 + TAU * float(i) / 10.0
		var rr: float = s * (0.44 if i % 2 == 0 else 0.19)
		pts.append(o + Vector2(cos(a), sin(a)) * rr)
	pts.append(pts[0])
	draw_polyline(pts, tint, weight, true)
