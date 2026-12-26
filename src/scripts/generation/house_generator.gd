# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name HouseGenerator
extends RefCounted

## 房屋生成器：文本 → 心情 + 长度 → 确定性 seed → 槽位约束装配 → 房屋部件规格。
##
## 选型说明（详见 docs/architecture/adr-001-slot-vs-wfc.md）：
## 采用「槽位约束装配（slot-based constraint solver）」而非完整图 WFC。
## 骨架（层数/占地/是否含庭院侧屋）由长度档位确定性决定；软槽位（窗/烟囱/
## 阳台/装饰）以「候选集 + 确定性坍缩 + 邻接约束排除」的方式装配，
## 保留「约束 + seed 复现」语义，实现更轻、更易调试。

const FOUNDATION_HEIGHT := 0.3
const FLOOR_HEIGHT := 0.78
const ROOF_OVERHANG := 0.18

enum RoofType { FLAT, GABLE, DOME }
enum WindowType { SQUARE, ROUND }
enum DoorType { SINGLE, DOUBLE, ARCH }


func generate(text: String) -> HouseSpec:
	var spec := HouseSpec.new()

	# 1. 确定性根：文本字节哈希 → SplitMix64
	var seed := DeterministicRNG.hash_text(text)
	var rng := DeterministicRNG.new(seed)

	# 2. 心情 + 长度
	var mood_result := MoodAnalyzer.analyze(text)
	spec.mood = mood_result["mood"]
	spec.secondary = mood_result["secondary"]

	var length := LengthClassifier.classify(text)
	spec.tier = length["tier"]
	spec.n = length["n"]
	spec.has_courtyard = length["has_courtyard"]
	spec.has_annex = length["has_annex"]

	# 3. 确定性骨架（层数 / 占地 / 屋顶 / 门窗 / 烟囱 / 阳台）
	spec.floors = _floors_for_tier(spec.tier, rng)
	spec.footprint = _footprint_for_tier(spec.tier)

	spec.roof_type = _roof_type_for_mood(spec.mood)
	spec.roof_height = _roof_height(spec.roof_type, spec.mood)
	spec.has_weathervane = spec.mood == MoodPalette.Mood.ANTICIPATION
	spec.has_chimney = _has_chimney(spec.tier, rng)
	spec.has_balcony = spec.tier >= LengthClassifier.Tier.MEDIUM and spec.floors >= 2 \
			and rng.next_float() < 0.6
	spec.window_type = _window_type_for_mood(spec.mood)
	spec.window_count = _window_count(spec.tier, spec.mood, rng)
	spec.door_type = _door_type(spec.tier, rng)

	# 4. 色板（屋顶用心情三调，门窗点缀用辅助情绪色或中性）
	spec.colors = _build_colors(spec.mood, spec.secondary)

	# 5. 槽位约束装配
	_assemble(spec, rng)

	return spec


# --------------------------------------------------------------------------
# 确定性骨架
# --------------------------------------------------------------------------

func _floors_for_tier(tier: int, rng: DeterministicRNG) -> int:
	match tier:
		LengthClassifier.Tier.SHORT:
			return 1
		LengthClassifier.Tier.MEDIUM:
			return 2
		LengthClassifier.Tier.LONG:
			return 2
		LengthClassifier.Tier.TALL:
			return rng.range_int(3, 5)  # 3–4 层
	return 1


func _footprint_for_tier(tier: int) -> Vector3:
	# 返回 (宽 W, 层高占位, 深 D)
	match tier:
		LengthClassifier.Tier.SHORT:
			return Vector3(1.5, FLOOR_HEIGHT, 1.3)
		LengthClassifier.Tier.MEDIUM:
			return Vector3(1.7, FLOOR_HEIGHT, 1.45)
		LengthClassifier.Tier.LONG:
			return Vector3(1.9, FLOOR_HEIGHT, 1.55)
		LengthClassifier.Tier.TALL:
			return Vector3(2.1, FLOOR_HEIGHT, 1.7)
	return Vector3(1.7, FLOOR_HEIGHT, 1.45)


func _roof_type_for_mood(mood: int) -> int:
	# 屋顶形状兼作心情的非颜色线索（art-bible §9.1）
	match mood:
		MoodPalette.Mood.CALM:
			return RoofType.GABLE
		MoodPalette.Mood.JOY:
			return RoofType.GABLE
		MoodPalette.Mood.ANTICIPATION:
			return RoofType.GABLE
		MoodPalette.Mood.SADNESS:
			return RoofType.GABLE
		MoodPalette.Mood.ANGER:
			return RoofType.GABLE
		MoodPalette.Mood.LONELINESS:
			return RoofType.FLAT
		MoodPalette.Mood.LONGING:
			return RoofType.DOME
	return RoofType.GABLE


func _roof_height(roof_type: int, mood: int) -> float:
	if roof_type == RoofType.FLAT:
		return 0.16
	if roof_type == RoofType.DOME:
		return 0.5
	# 尖顶高度随心情微调（喜悦上扬 / 愤怒陡峭 / 忧伤低垂）
	match mood:
		MoodPalette.Mood.JOY:
			return 0.78
		MoodPalette.Mood.ANGER:
			return 0.86
		MoodPalette.Mood.SADNESS:
			return 0.58
	return 0.68


func _has_chimney(tier: int, rng: DeterministicRNG) -> bool:
	var p := 0.0
	match tier:
		LengthClassifier.Tier.SHORT:
			p = 0.3
		LengthClassifier.Tier.MEDIUM:
			p = 0.55
		LengthClassifier.Tier.LONG:
			p = 0.75
		LengthClassifier.Tier.TALL:
			p = 0.95
	return rng.next_float() < p


func _window_type_for_mood(mood: int) -> int:
	if mood == MoodPalette.Mood.JOY or mood == MoodPalette.Mood.LONGING:
		return WindowType.ROUND
	return WindowType.SQUARE


func _window_count(tier: int, mood: int, rng: DeterministicRNG) -> int:
	var base := 1
	var extra := 2
	match tier:
		LengthClassifier.Tier.SHORT:
			base = 1
			extra = 2
		LengthClassifier.Tier.MEDIUM:
			base = 2
			extra = 2
		LengthClassifier.Tier.LONG:
			base = 3
			extra = 2
		LengthClassifier.Tier.TALL:
			base = 4
			extra = 3
	var count := base + rng.range_int(0, extra)
	# 孤独 / 愤怒：少窗多留白
	if mood == MoodPalette.Mood.LONELINESS or mood == MoodPalette.Mood.ANGER:
		count = maxi(1, count - 1)
	return count


func _door_type(tier: int, rng: DeterministicRNG) -> int:
	if tier == LengthClassifier.Tier.TALL:
		return DoorType.DOUBLE
	var r := rng.next_float()
	if r < 0.25:
		return DoorType.ARCH
	if r < 0.45:
		return DoorType.DOUBLE
	return DoorType.SINGLE


func _build_colors(mood: int, secondary: int) -> Dictionary:
	var mc := MoodPalette.get_colors(mood)
	var accent: Color
	if secondary != MoodPalette.Mood.NEUTRAL:
		accent = MoodPalette.get_colors(secondary)["main"]
	else:
		accent = Color.html("a97a5b")  # 木色中性点缀
	return {
		"roof_main": mc["main"],
		"roof_light": mc["light"],
		"roof_dark": mc["dark"],
		"wall": Color.html("f6ecd8").lerp(mc["light"], 0.26),
		"wall_dark": Color.html("ded2ba").lerp(mc["dark"], 0.22),
		"trim": Color.html("7a5c44"),
		"accent": accent,
		"window_glow": Color.html("f7e8a8"),
		"stone": Color.html("b8ad9e"),
		"wood": Color.html("a97a5b"),
		"leaf": Color.html("9cbf8f"),
		"trunk": Color.html("8a6248"),
	}


# --------------------------------------------------------------------------
# 槽位约束装配
# --------------------------------------------------------------------------

func _assemble(spec: HouseSpec, rng: DeterministicRNG) -> void:
	var W: float = spec.footprint.x
	var D: float = spec.footprint.z
	var wall_top: float = FOUNDATION_HEIGHT + spec.floors * FLOOR_HEIGHT

	var order := 0

	# 地基（下接地面，上接一层墙）
	spec.parts.append({
		"type": "foundation",
		"pos": Vector3(0, FOUNDATION_HEIGHT * 0.5, 0),
		"size": Vector3(W + 0.16, FOUNDATION_HEIGHT, D + 0.16),
		"color": spec.colors["wall_dark"],
		"order": order,
	})
	order += 1

	# 墙体（逐层，下接地基 / 下层墙，上接上层墙 / 屋顶）
	for f in range(1, spec.floors + 1):
		var cy: float = FOUNDATION_HEIGHT + (f - 0.5) * FLOOR_HEIGHT
		spec.parts.append({
			"type": "wall",
			"pos": Vector3(0, cy, 0),
			"size": Vector3(W, FLOOR_HEIGHT, D),
			"color": spec.colors["wall"],
			"order": order,
		})
		order += 1

	# 屋顶（下接顶层墙；三调上色在 builder 内完成）
	spec.parts.append({
		"type": "roof",
		"pos": Vector3(0, wall_top, 0),
		"roof_type": spec.roof_type,
		"roof_height": spec.roof_height,
		"w": W,
		"d": D,
		"over": ROOF_OVERHANG,
		"color": spec.colors["roof_main"],
		"light": spec.colors["roof_light"],
		"dark": spec.colors["roof_dark"],
		"order": order,
	})
	order += 1

	# 门（仅一层、朝正面 -Z）
	spec.parts.append({
		"type": "door",
		"pos": Vector3(0, FOUNDATION_HEIGHT + 0.23, -(D / 2 + 0.02)),
		"door_type": spec.door_type,
		"color": spec.colors["accent"],
		"trim": spec.colors["trim"],
		"order": order,
	})
	order += 1

	# 窗（软槽位：候选面 + 约束排除 + 确定性坍缩）
	_place_windows(spec, rng, order)
	order += 1

	# 烟囱（从屋顶穿出）
	if spec.has_chimney:
		var cx: float = rng.range_float(-W * 0.25, W * 0.25)
		var cz: float = rng.range_float(-D * 0.25, D * 0.2)
		spec.parts.append({
			"type": "chimney",
			"pos": Vector3(cx, wall_top, cz),
			"size": Vector3(0.18, 0.55, 0.18),
			"color": spec.colors["stone"],
			"order": order,
		})
	order += 1

	# 阳台（二层起，外挂在右侧墙）
	if spec.has_balcony:
		var by: float = FOUNDATION_HEIGHT + (2 - 0.5) * FLOOR_HEIGHT
		spec.parts.append({
			"type": "balcony",
			"pos": Vector3(W / 2 + 0.14, by - 0.06, 0),
			"size": Vector3(0.3, 0.1, 0.5),
			"color": spec.colors["wood"],
			"order": order,
		})
	order += 1

	# 风向标（期待情绪 → 尖顶 + 风向标）
	if spec.has_weathervane:
		spec.parts.append({
			"type": "weathervane",
			"pos": Vector3(0, wall_top + spec.roof_height, 0),
			"color": spec.colors["trim"],
			"order": order,
		})
	order += 1

	# 附属侧屋（超长档，贴主屋右侧）
	if spec.has_annex:
		var ax: float = W / 2 + 0.52
		var az: float = D * 0.25
		spec.parts.append({
			"type": "annex_wall",
			"pos": Vector3(ax, FOUNDATION_HEIGHT + 0.3, az),
			"size": Vector3(0.7, 0.6, 0.6),
			"color": spec.colors["wall"],
			"order": order,
		})
		spec.parts.append({
			"type": "annex_roof",
			"pos": Vector3(ax, FOUNDATION_HEIGHT + 0.6, az),
			"w": 0.7,
			"d": 0.6,
			"over": 0.1,
			"roof_height": 0.28,
			"color": spec.colors["roof_main"],
			"light": spec.colors["roof_light"],
			"order": order,
		})
	order += 1

	# 庭院（长 / 超长档：围栏 + 树 + 花）
	if spec.has_courtyard:
		_place_courtyard(spec, rng, order)
	order += 1

	# 装饰点缀（全档位：门旁灯 + 信箱）
	_place_decorations(spec, rng, order)


func _place_windows(spec: HouseSpec, rng: DeterministicRNG, order: int) -> void:
	var W: float = spec.footprint.x
	var D: float = spec.footprint.z

	# 候选槽位：四个朝外墙面 × 各层；受「门占一层正面」「阳台占二层右侧」约束
	var faces := [
		{"name": "front", "normal": Vector3(0, 0, -1)},
		{"name": "back", "normal": Vector3(0, 0, 1)},
		{"name": "left", "normal": Vector3(-1, 0, 0)},
		{"name": "right", "normal": Vector3(1, 0, 0)},
	]
	var candidates: Array = []
	for face in faces:
		for f in range(1, spec.floors + 1):
			if face["name"] == "front" and f == 1:
				continue  # 门占位
			if spec.has_balcony and face["name"] == "right" and f == 2:
				continue  # 阳台占位
			var cy: float = FOUNDATION_HEIGHT + (f - 0.5) * FLOOR_HEIGHT
			var off: float = rng.range_float(-0.28, 0.28)
			var normal: Vector3 = face["normal"]
			var pos: Vector3
			var size: Vector3
			if absf(normal.z) > 0.5:
				pos = Vector3(off, cy, normal.z * (D / 2 + 0.02))
				size = Vector3(0.26, 0.3, 0.03)
			else:
				pos = Vector3(normal.x * (W / 2 + 0.02), cy, off)
				size = Vector3(0.03, 0.3, 0.26)
			candidates.append({"pos": pos, "size": size, "normal": normal})

	# 确定性坍缩：逐个抽取候选并移除，保证互不重叠、结果可复现
	var count := mini(spec.window_count, candidates.size())
	for i in count:
		var idx := rng.range_int(0, candidates.size())
		var c: Dictionary = candidates[idx]
		candidates.remove_at(idx)
		spec.parts.append({
			"type": "window",
			"pos": c["pos"],
			"size": c["size"],
			"normal": c["normal"],
			"window_type": spec.window_type,
			"frame_color": spec.colors["trim"],
			"glow": spec.colors["window_glow"],
			"order": order,
		})


func _place_courtyard(spec: HouseSpec, rng: DeterministicRNG, order: int) -> void:
	var W: float = spec.footprint.x
	var D: float = spec.footprint.z
	var fence_color: Color = spec.colors["wood"]

	# 前围栏（两段）
	spec.parts.append({
		"type": "fence",
		"pos": Vector3(-W * 0.28, 0.26, -(D / 2 + 0.5)),
		"size": Vector3(W * 0.42, 0.5, 0.05),
		"color": fence_color,
		"order": order,
	})
	spec.parts.append({
		"type": "fence",
		"pos": Vector3(W * 0.28, 0.26, -(D / 2 + 0.5)),
		"size": Vector3(W * 0.42, 0.5, 0.05),
		"color": fence_color,
		"order": order,
	})

	# 树（庭院左前角）
	spec.parts.append({
		"type": "tree",
		"pos": Vector3(-(W / 2 + 0.45), 0, -(D / 2 + 0.35)),
		"scale": 1.0 + rng.range_float(0.0, 0.25),
		"leaf_color": spec.colors["leaf"],
		"order": order,
	})

	# 花（三朵，用心情浅色 / 中性点缀色）
	var flower_colors := [spec.colors["roof_light"], spec.colors["accent"], Color.html("f2d7e2")]
	for i in 3:
		var fx: float = rng.range_float(-W * 0.55, W * 0.55)
		var fz: float = rng.range_float(-(D / 2 + 0.7), -(D / 2 + 0.25))
		spec.parts.append({
			"type": "flower",
			"pos": Vector3(fx, 0.05, fz),
			"size": Vector3(0.09, 0.09, 0.09),
			"color": flower_colors[i],
			"order": order,
		})


func _place_decorations(spec: HouseSpec, rng: DeterministicRNG, order: int) -> void:
	var W: float = spec.footprint.x
	var D: float = spec.footprint.z

	# 门旁灯（暖光）
	spec.parts.append({
		"type": "lamp",
		"pos": Vector3(-(W / 2 - 0.28), FOUNDATION_HEIGHT + 0.35, -(D / 2 + 0.12)),
		"color": spec.colors["trim"],
		"order": order,
	})

	# 信箱（立在地面、门口右前方）
	spec.parts.append({
		"type": "mailbox",
		"pos": Vector3(W / 2 - 0.3, 0.12, -(D / 2 + 0.55)),
		"color": spec.colors["accent"],
		"order": order,
	})
