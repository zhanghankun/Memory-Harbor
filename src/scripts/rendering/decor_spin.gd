# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends MeshInstance3D

## 会转的装饰部件：风车叶片、摩天轮。
## 挂在一个空节点上自转，塔身和支架不跟着转。
##
## 这些脚本是**进树之后**才 set_script 挂上去的（见 Decor._attach_spin），
## 引擎不会替我们打开 _process —— 不显式开，叶片就是一块静止的板子。

var speed := 0.5
var axis := Vector3(0, 0, 1)


func _ready() -> void:
	set_process(true)


func _process(delta: float) -> void:
	rotate(axis, speed * delta)
