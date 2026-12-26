# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends MeshInstance3D

## 蘑菇小屋：点一下，其中一间就在自己脚下那圈九宫格里跑一整圈，再回到原位。
##
## 三条讲究：
##   1. **有始有终** —— 不是"闪到圈上去跑一圈再闪回来"。起步用 12% 的时间
##      从原地滑到圈上，收尾用 12% 的时间滑回原地，两头都是连续的。
##   2. 跑的是圆角方，不是正圆 —— 九宫格是方的，跑成圆就出圈了。
##   3. **不穿模**：路径由 main 按"这一格有没有房子 / 有没有高大的装饰"算好递进来，
##      路过谁家门口就贴着谁家墙根收一收（见 main 的 `_decor_lap_path`），
##      所以它跑起来是"挤着缝过去"，不会一头扎进隔壁的面包房。
##      小草、小花、灌木、花园、彩蛋不算挡路 —— 从它们身上跑过去没关系。
##
## 跑的时候一跳一跳的，四步一圈；朝着的方向始终是切线方向（门朝前）。

const CELL := 1.15
const LAP_SECS := 4.6
## 起步 / 收尾各占多少进度
const RAMP := 0.12
## 小屋自己的"半身宽"：算安全距离时按这个半径绕开障碍
const BODY_R := 0.34

var _home := Vector3.ZERO
var _t := -1.0          # < 0 = 没在跑
var _pts := PackedVector3Array()
var _acc := PackedFloat32Array()
var _total := 0.0
var _secs := LAP_SECS


func _ready() -> void:
	_home = position
	# 脚本是**进树之后**才挂上去的（见 Decor.build），引擎不会替我们打开 _process
	set_process(true)


## 开始跑。已经在跑就忽略 —— 连着点不会叠出一串影子。
func run_lap() -> void:
	run_path(PackedVector3Array(), LAP_SECS)


## 按一条闭合路径跑一圈。points 为空 = 退回默认的九宫格圆角方。
func run_path(points: PackedVector3Array, secs: float = LAP_SECS) -> void:
	if _t >= 0.0:
		return
	set_process(true)
	_home = position
	_pts = points
	_secs = maxf(1.2, secs)
	_build_lut()
	_t = 0.0


## 把折线整理成"从离家最近的那一点起跑"的闭环，并预先累加长度。
## 起点选最近的那一点，起步的滑出距离才短 —— 否则它会横穿自己家的墙。
func _build_lut() -> void:
	_acc = PackedFloat32Array()
	_total = 0.0
	if _pts.size() < 3:
		return
	var best := 0
	var best_d := INF
	for i in _pts.size():
		var d: float = _pts[i].distance_squared_to(_home)
		if d < best_d:
			best_d = d
			best = i
	var ring := PackedVector3Array()
	for i in _pts.size():
		ring.append(_pts[(best + i) % _pts.size()])
	_pts = ring
	for i in _pts.size():
		_acc.append(_total)
		_total += _pts[i].distance_to(_pts[(i + 1) % _pts.size()])


func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	var k: float = clampf(_t / _secs, 0.0, 1.0)
	# 从"原地"滑上圈、跑完再滑回来
	var ramp: float = smoothstep(0.0, RAMP, k) * (1.0 - smoothstep(1.0 - RAMP, 1.0, k))
	var target: Vector3 = _home
	if _pts.size() >= 3 and _total > 0.001:
		var along: float = k * _total
		var i := 0
		while i < _acc.size() - 1 and _acc[i + 1] <= along:
			i += 1
		var seg: float = _acc[(i + 1) % _acc.size()]
		if seg <= _acc[i]:
			seg += _total
		var f: float = clampf((along - _acc[i]) / maxf(seg - _acc[i], 0.0001), 0.0, 1.0)
		var a: Vector3 = _pts[i]
		var b: Vector3 = _pts[(i + 1) % _pts.size()]
		target = a.lerp(b, f)
		# 朝着跑的方向（模型的门朝 -Z）
		var d := b - a
		if ramp > 0.32 and Vector2(d.x, d.z).length() > 0.0001:
			rotation.y = atan2(-d.x, -d.z)
	else:
		# 没有路径（老调用 / 点太少）：退回圆角方
		var a2: float = k * TAU
		var p: Vector2 = _square(a2) * CELL
		target = _home + Vector3(p.x, 0.0, p.y)
		var d2: Vector2 = _square(a2 + 0.05) - _square(a2)
		if ramp > 0.32 and d2.length() > 0.0001:
			rotation.y = atan2(-d2.x, -d2.y)

	position = _home.lerp(target, ramp)
	# 蹦着跑：一圈四步，两边慢中间快
	position.y = _home.y + absf(sin(k * TAU * 2.0)) * 0.045 * sin(k * PI)
	if k >= 1.0:
		position = _home
		rotation.y = 0.0
		_t = -1.0


## 单位圆角方：|x|^4 + |y|^4 = 1。比正圆更贴九宫格的形状。
func _square(a: float) -> Vector2:
	var c := cos(a)
	var s := sin(a)
	var dd: float = pow(pow(absf(c), 4.0) + pow(absf(s), 4.0), 0.25)
	return Vector2(c, s) / maxf(dd, 0.0001)
