# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Control

## 新手四步左边那颗小圆牌：做完 → 绿底白勾；没做 → 一个空心圈。
##
## 为什么不用 Label 拼：中文按钮字体在 16px 上把"✓"画得又细又小，
## 套一层圆角 StyleBox 又会被 Label 的最小尺寸撑成椭圆。直接画最稳。

var done := false
var tint := Color(0.42, 0.57, 0.38)
var ring := Color(0.80, 0.76, 0.68)


func _ready() -> void:
	custom_minimum_size = Vector2(16, 16)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_done(v: bool) -> void:
	if done == v:
		return
	done = v
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 0.6
	if r <= 0.5:
		return
	if not done:
		draw_arc(c, r, 0.0, TAU, 28, ring, 1.0, true)
		return
	draw_circle(c, r, tint)
	var pts := PackedVector2Array([
		c + Vector2(-r * 0.46, r * 0.02),
		c + Vector2(-r * 0.12, r * 0.38),
		c + Vector2(r * 0.50, -r * 0.34),
	])
	draw_polyline(pts, Color(1, 1, 1, 0.96), 1.8, true)
