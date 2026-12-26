# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends MeshInstance3D

## 飘在半空的东西（气球奶牛）：原地轻轻起伏，看着像被气球拽着。
##
## 起伏只改 y，不改 x/z —— 所以它永远停在玩家放下的那一格上方，
## 重建场景（写完一条心事）时也不会忽然飘到隔壁人家屋顶上去。

var base_y := 0.0
var amp := 0.048
var speed := 0.85
var _t := 0.0
var _anchored := false


func _ready() -> void:
	_anchor()
	# 脚本是进树之后才挂上去的，引擎不会替我们打开 _process
	set_process(true)


func _anchor() -> void:
	base_y = position.y
	# 相位按位置错开：两头顶牛不会整齐地一起上下
	_t = float(int(position.x * 7.0 + position.z * 13.0)) * 0.7
	_anchored = true


func _process(delta: float) -> void:
	# 万一 _ready 没来得及跑（脚本挂得比进树还晚），
	# 就在第一帧、还没改过 y 的时候把"家"记住 —— 不能让牛掉到地上
	if not _anchored:
		_anchor()
	_t += delta * speed
	position.y = base_y + sin(_t) * amp
