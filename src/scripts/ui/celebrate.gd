# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Control

## 庆祝页面上那阵彩纸屑。
##
## 不用粒子系统：纸屑是一张张**小方片**，从顶上飘下来、边落边翻。
## 自己算位置的好处是——快门在哪一刻都拍得下来（出图验收要能定格），
## 而且颜色能直接取镇上那套"纸和颜料"的配色，不会飘出一把塑料糖纸。

const COLS := [
	Color("e8637a"), Color("f2b23f"), Color("8fc6a0"), Color("6fa8d6"),
	Color("b57ad6"), Color("ef8a3c"), Color("f0d24e"), Color("d94f5c"),
]

var _t := 0.0
var _bits: Array = []
var _burst := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	_reset()


## 每次弹庆祝页面重新撒一遍
func restart() -> void:
	_t = 0.0
	_burst = 0.0
	_reset()


func _reset() -> void:
	_bits.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205
	for i in 130:
		_bits.append({
			"x": rng.randf_range(-0.05, 1.05),
			"y": rng.randf_range(-1.15, -0.05),
			"vx": rng.randf_range(-0.055, 0.055),
			"vy": rng.randf_range(0.20, 0.46),
			"w": rng.randf_range(4.0, 8.5),
			"h": rng.randf_range(3.0, 6.0),
			"spin": rng.randf_range(-7.0, 7.0),
			"ph": rng.randf_range(0.0, TAU),
			"c": COLS[rng.randi_range(0, COLS.size() - 1)],
		})


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var sz := size
	if sz.x < 4.0 or sz.y < 4.0:
		return
	for b in _bits:
		var d: Dictionary = b
		var y: float = float(d["y"]) + float(d["vy"]) * _t + 0.055 * _t * _t
		# 落到下面就从顶上再来一次（页面开着的时候一直在飘）
		var span: float = 1.30
		y = fposmod(y + 1.15, span) - 0.15
		var x: float = float(d["x"]) + float(d["vx"]) * _t \
			+ sin(_t * 2.1 + float(d["ph"])) * 0.012
		var px: float = x * sz.x
		var py: float = y * sz.y
		if px < -20.0 or px > sz.x + 20.0:
			continue
		var w: float = float(d["w"])
		var h: float = float(d["h"]) * absf(cos(_t * float(d["spin"]) + float(d["ph"])))
		h = maxf(1.0, h)
		var col: Color = d["c"]
		# 翻到侧面的时候颜色压暗一点，看着像真的在翻
		var shade: float = 0.72 + 0.28 * absf(cos(_t * float(d["spin"]) + float(d["ph"])))
		draw_rect(Rect2(Vector2(px - w * 0.5, py - h * 0.5), Vector2(w, h)),
			Color(col.r * shade, col.g * shade, col.b * shade, 0.92))
