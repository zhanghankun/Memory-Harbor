# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Control

## 一条手绘感的小进度条（水质 / 农田）。
##
## 不用 ProgressBar 是因为默认样式是圆的、蓝的、带边框的，
## 和这张暖白纸面完全不搭；这里两三条 StyleBoxFlat 就够：
## 一条浅色底槽 + 一条按比例截断的彩色带，圆头收边。

var value := 0.0                       # 0..1
## 往上抬一点点。和文字并排时，字的视觉中心比行框中心高一点，
## 不抬的话这条会看着像数字的下划线。
var lift := 0.0
var tint := Color(0.50, 0.68, 0.58)
var track := Color(0.878, 0.855, 0.792)

var _sb_track: StyleBoxFlat
var _sb_fill: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(74, 9)
	_sb_track = StyleBoxFlat.new()
	_sb_track.bg_color = track
	_sb_fill = StyleBoxFlat.new()
	_sb_fill.bg_color = tint


func set_value(v: float, c: Color = Color(0, 0, 0, 0)) -> void:
	value = clampf(v, 0.0, 1.0)
	if c.a > 0.0:
		tint = c
	queue_redraw()


func _draw() -> void:
	var h := size.y
	var r := int(round(h * 0.5))
	_sb_track.bg_color = track
	_sb_track.set_corner_radius_all(r)
	var at := Vector2(0.0, -lift)
	draw_style_box(_sb_track, Rect2(at, size))
	if value <= 0.002:
		return
	_sb_fill.bg_color = tint
	_sb_fill.set_corner_radius_all(r)
	# 至少留一个圆头的宽度，不然 5% 会画成一个尖角
	var w: float = clampf(size.x * value, h, size.x)
	draw_style_box(_sb_fill, Rect2(at, Vector2(w, h)))
