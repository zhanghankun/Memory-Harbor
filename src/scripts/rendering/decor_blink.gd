# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends MeshInstance3D

## 让一片加色光晕一闪一闪（UFO 顶上那盏）。
##
## 挂在光晕节点上，不碰模型：模型是一次烘焙好的网格，改不了亮度。
## 关键是用**自己的**一份材质 —— GhibliStyle.billboard_glow_material()
## 是全镇共用的那一份，夜空亮度也在改它，跟着一起改会把路灯、窗灯全带闪。

var period := 1.0
var phase := 0.0
var base_alpha := 0.62

var _t := 0.0
var _mat: StandardMaterial3D


func _ready() -> void:
	_t = phase
	var m := material_override
	if m is StandardMaterial3D:
		_mat = (m as StandardMaterial3D).duplicate()
		_mat.albedo_color = Color(1, 1, 1, base_alpha)
		material_override = _mat


func _process(delta: float) -> void:
	if _mat == null:
		return
	_t += delta
	# 不是平滑的正弦：亮得快、暗得慢，读起来才像"在闪"
	var s := 0.5 + 0.5 * sin(_t * TAU / maxf(period, 0.05))
	var k := 0.22 + 0.78 * pow(s, 1.6)
	_mat.albedo_color = Color(1, 1, 1, base_alpha * k)
