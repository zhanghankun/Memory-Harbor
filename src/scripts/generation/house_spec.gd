# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name HouseSpec
extends RefCounted

## 房屋生成结果（纯数据，不含节点）。
## 由 HouseGenerator 产出，HouseBuilder 消费并转换为场景节点。

var tier: int = LengthClassifier.Tier.SHORT
var n: int = 0
var floors: int = 1
var mood: int = MoodPalette.Mood.CALM
var secondary: int = MoodPalette.Mood.NEUTRAL

var roof_type: int = 0
var roof_height: float = 0.5
var has_weathervane: bool = false
var has_courtyard: bool = false
var has_annex: bool = false
var has_balcony: bool = false
var has_chimney: bool = false

var window_count: int = 2
var window_type: int = 0
var door_type: int = 0

var footprint: Vector3 = Vector3(1.7, 0.6, 1.45)
var colors: Dictionary = {}

## 语义部件列表，每项为 Dictionary（字段见 HouseGenerator 注释）。
var parts: Array = []
