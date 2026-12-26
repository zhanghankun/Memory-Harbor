# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name TownState
extends RefCounted

## 城镇的"活气"——阶段二生态的数值层。
##
## 三条相互咬合的规则（都能在画面上看出来，不是只有数字）：
##   1. 每栋房子记得自己最近一条心事是哪天写的。越久没写，房子越"褪色"，
##      窗里的灯也不亮了（城镇在遗忘）。
##   2. 空地里长着菜园，菜园产食物。写一条新心事，就会多出一片菜园；
##      房子比菜园多的时候，居民吃不够，人气掉得更快。
##   3. 人气决定街上走多少居民。人气低到一定程度，居民离开，只剩空房。
##
## 这里只算数，不画东西：TownMesher 用 vitality 褪色，Scenery 用菜地计数，
## Resident 用 resident_count 决定出场人数。

const DECAY_DAYS := 16.0    # 多久没"回头看"就开始褪色（第 3 天起算，半月后明显）
const DECAY_RATE := 0.018   # 每天褪多少（15 天没看 ≈ 打七五折）
const MIN_VIT := 0.34       # 褪到底也留一点颜色，不要变成黑白照片
const GARDEN_RATE := 34     # 挨着房子的空格里约 34% 会变成菜地

var now_ts := 0
var days_idle := 0.0        # 全城离最近一条心事过了多少天
var food := 0               # 菜园数（食物）
var need := 0               # 总层数（要吃饭的人）
var spirit := 0.0           # 人气 0..1
var living := 1             # 生活水平 1..3
var resident_count := 0
var mean_vitality := 1.0
var quality := 100.0        # 水质 / 田地质量，由 Community 每两天掉 1 点，写一条心事回 5 点
var vitality := {}          # Vector2i -> 0.34..1.0


func refresh(city: GridCity, at_ts: int = 0, boost: float = 1.0) -> void:
	now_ts = at_ts if at_ts > 0 else int(Time.get_unix_time_from_system())
	need = city.total_floors()

	var newest: int = city.newest_ts()
	if newest > 0:
		days_idle = maxf(0.0, float(now_ts - newest) / 86400.0)
	else:
		days_idle = 0.0

	vitality.clear()
	var sum := 0.0
	for g in city.cells:
		var cell: Dictionary = city.cells[g]
		# 这栋房子"最后一次被看见"是什么时候：回看笔记、翻开详情、重写，都算看见。
		# 老存档没有 seen 字段 → 退回写入时间，褪色程度和以前一样。
		var last := 0
		for n in cell["notes"]:
			last = maxi(last, int(n.get("seen", n.get("ts", 0))))
		var v := 1.0
		if last > 0:
			var age := float(now_ts - last) / 86400.0
			v = clampf(1.0 - maxf(0.0, age - 3.0) * DECAY_RATE, MIN_VIT, 1.0)
		vitality[g] = v
		sum += v
	if city.count() > 0:
		mean_vitality = sum / float(city.count())
	else:
		mean_vitality = 1.0

	food = garden_count(city)

	# 生活水平：有饭吃 +1，房子都还新鲜 +1
	living = 1
	if need > 0 and food >= need:
		living = 2
	if mean_vitality > 0.72:
		living = mini(3, living + 1)
	if need == 0:
		living = 1

	# 水质差 → 田里没收成、水也不能喝，生活水平封顶。
	# 三档是新规则：85 以下最多 2 星，70 以下 1 星，60 以下连 1 星都没有。
	if quality < 85.0:
		living = mini(living, 2)
	if quality < 70.0:
		living = mini(living, 1)
	if quality < 60.0:
		living = 0

	# 人气是三项的加权评价：水质 36%、土质（菜够不够吃）22%、生活水平 30%，
	# 再掺 12% 的"最近还在写"。所以它不是另开一条赛道，而是对整座镇子的总评。
	# 水质掉得慢（两天 1 点），人气也就不会因为一天没写就跳崖 —— 这是刻意的。
	if need == 0:
		spirit = 0.0
	else:
		var q := clampf(quality / 100.0, 0.0, 1.0)
		var soil := clampf(float(food) / float(need), 0.0, 1.0)
		var life := clampf(float(living) / 3.0, 0.0, 1.0)
		# 15 天之内算"刚写过"，之后 60 天慢慢归零（最多扣 12%）
		var fresh := clampf(1.0 - (days_idle - 15.0) / 60.0, 0.0, 1.0)
		spirit = clampf(0.36 * q + 0.22 * soil + 0.30 * life + 0.12 * fresh, 0.0, 1.0)

	# 功能建筑办活动的那几天，全镇人气临时抬高一截（1.0 ~ 1.45）。
	# 街上的人 = 总层数 × 人气，所以人真的会变多，不只是数字。
	spirit = clampf(spirit * maxf(boost, 1.0), 0.0, 1.0)

	resident_count = int(round(float(need) * spirit))
	resident_count = clampi(resident_count, 0, 20)
	if need > 0 and resident_count == 0 and spirit > 0.35:
		resident_count = 1


func vit_at(g: Vector2i) -> float:
	return float(vitality.get(g, 1.0))


func has_resident(g: Vector2i) -> bool:
	return vit_at(g) > 0.55 and spirit > 0.4


## 这一格的笔记多久没被看过了（天）。回看一次就归零。
func cell_read_age_days(g: Vector2i, city: GridCity) -> float:
	if not city.cells.has(g):
		return 0.0
	var last := 0
	for n in city.cells[g]["notes"]:
		last = maxi(last, int(n.get("seen", n.get("ts", 0))))
	if last <= 0:
		return 0.0
	return maxf(0.0, float(now_ts - last) / 86400.0)


## 这一格离最近一条心事多少天
func cell_age_days(g: Vector2i, city: GridCity) -> float:
	if not city.cells.has(g):
		return 0.0
	var last := 0
	for n in city.cells[g]["notes"]:
		last = maxi(last, int(n.get("ts", 0)))
	if last <= 0:
		return 0.0
	return maxf(0.0, float(now_ts - last) / 86400.0)


# --------------------------------------------------------------------------
# 菜地：只长在房子边上的一圈里（居民在自家门口种菜），
# 所以城镇越密菜地越多，而空白的纸面保持干净。
# --------------------------------------------------------------------------

const NEIGHBORS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func is_garden(city: GridCity, g: Vector2i) -> bool:
	if city.cells.has(g):
		return false
	# 水面上不种菜。以前只判"这一格有没有房子"，于是紧贴湖边的格子
	# 会连格带苗长进水里 —— 从高处看是一块漂在湖上的田地。
	# 湖心、以及压到水边的那一圈，都不算田地。
	if city.touched_by_lake(g, 0.42):
		return false
	var near := false
	for d in NEIGHBORS:
		if city.cells.has(g + d):
			near = true
			break
	if not near:
		return false
	var h: int = int(DeterministicRNG.hash_text("garden_%d_%d" % [g.x, g.y])) % 100
	return h < GARDEN_RATE


func garden_count(city: GridCity) -> int:
	var seen := {}
	var n := 0
	for g in city.cells:
		for d in NEIGHBORS:
			var nb: Vector2i = g + d
			if seen.has(nb) or city.cells.has(nb):
				continue
			seen[nb] = true
			if is_garden(city, nb):
				n += 1
	return n
