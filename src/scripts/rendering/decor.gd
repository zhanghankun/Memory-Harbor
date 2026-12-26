# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name Decor
extends RefCounted

## 用港湾货币换来的装饰物。
##
## 它们不产任何数值 —— 不增加居民、不增加食物、不增加港湾货币。
## 存在的唯一理由是：你在这个镇子上花了时间，你想让它更好看。
##
## 全部用基本体手工拼（盒 / 球 / 柱），顶点色 + 双面材质，
## 一个装饰一次绘制；风车叶片和摩天轮另外挂了一个自转节点。
##
## 路（小山路 / 柏油路 / 人行道）是**免费**的，而且可以连着刷：
## 它们不是"物件"，是把纸面铺成地。没有路，房子之间就只是空格子。

const ITEMS: Array = [
	# ---- 铺地：免费，连着刷 ----
	{"id": "path_dirt", "name": "小山路", "price": 0, "paint": true,
		"desc": "踩出来的土路，免费，可以连着刷"},
	{"id": "path_walk", "name": "人行道", "price": 0, "paint": true,
		"desc": "方砖人行道，免费，靠马路会自动长出石沿"},
	{"id": "path_road", "name": "柏油路", "price": 0, "paint": true,
		"desc": "黑亮的油柏路，免费，连起来会有虚线"},

	# ---- 地景 ----
	{"id": "garden", "name": "全知但不全能的花园", "price": 35,
		"desc": "矮白栅栏，一团一团的花 · 第一次兑换免费 · 还是个贪财的花园：指路要收十点"},
	{"id": "park", "name": "公园", "price": 55, "desc": "两棵树、一条长椅"},
	{"id": "egg", "name": "复活节彩蛋", "price": 45, "desc": "画满条纹的彩蛋，草地上一颗"},
	{"id": "xmas", "name": "圣诞树", "price": 70,
		"desc": "挂满小灯的冷杉 · 会时不时给你小惊喜"},
	{"id": "windmill", "name": "风车", "price": 60, "desc": "四片叶子慢慢转"},
	{"id": "fountain", "name": "喷泉", "price": 80, "desc": "镇中心的圆形水池"},
	{"id": "statue", "name": "雕塑", "price": 90, "desc": "石座上的青铜像"},
	{"id": "dwarf", "name": "矮人小屋", "price": 95, "desc": "圆门，歪烟囱，屋顶长草"},
	{"id": "banyan", "name": "大榕树", "price": 110, "desc": "气根垂到地上，能坐一下午"},
	{"id": "balloon", "name": "热气球", "price": 120, "desc": "拴在地上，飘着"},
	{"id": "moon", "name": "小月球", "price": 130, "desc": "落在地上的一颗月亮"},
	{"id": "fairy", "name": "蘑菇小屋", "price": 140,
		"desc": "一次三间，挤在同一格里 · 夜里窗子会亮 · 点它一下，其中一间绕着邻居跑一圈"},
	{"id": "ferris", "name": "摩天轮", "price": 150, "desc": "八个小舱慢慢转"},
	{"id": "airship", "name": "飞艇", "price": 160, "desc": "停在镇子上空"},
	{"id": "ufo", "name": "插在地上的 UFO", "price": 145, "desc": "一头栽进土里，顶上还在闪"},
	{"id": "pigs", "name": "圆桌会议", "price": 125, "desc": "想看看是谁在开会吗？"},
	{"id": "dino", "name": "恐龙", "price": 200, "desc": "温顺的长颈龙"},
	{"id": "giant", "name": "巨人", "price": 260,
		"desc": "不爱护眼睛，但是爱吃彩虹糖"},
	{"id": "mage", "name": "肉身成圣的法师", "price": 240,
		"desc": "深紫的巫师帽和斗篷，倒三角的身板把袍子撑得很满"},
	{"id": "cowballoon", "name": "气球奶牛", "price": 135,
		"desc": "一束气球吊着一头奶牛，飘在半空 · 点它会滴牛奶"},
	{"id": "coop", "name": "鸡窝", "price": 110,
		"desc": "小木屋，屋顶蹲着一只鸡 · 建成后点它一下有惊喜"},
	{"id": "giraffe", "name": "吃彩虹的长颈鹿", "price": 175,
		"desc": "伸长脖子，正把一道彩虹吸进嘴里"},
	{"id": "turtle", "name": "活得比主人长的乌龟", "price": 145,
		"desc": "背着主人的棺材，一步一步，一点也不急"},
	{"id": "sword", "name": "石中剑", "price": 150,
		"desc": "石头里插着一把剑 · 天黑了它会亮"},

	# ---- 限定（不卖）：居民故事线 / 共建大地标的礼物 ----
	{"id": "mailbox", "name": "红邮筒", "price": 0, "limited": true,
		"desc": "「邮差的信」故事线的礼物 · 红漆邮筒，谁路过都能投一封信"},
	{"id": "night_lamp", "name": "夜灯", "price": 0, "limited": true,
		"desc": "「面包房的夜灯」故事线的礼物 · 夜里亮着，给晚归的人留着"},
	{"id": "flower_arch", "name": "花环拱门", "price": 0, "limited": true,
		"desc": "「花店的一束花」故事线的礼物 · 走过的人都会慢一步"},
	{"id": "lighthouse", "name": "共建灯塔", "price": 0, "limited": true,
		"desc": "共建港湾的大地标 · 全港的人一起点亮的灯塔"},
	{"id": "patrol_lamp", "name": "巡逻灯", "price": 0, "limited": true,
		"desc": "「夜里的巡逻灯」故事线的礼物 · 深蓝灯柱，夜里一直亮着"},
	{"id": "fire_bell", "name": "消防铜钟", "price": 0, "limited": true,
		"desc": "「消防队的铜钟」故事线的礼物 · 木架上一口铜钟，出警时敲的那种"},
	{"id": "clinic_cross", "name": "急诊灯牌", "price": 0, "limited": true,
		"desc": "「急诊室的长明灯」故事线的礼物 · 白底红十字，夜里也不熄"},
	{"id": "cafe_set", "name": "靠窗的座位", "price": 0, "limited": true,
		"desc": "「靠窗的那个座位」故事线的礼物 · 遮阳伞下的一张小圆桌、两把椅子"},
]

## 花园配色：刻意选高饱和的"花"色，而不是菜叶绿 ——
## 花园要五彩缤纷，绿叶只做底。菜地是另一套东西（Scenery._garden）。
const BLOOM := [
	Color("e8637a"), Color("f2b23f"), Color("b57ad6"), Color("f7f2e4"),
	Color("ef8a3c"), Color("d94f5c"), Color("6fa8d6"), Color("f0d24e"),
	Color("e9a0c4"), Color("8fc6a0"),
]

const WOOD := Color("8d6a4b")
const WOOD_D := Color("6a4d34")
const STONE := Color("b9b2a4")
const STONE_D := Color("8e8778")
const LEAF := Color("6f9a5e")
const LEAF_L := Color("8fb571")
const SOIL := Color("8d7657")
const FLOWERS := [
	Color("e8899b"), Color("f2c76a"), Color("b79ad6"), Color("f6f1e2"),
	Color("e5975f"), Color("d97f8e"),
]

static var _by_id := {}


static func item(id: String) -> Dictionary:
	if _by_id.is_empty():
		for it in ITEMS:
			_by_id[str(it["id"])] = it
	return _by_id.get(id, {})


static func price(id: String) -> int:
	# 未知 id 一律当 0 分：老存档里坏掉的装饰（id 空着 / 改过名字）不能被
	# 当成"100 分的东西"，否则一拆就凭空多出 60 分
	return int(item(id).get("price", 0))


## 从它身上跑过去也没关系的那些：花、彩蛋、铺地的砖和柏油。
## 蘑菇小屋绕圈时只避开"大件"，不避开这些 —— 从小花上跳过去才对。
const WALK_THROUGH := ["garden", "egg", "path", "path_road"]

static func walk_through(id: String) -> bool:
	return id in WALK_THROUGH


## 这个 id 是不是一件真的装饰（ITEMS 里有它）
static func known(id: String) -> bool:
	return not item(id).is_empty()


## 一张纸只许有一件的装饰。
## 雕塑 / 榕树 / 圆桌 / 石中剑 / 恐龙都跟故事绑着 —— 一座镇上摆两座雕塑，
## "点雕像说话"这件事就不知道该找哪一座了。奶牛是可以有很多头的
## （它只是个会滴奶的气球），路、花这类铺地的更不限。
##
## 大榕树是个例外：五猪任务没做完时它只有一棵（第五头猪藏在里面，
## 两棵树就不知道是哪一棵）；任务做完，它就只是一棵树，想种几棵种几棵。
const UNIQUE := ["statue", "banyan", "pigs", "dino", "sword"]


static func is_unique(id: String) -> bool:
	if id == "banyan" and roundtable_pigs >= 5:
		return false
	return UNIQUE.has(id)


## 石中剑的"头顶"：剑从石缝里立起来，正上方那块地是留给奶牛的。
## 围着剑的一圈都不许摆别的 —— 牛奶要从上面落下去，摆满了就没地方下牛。
static func near_sword(city: GridCity, g: Vector2i,
		ignore: Vector2i = Vector2i(9999, 9999)) -> bool:
	for gg in city.decors:
		if gg == ignore:
			continue
		if str(city.decors[gg]) != "sword":
			continue
		if maxi(absi(gg.x - g.x), absi(gg.y - g.y)) <= 1:
			return true
	return false


## 这一格能不能放这一件？返回空串 = 可以，否则返回"为什么不行"。
## 三条场地规则都收在这里，放置 / 搬移 / 商店各走一遍，不会有一处漏掉：
##   · 雕塑、榕树、圆桌、石中剑、恐龙一张纸只有一件（奶牛不限）
##   · 石中剑周围一圈只留气球奶牛
##   · 想在剑旁边立第二把剑也不行（等于破坏了上一条）
static func block_reason(city: GridCity, g: Vector2i, id: String,
		ignore: Vector2i = Vector2i(9999, 9999)) -> String:
	if is_unique(id):
		for gg in city.decors:
			if gg == ignore:
				continue
			if str(city.decors[gg]) == id:
				return "这张纸上已经有一座「%s」了" % display_name(id)
	if id == "sword":
		for gg in city.decors:
			if gg == ignore:
				continue
			if str(city.decors[gg]) == "cowballoon":
				continue
			if maxi(absi(gg.x - g.x), absi(gg.y - g.y)) <= 1:
				return "石中剑要立在一块空地上 —— 周围一圈只留给气球奶牛"
		return ""
	# 奶牛正是剑头顶要等的那一件，别把它也挡在外面
	if id == "cowballoon":
		return ""
	if near_sword(city, g, ignore):
		return "石中剑上方要空着 —— 这里只放得下气球奶牛"
	return ""


## 免费 + 可以连着刷（路）
static func is_free(id: String) -> bool:
	return price(id) <= 0


## 限定装饰：不在商店里卖，只能靠故事线 / 共建大地标拿到
static func is_limited(id: String) -> bool:
	return bool(item(id).get("limited", false))


static func is_paint(id: String) -> bool:
	return bool(item(id).get("paint", false))


## 这件装饰大概有多高（世界单位，一格 = 1.15）。
##
## 只给"点选"用：装饰是合并进一张网格的，没有各自的碰撞体，
## 于是射线打到的是它**身后的地面** —— 玩家点风车，选中的是风车后面那一格。
## 修法是在屏幕空间里把每件装饰从底座到顶圈一条竖线，落在圈里的就认它；
## 这条竖线要多长，就得知道它有多高。数值粗一点没关系（宁可圈大，不要圈小）。
static func pick_height(id: String) -> float:
	match id:
		"banyan": return 3.60
		"giraffe": return 3.30
		"windmill": return 3.10
		"giant": return 3.00
		"dino": return 2.70
		"ferris": return 2.70
		"moon": return 2.40
		"xmas": return 2.30
		"ufo": return 1.40
		"statue": return 1.50
		"mage": return 1.70
		"dwarf": return 1.10
		"coop": return 1.10
		"fairy": return 1.00
		"fountain": return 0.95
		"sword": return 1.30
		"turtle": return 0.75
		"pigs": return 0.70
		"park": return 1.70
		"garden": return 0.55
		"egg": return 0.40
		"balloon": return 2.50
		"mailbox": return 0.70
		"night_lamp": return 1.05
		"flower_arch": return 1.30
		"lighthouse": return 1.95
		"patrol_lamp": return 1.02
		"fire_bell": return 0.90
		"clinic_cross": return 1.10
		"cafe_set": return 1.62
	return 1.30


static func display_name(id: String) -> String:
	if item(id).is_empty():
		return "未知道具"
	return str(item(id).get("name", id))


# --------------------------------------------------------------------------
# 入口：把每个装饰单独建成一个 MeshInstance3D
# --------------------------------------------------------------------------

# --------------------------------------------------------------------------
# 体量：大榕树与飞艇
#
# 这两件在纸面上本来就是"压场子"的东西 —— 一棵镇口的老树、一只要飘过去
# 的飞艇 —— 原来的尺寸跟一间小屋差不多，读起来像个模型摆件。
# 树按节点整体放大（根部还在原点，所以不会浮起来）；
# 飞艇除了放大，还要**浮到楼顶之上并慢慢漂**，见 tick_airship()。
# --------------------------------------------------------------------------

const BANYAN_SCALE := 2.0
const AIRSHIP_SCALE := 2.0
## 法师是"一个人"，不是一座纪念碑。模型本身连帽尖约 1.24 高，居民约 0.33 ——
## 缩到 0.30 之后是 0.37，正好比居民高一头（+10%）。
## 以前他一个人占满一整格，站到街上比两层楼还高，玩家原话："法师要和居民差不多大"。
const MAGE_SCALE := 0.30
## 巨人还得比法师大得多：整组放大 1.35 倍（约 1.67 高，一格半）。
const GIANT_SCALE := 1.35
## 气球奶牛：牛要飘在街上，但不能飘进人家的屋顶。
##
## 高度按"两层楼"定：`FLOOR_H` 是 0.95，两层就是 1.90。
## 牛乳（模型局部 y≈0.86）落在这个高度上，也就是整头牛在 2 米上下 ——
## 原来定的是 2.75，那是三层半，抬头只能看见四只气球、看不见牛。
const COW_UDDER := 0.86          # 牛乳在模型局部坐标里的高度
const COW_UDDER_Y := 1.95        # 牛乳离地多高（≈ 两层楼）
const COW_CLEAR := 0.28          # 身子要压在脚下一片屋顶之上
const COW_MAX_ALT := 1.80        # 但最多抬到这里，再高又变成"看不见的牛"


## 这一格上方，奶牛该飘多高（主界面滴牛奶时要用同一个数，所以抽出来）
##
## 注：格子 1.15 宽，而牛只有 0.41 长 —— 它整头都在自己这一格里，
## 所以即使旁边是三层的楼，也只可能被挡住、不可能插进人家屋顶。
## 因此抬升有个上限，不必为了高个子邻居一直往上爬。
static func cow_alt(city: GridCity, at: Vector3) -> float:
	var need: float = _skyline(city, at) + COW_CLEAR - COW_UDDER
	return clampf(need, COW_UDDER_Y - COW_UDDER, COW_MAX_ALT)
## 飞艇肚皮离地的最低高度。
## 3.1 试过：正好压在两层楼的屋顶线上，看起来像"搁在房顶上"。
## 现在 4.35 —— 比街上常见的两三层楼都高，读起来才是"飘在镇子上空"。
const AIRSHIP_MIN_ALT := 4.35
## 比脚下最高的楼顶再高这么多：就算有人把楼盖到那么高，也只会从旁边飘过
const AIRSHIP_CLEAR := 0.55
## 漂移半径（世界单位）与一圈的秒数
const AIRSHIP_DRIFT := 2.35
const AIRSHIP_PERIOD := 52.0
## 机腹最低处（模型局部坐标 × 放大倍数）：算"肚皮离地多高"要用它
const AIRSHIP_BELLY := 0.87 * AIRSHIP_SCALE


static func build(root: Node3D, city: GridCity) -> void:
	for g in city.decors:
		var id := str(city.decors[g])
		# 未知 id 不画。以前这里会让 _emit 的兜底分支画一颗灰色石球 ——
		# 存档一旦坏了（id 为空 / 拼错），纸面上就蹲着一个既点不开也拆不掉的
		# 灰球，玩家只能看着它。宁可什么都不画，坏数据在载入时就被清掉。
		if item(id).is_empty():
			push_warning("跳过未知装饰 id「%s」@ %s" % [id, str(g)])
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := DeterministicRNG.new(DeterministicRNG.hash_text(
			"decor_%s_%d_%d" % [id, g.x, g.y]))
		_emit(st, id, rng, city, g as Vector2i)

		var mi := MeshInstance3D.new()
		mi.name = "Decor_%s" % id
		mi.mesh = st.commit()
		mi.material_override = GhibliStyle.decor_material()
		mi.position = city.world_pos(g)
		# 每一件都记住自己站在哪一格：蘑菇小屋跑完一圈要回原位，
		# 主场景也靠这个把"点中的是哪一间"认出来（同一种装饰会有好几件）。
		mi.set_meta("grid", g)
		# 铺地的方格贴在地上，投影只会变成一片脏边
		if is_paint(id):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)

		# 会转的东西单独挂一个节点（塔身不转，只有叶片转）
		if id == "windmill":
			_attach_spin(mi, st, Vector3(0, 0.93, -0.26), 0.55, Vector3(0, 0, 1))
		elif id == "ferris":
			_attach_spin(mi, st, Vector3(0, 0.86, 0), 0.30, Vector3(0, 0, 1))
		# 矮人小屋的窗户要冒光：整间小屋是一张烘焙好的网格，
		# 想让它夜里亮只能另挂发光件
		elif id == "dwarf":
			_dwarf_lights(mi)
		elif id == "fairy":
			# 蘑菇小屋：一格三间，夜里窗子亮，点一下其中一间会自己跑一圈
			_fairy_lights(mi)
			_attach_fairy_runner(mi)
		elif id == "banyan":
			mi.scale = Vector3.ONE * BANYAN_SCALE
		elif id == "airship":
			# 放大 + 记住"家"在哪 + 机腹两盏灯；具体漂到哪由 tick_airship 每帧算
			mi.scale = Vector3.ONE * AIRSHIP_SCALE
			mi.set_meta("home", mi.position)
			# 相位按格子哈希定，于是同一只飞艇每次重建都从同一个位置起漂，
			# 而重建（写完一条心事）时不会突然跳到圆圈的另一头
			mi.set_meta("phase", float(DeterministicRNG.hash_text(
				"airship_%d_%d" % [g.x, g.y]) % 628) * 0.01)
			_airship_lamps(mi)
		elif id == "ufo":
			# 顶上那圈灯会一闪一闪，另挂（烘焙网格里改不了亮度）
			_ufo_lights(mi)
		elif id == "moon":
			# 小月球：白天就是一块白石头，入夜自己亮起来 + 草地上一圈月光
			_moon_lights(mi)
		elif id == "statue":
			# 放大一倍：广场上的主角，原来只有半个人高，像个镇纸
			mi.scale = Vector3.ONE * 2.0
		elif id == "balloon":
			# 热气球也放大一倍（模型自带一根地绳，放大后绳子正好还踩在地上）
			mi.scale = Vector3.ONE * 2.0
		elif id == "cowballoon":
			# 飘着：抬到脚下屋顶之上，再轻轻起伏。抬多少要现场看这一格的楼有多高，
			# 否则一件装饰摆过去就插进别人家三层楼里了。
			mi.position.y += cow_alt(city, mi.position)
			mi.set_script(preload("res://scripts/rendering/decor_bob.gd"))
		elif id == "giraffe":
			# 彩虹是半透明的，不能和鹿身共用一张不透明网格 —— 单独挂一片
			var rs := SurfaceTool.new()
			rs.begin(Mesh.PRIMITIVE_TRIANGLES)
			_giraffe_rainbow(rs)
			var rmi := MeshInstance3D.new()
			rmi.name = "Rainbow"
			rmi.mesh = rs.commit()
			rmi.material_override = _rainbow_material()
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_child(rmi)
		elif id == "mage":
			mi.scale = Vector3.ONE * MAGE_SCALE
		elif id == "giant":
			mi.scale = Vector3.ONE * GIANT_SCALE
		elif id == "sword":
			# 木剑不发光 —— 它本来就不是那把会亮的剑
			if not sword_wooden:
				_sword_glow(mi)
		elif id == "night_lamp":
			# 夜灯：灯罩里一颗暖光球 + 光晕 + 脚下光斑，夜里亮
			_night_lamp_lights(mi)
		elif id == "lighthouse":
			# 灯塔：塔顶灯室发光 + 光晕 + 地上一圈灯光
			_lighthouse_lights(mi)
		elif id == "patrol_lamp":
			_patrol_lamp_lights(mi)
		elif id == "clinic_cross":
			_clinic_cross_lights(mi)

	_lamps(root, city)


# --------------------------------------------------------------------------
# 剧情里的那只猫
#
# 敬供之后它就一直在镇上：先是坐在雕塑头顶（不再从石座里穿出来），
# 小猫任务做完之后再跳到恐龙头上 —— 戴头盔、背一把从石中剑里拔出来的木剑。
# 它是一个静态模型，跟着每次重建一起重画。
# --------------------------------------------------------------------------

static func build_story(root: Node3D, city: GridCity, on_dino: bool,
		cat_on_statue: bool) -> void:
	var statue_g := NO_CELL
	var dino_g := NO_CELL
	for g in city.decors:
		var did := str(city.decors[g])
		if did == "statue":
			statue_g = g
		elif did == "dino":
			dino_g = g

	if on_dino:
		if dino_g == NO_CELL:
			return
		# 恐龙的头在 (0.565, 1.425)，头骨顶大约 1.52
		_make_cat(root, city.world_pos(dino_g) + Vector3(0.525, 1.500, 0.0),
			-0.22, 1.20, true, true)
		return
	if not cat_on_statue or statue_g == NO_CELL:
		return
	# 雕塑整体放大 2 倍：头顶在 y≈1.77，猫就坐在那儿
	_make_cat(root, city.world_pos(statue_g) + Vector3(0.0, 1.748, 0.0),
		PI * 0.5, 1.30, false, false)


const NO_CELL := Vector2i(9999, 9999)


static func _make_cat(root: Node3D, at: Vector3, yaw: float, s: float,
		helmet: bool, sword: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cat_figure(st, helmet, sword)
	var mi := MeshInstance3D.new()
	mi.name = "StoryCat"
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.decor_material()
	mi.position = at
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)


## 一只坐着的小猫（朝 +X）。它只有 ~0.24 高，所以全部按"远看还认得出"
## 来配比例：头大、耳朵立、尾巴翘。
static func _cat_figure(st: SurfaceTool, helmet: bool, sword: bool) -> void:
	var fur := Color("d9a86a")
	var fur_d := Color("b98a4e")
	var belly := Color("f2e3c8")
	var ink := Color("3a332b")

	# 四条腿（坐着：前腿直立，后腿收在身侧）
	for sz in [-0.040, 0.040]:
		_cyl(st, Vector3(0.052, 0.0, sz), 0.014, 0.012, 0.075, fur, 6)
		_ball_scaled(st, Vector3(-0.040, 0.035, sz), Vector3(0.036, 0.036, 0.026),
			fur_d, 8, 5)
	# 身子
	_ball_scaled(st, Vector3(-0.005, 0.105, 0.0), Vector3(0.082, 0.062, 0.056),
		fur, 11, 6)
	_ball_scaled(st, Vector3(0.038, 0.098, 0.0), Vector3(0.040, 0.046, 0.040),
		belly, 9, 5)
	# 头
	var hc := Vector3(0.072, 0.175, 0.0)
	var hr := Vector3(0.058, 0.052, 0.049)
	_ball_scaled(st, hc, hr, fur, 11, 6)
	# 口鼻
	_ball_scaled(st, Vector3(0.106, 0.160, 0.0), Vector3(0.028, 0.020, 0.026),
		belly, 8, 4)
	_ball(st, Vector3(0.130, 0.166, 0.0), 0.007, Color("c98f8f"), 1.0, 5, 3)
	# 眼睛
	for sz2 in [-1.0, 1.0]:
		_ball(st, Vector3(0.113, 0.188, sz2 * 0.024), 0.0085, ink, 1.0, 6, 4)
		# 耳朵（两片竖起来的三角）
		_box_rot(st, Vector3(0.070, 0.226, sz2 * 0.030), Vector3(0.024, 0.040, 0.016),
			fur_d, 0.20 * sz2, 2)
	# 尾巴：从屁股后面翘起来
	_strut(st, Vector3(-0.078, 0.090, 0.0), Vector3(-0.120, 0.150, 0.010),
		0.009, fur_d)
	_strut(st, Vector3(-0.120, 0.150, 0.010), Vector3(-0.112, 0.196, 0.014),
		0.008, fur_d)

	if helmet:
		# 头盔：一顶扣在头上的金属圆顶 + 一圈帽檐 + 红缨
		var steel := Color("aab4bd")
		var steel_d := Color("7d8892")
		var dome_c := hc + Vector3(0.0, 0.020, 0.0)
		var dome_r := Vector3(0.062, 0.052, 0.055)
		_ball_scaled(st, dome_c, dome_r, steel, 12, 6, true)
		# 只留上半顶：下半球被头挡住了，但会从下巴底下透出来 —— 用一圈帽檐压住
		_cyl(st, hc + Vector3(0.0, 0.012, 0.0), 0.066, 0.062, 0.014, steel_d, 12)
		# 鼻梁护片
		_box(st, Vector3(0.112, 0.176, 0.0), Vector3(0.016, 0.042, 0.014), steel)
		# 红缨
		_strut(st, hc + Vector3(-0.010, 0.046, 0.0),
			Vector3(hc.x - 0.030, hc.y + 0.090, 0.0), 0.011, Color("c1503f"))

	if sword:
		# 木剑：**挂在靠镜头这一侧的腰上**。
		# 原来背在背后（-X 一侧），而等距镜头是从左前方看的 —— 猫自己的身子
		# 正好把整把剑挡住，画面上只剩半截木棍，看着就是"没佩剑"。
		# 挂到 -Z 侧面（猫朝 +X，-Z 是它的左侧，正对镜头）就一眼看得见。
		var wood_l := Color("b5834f")
		var wood_d := Color("6b4526")
		var brass := Color("c9a24a")
		var sz := -0.074
		# 剑刃（扁平的一条，斜着朝后上方）
		_box_rot(st, Vector3(-0.048, 0.182, sz), Vector3(0.040, 0.205, 0.015),
			wood_l, -0.34, 2)
		# 中脊：一条深色，剑才有"面"
		_box_rot(st, Vector3(-0.048, 0.182, sz), Vector3(0.011, 0.200, 0.021),
			wood_d, -0.34, 2)
		# 护手
		_box_rot(st, Vector3(-0.016, 0.086, sz), Vector3(0.090, 0.015, 0.028),
			brass, -0.34, 2)
		# 柄 + 柄头
		_box_rot(st, Vector3(-0.006, 0.055, sz), Vector3(0.022, 0.050, 0.022),
			wood_d, -0.34, 2)
		_ball(st, Vector3(0.000, 0.030, sz), 0.014, brass, 1.0, 6, 4)


# --------------------------------------------------------------------------
# 活动彩旗
#
# 功能建筑办活动的这几天，门口拉两串三角旗。它不参与任何数值 ——
# 但"哪一栋在热闹"这件事必须在画面上看得见，否则活动只是屏幕上的一行字。
# --------------------------------------------------------------------------

static func build_event_flags(root: Node3D, city: GridCity, cell: Vector2i,
		seed_i: int) -> void:
	var layers: int = int(city.layers_at(cell))
	var h := clampf(float(layers) * GridCity.FLOOR_H + 0.55, 1.35, 2.7)
	var half := GridCity.CELL * 0.44
	var cols := [Color("d9705f"), Color("e8b45c"), Color("7fae9a"),
		Color("c39ac9"), Color("e0d59a")]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var a := Vector3(-half, h - 0.06, side * half * 0.55)
		var b := Vector3(half, h + 0.04, side * half * 0.55)
		_strut(st, a, b, 0.006, Color("8a7a63"))
		for i in 7:
			var t := (float(i) + 0.5) / 7.0
			var p: Vector3 = a.lerp(b, t)
			p.y -= sin(t * PI) * 0.055          # 绳子中间有一点下垂
			var col: Color = cols[(i + seed_i) % cols.size()]
			var up := p + Vector3(0, 0.004, 0)
			# 三角旗朝外挂：法线给 ±Z，双面材质会自己补背面
			var nrm := Vector3(0, 0, side)
			_v(st, up + Vector3(-0.052, 0, 0), nrm, col)
			_v(st, up + Vector3(0.052, 0, 0), nrm, col)
			_v(st, up + Vector3(0.016, -0.115, 0), nrm, col.darkened(0.05))
			_v(st, up + Vector3(-0.052, 0, 0), nrm, col)
			_v(st, up + Vector3(0.016, -0.115, 0), nrm, col.darkened(0.05))
			_v(st, up + Vector3(-0.030, -0.115, 0), nrm, col.darkened(0.05))
	var mi := MeshInstance3D.new()
	mi.name = "EventFlags"
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.decor_material()
	mi.position = city.world_pos(cell)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


# --------------------------------------------------------------------------
# 正在办活动的功能建筑：彩色灯光（12-23）
#
# 用户："当功能建筑在举行活动的时候，附近会多很多人，并且冒出彩色的灯光，
# 不管白天还是晚上。" 彩旗（build_event_flags）只在气头上飘，白天不扎眼；
# 这里加的是**不受昼夜影响**的彩色灯泡串 + 彩色光晕：白天也看得见。
# 做法沿用"零实时灯"的底线：灯泡用 unshaded 色块（昼夜同亮），
# 光晕用一份固定的加色 billboard 材质（duplicate 出来，不跟 set_night 变）。
# --------------------------------------------------------------------------

static var _event_bulb_mats := {}
static var _event_glow: StandardMaterial3D
static var _event_bulb_mesh: SphereMesh

const EVENT_LIGHT_COLS := [
	Color("ffd166"), Color("ef6f6c"), Color("6ec6ff"),
	Color("9be7a0"), Color("d6a4ff"), Color("ffa25c"),
]


static func _event_bulb_material(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _event_bulb_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c.lightened(0.16)
		_event_bulb_mats[key] = m
	return _event_bulb_mats[key]


static func _event_glow_material() -> StandardMaterial3D:
	if _event_glow == null:
		var m: StandardMaterial3D = GhibliStyle.billboard_glow_material().duplicate()
		# 固定不透明度：白天夜里都亮，不跟 _night 走
		m.albedo_color = Color(1, 1, 1, 0.60)
		_event_glow = m
	return _event_glow


static func _event_wire_seg(st: SurfaceTool, a: Vector3, b: Vector3, r: float,
		col: Color) -> void:
	var dir := b - a
	if dir.length() < 0.0001:
		return
	var n := dir.cross(Vector3.UP)
	if n.length() < 0.0001:
		n = dir.cross(Vector3.RIGHT)
	n = n.normalized() * r
	var up := dir.cross(n).normalized() * r
	for off in [n, up]:
		var pa: Vector3 = a + off
		var pb: Vector3 = b + off
		var pc: Vector3 = b - off
		var pd: Vector3 = a - off
		var nr := dir.cross(off).normalized()
		_v(st, pa, nr, col)
		_v(st, pb, nr, col)
		_v(st, pc, nr, col)
		_v(st, pa, nr, col)
		_v(st, pc, nr, col)
		_v(st, pd, nr, col)


static func build_event_lights(root: Node3D, city: GridCity, cell: Vector2i,
		seed_i: int) -> void:
	var layers: int = int(city.layers_at(cell))
	var h := clampf(float(layers) * GridCity.FLOOR_H + 0.62, 1.55, 3.0)
	var half := GridCity.CELL * 0.46
	var holder := Node3D.new()
	holder.name = "EventLights"
	holder.position = city.world_pos(cell)
	root.add_child(holder)
	if _event_bulb_mesh == null:
		var bs := SphereMesh.new()
		bs.radius = 0.050
		bs.height = 0.100
		bs.radial_segments = 8
		bs.rings = 4
		_event_bulb_mesh = bs
	var halo_mesh: ArrayMesh = GhibliStyle.glow_patch(0.40, 0.40, "xy",
		Color(1, 1, 1, 0.55), 12, false)
	# 两串横跨正反面的彩灯：从哪一面看这栋楼都有彩色亮着
	for sz in [-1.0, 1.0]:
		var z: float = float(sz) * half * 0.55
		var pts: Array = []
		for i in 9:
			var t := float(i) / 8.0
			var p := Vector3(lerpf(-half, half, t), h - 0.04 - sin(t * PI) * 0.10, z)
			pts.append(p)
			var col: Color = EVENT_LIGHT_COLS[(i + seed_i + (0 if sz < 0.0 else 2))
				% EVENT_LIGHT_COLS.size()]
			var mi := MeshInstance3D.new()
			mi.mesh = _event_bulb_mesh
			mi.position = p
			mi.material_override = _event_bulb_material(col)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
			var gl := MeshInstance3D.new()
			gl.mesh = halo_mesh
			gl.position = p
			gl.material_override = _event_glow_material()
			gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(gl)
		# 电线：顺着灯泡弧度分段的小方条
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 8:
			_event_wire_seg(st, pts[i], pts[i + 1], 0.008, Color("8a7a63"))
		var wire := MeshInstance3D.new()
		wire.mesh = st.commit()
		wire.material_override = GhibliStyle.decor_material()
		wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(wire)
	# 屋顶上方飘着的几团彩色光雾：远远看也知道这家在办活动
	for k in 5:
		var a: float = TAU * float(k) / 5.0 + float(seed_i % 7) * 0.3
		var p2 := Vector3(cos(a) * 0.34, h + 0.42 + float(k % 2) * 0.22, sin(a) * 0.24)
		var col2: Color = EVENT_LIGHT_COLS[(k + seed_i) % EVENT_LIGHT_COLS.size()]
		var gm := MeshInstance3D.new()
		gm.mesh = GhibliStyle.glow_patch(0.42, 0.42, "xy",
			Color(col2.r, col2.g, col2.b, 0.50), 12, false)
		gm.position = p2
		gm.material_override = _event_glow_material()
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(gm)


## 路灯：柏油路每隔一格，两侧各立一盏。
## 灯头用自发光材质，夜里由 GhibliStyle.set_night() 一起点亮。
static func _lamps(root: Node3D, city: GridCity) -> void:
	var cells: Array = []
	for g in city.decors:
		if str(city.decors[g]) == "path_road":
			cells.append(g)
	if cells.is_empty():
		return
	cells.sort_custom(func(a, b):
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	var holder := Node3D.new()
	holder.name = "StreetLamps"
	root.add_child(holder)
	for i in cells.size():
		if i % 2 != 0:
			continue
		var g: Vector2i = cells[i]
		var ex := _same(city, g, "path_road", 1, 0) or _same(city, g, "path_road", -1, 0)
		var ez := _same(city, g, "path_road", 0, 1) or _same(city, g, "path_road", 0, -1)
		# 只在"直路"上立灯：拐角/丁字/十字格的侧向偏移会正好压到另一条路上
		if ex == ez:
			continue
		var along_x := ex
		var c := city.world_pos(g)
		for s in [-1.0, 1.0]:
			var off := Vector3(0, 0, s * (PAINT_HALF + 0.072)) if along_x \
				else Vector3(s * (PAINT_HALF + 0.072), 0, 0)
			_lamp(holder, c + off)


static func _lamp(parent: Node3D, at: Vector3) -> void:
	var post := CylinderMesh.new()
	post.top_radius = 0.019
	post.bottom_radius = 0.026
	post.height = 0.60
	post.radial_segments = 8
	var pi := MeshInstance3D.new()
	pi.mesh = post
	pi.position = at + Vector3(0, 0.30, 0)
	pi.material_override = GhibliStyle.flat(Color("59615c"))
	pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(pi)
	# 灯罩：上宽下窄的一小截
	var shade := CylinderMesh.new()
	shade.top_radius = 0.056
	shade.bottom_radius = 0.030
	shade.height = 0.050
	shade.radial_segments = 10
	var si := MeshInstance3D.new()
	si.mesh = shade
	si.position = at + Vector3(0, 0.632, 0)
	si.material_override = GhibliStyle.flat(Color("4b534e"))
	parent.add_child(si)
	# 灯泡
	var bulb := SphereMesh.new()
	bulb.radius = 0.050
	bulb.height = 0.080
	bulb.radial_segments = 12
	bulb.rings = 6
	var bi := MeshInstance3D.new()
	bi.mesh = bulb
	bi.position = at + Vector3(0, 0.596, 0)
	bi.material_override = GhibliStyle.glow(Color("ffe6b4"))
	bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bi)
	# 灯下的地被照亮的那一圈：加色圆斑，白天透明度为 0，入夜才亮
	var pool := MeshInstance3D.new()
	pool.mesh = _pool_mesh(0.46)
	pool.position = at + Vector3(0, 0.0135, 0)
	pool.material_override = pool_material()
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pool)


## 灯下的光斑材质（加色混合，亮度由夜色浓度驱动）
static var _pool_mat: StandardMaterial3D


static func pool_material() -> StandardMaterial3D:
	if _pool_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(1, 1, 1, 0)
		_pool_mat = m
	return _pool_mat


static func set_night(n: float) -> void:
	var f := clampf(n, 0.0, 1.0)
	if _pool_mat != null:
		_pool_mat.albedo_color = Color(1, 1, 1, f * 0.80)
	# 小月球的月光：白天整片 alpha=0（看不出多了一层球），入夜才亮
	if _moon_mat != null:
		_moon_mat.albedo_color = Color(0.93, 0.96, 1.0, f * 0.45)


## 一张由中心向外淡出的圆片，顶点色带 alpha
static func _pool_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(1.0, 0.86, 0.60, 0.60)
	var e := Color(1.0, 0.82, 0.54, 0.0)
	var mid := Color(1.0, 0.84, 0.57, 0.24)
	var rings := [[0.55, mid], [1.0, e]]
	var sides := 18
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var prev_r := 0.0
		var prev_c := c
		for ring in rings:
			var rr := float(ring[0]) * r
			var rc: Color = ring[1]
			st.set_color(prev_c)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a0) * prev_r, 0, sin(a0) * prev_r))
			st.set_color(rc)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a0) * rr, 0, sin(a0) * rr))
			st.set_color(rc)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a1) * rr, 0, sin(a1) * rr))
			st.set_color(prev_c)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a0) * prev_r, 0, sin(a0) * prev_r))
			st.set_color(rc)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a1) * rr, 0, sin(a1) * rr))
			st.set_color(prev_c)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a1) * prev_r, 0, sin(a1) * prev_r))
			prev_r = rr
			prev_c = rc
	return st.commit()


static func _attach_spin(parent: Node3D, _st: SurfaceTool, at: Vector3,
		speed: float, axis: Vector3) -> void:
	# 叶片单独出一张网格，否则转起来连房子一起转
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := DeterministicRNG.new(12345)
	var id: String = str(parent.name).replace("Decor_", "")
	if id == "windmill":
		_blades(st, rng)
	elif id == "ferris":
		_wheel(st)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.decor_material()
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	var scr: Script = load("res://scripts/rendering/decor_spin.gd")
	if scr != null:
		mi.set_script(scr)
		mi.set("speed", speed)
		mi.set("axis", axis)


# --------------------------------------------------------------------------
# 各装饰的形体
# --------------------------------------------------------------------------

static func _emit(st: SurfaceTool, id: String, rng: DeterministicRNG,
		city: GridCity = null, g: Vector2i = Vector2i.ZERO) -> void:
	match id:
		"path_dirt":
			_path_dirt(st, rng, city, g)
		"path_walk":
			_path_walk(st, rng, city, g)
		"path_road":
			_path_road(st, rng, city, g)
		"garden":
			_garden(st, rng)
		"park":
			_park(st, rng)
		"egg":
			_egg(st, rng)
		"xmas":
			_xmas(st, rng)
		"windmill":
			_windmill(st)
		"fountain":
			_fountain(st)
		"statue":
			_statue(st)
		"dwarf":
			_dwarf(st, rng)
		"banyan":
			_banyan(st, rng)
		"balloon":
			_balloon(st)
		"moon":
			_moon(st, rng)
		"fairy":
			_fairy(st, rng)
		"ferris":
			_ferris_tower(st)
		"airship":
			_airship(st)
		"ufo":
			_ufo(st, rng)
		"pigs":
			_roundtable(st, rng, roundtable_pigs)
		"dino":
			_dino(st)
		"giant":
			_giant(st)
		"mage":
			_mage(st)
		"cowballoon":
			_cow_balloon(st, rng)
		"coop":
			_coop(st, rng)
		"giraffe":
			_giraffe(st, rng)
		"turtle":
			_turtle(st, rng)
		"sword":
			_sword(st)
		"mailbox":
			_mailbox(st)
		"night_lamp":
			_night_lamp(st)
		"flower_arch":
			_flower_arch(st, rng)
		"lighthouse":
			_lighthouse(st)
		"patrol_lamp":
			_patrol_lamp(st)
		"fire_bell":
			_fire_bell(st)
		"clinic_cross":
			_clinic_cross(st)
		"cafe_set":
			_cafe_set(st)
		_:
			# 兜底：什么都不画（见 build() 里的说明）
			pass


# --------------------------------------------------------------------------
# 限定装饰：红邮筒 / 夜灯 / 花环拱门 / 共建灯塔
#
# 这四件不在商店里卖 —— 是故事线和共建大地标的礼物。造型要比"花钱买的"
# 更有一点"被谁送的"意思：邮筒红得亮眼、夜灯是手作灯笼的样子、
# 拱门上爬满花、灯塔是整座镇子的地标（快两格高）。
# --------------------------------------------------------------------------

static func _mailbox(st: SurfaceTool) -> void:
	var red := Color("c9463d")
	var red_d := Color("a93831")
	var gold := Color("e3b34c")
	var ink := Color("3a332b")
	# 底座 + 立柱
	_cyl(st, Vector3(0, 0.0, 0), 0.17, 0.15, 0.035, STONE, 12)
	_cyl(st, Vector3(0, 0.035, 0), 0.055, 0.050, 0.22, Color("6a4d34"), 8)
	# 筒身（圆顶）
	_cyl(st, Vector3(0, 0.24, 0), 0.135, 0.135, 0.30, red, 14)
	_ball_scaled(st, Vector3(0, 0.54, 0), Vector3(0.135, 0.095, 0.135), red_d, 14, 5)
	# 金色腰箍 + 投信口 + 小旗
	_cyl(st, Vector3(0, 0.345, 0), 0.140, 0.140, 0.028, gold, 14)
	_box(st, Vector3(0, 0.475, -0.118), Vector3(0.17, 0.032, 0.05), ink)
	_box(st, Vector3(0.132, 0.50, 0.02), Vector3(0.02, 0.12, 0.02), gold)
	_box(st, Vector3(0.132, 0.555, -0.03), Vector3(0.02, 0.05, 0.08), red_d)
	# 筒脚一圈小铆钉
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		_ball(st, Vector3(cos(a) * 0.14, 0.085, sin(a) * 0.14), 0.012, gold, 1.0, 5, 3)


static func _night_lamp(st: SurfaceTool) -> void:
	var iron := Color("4a4038")
	var iron_l := Color("5d5148")
	var warm := Color("ffe0a0")
	# 底座 + 灯杆
	_cyl(st, Vector3(0, 0.0, 0), 0.11, 0.085, 0.06, Color("6a5d50"), 10)
	_cyl(st, Vector3(0, 0.06, 0), 0.035, 0.028, 0.58, iron, 8)
	# 横梁
	_box(st, Vector3(0, 0.635, 0), Vector3(0.24, 0.025, 0.03), iron_l)
	# 灯笼：方框 + 暖色灯芯（四根角柱 + 上下沿）
	_cyl(st, Vector3(0, 0.648, 0), 0.10, 0.105, 0.025, iron, 8)
	_cyl(st, Vector3(0, 0.858, 0), 0.105, 0.09, 0.025, iron, 8)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(st, Vector3(sx * 0.088, 0.75, sz * 0.088), Vector3(0.018, 0.19, 0.018), iron_l)
	# 灯芯（亮色的小方柱，夜里由发光件盖住）
	_box(st, Vector3(0, 0.75, 0), Vector3(0.13, 0.16, 0.13), warm)
	# 小屋顶 + 顶珠
	_cyl(st, Vector3(0, 0.883, 0), 0.15, 0.012, 0.11, Color("5d4a3a"), 8)
	_ball(st, Vector3(0, 1.00, 0), 0.026, iron, 1.0, 6, 4)
	# 杆上挂一块小木牌
	_box(st, Vector3(0, 0.44, -0.045), Vector3(0.15, 0.10, 0.02), Color("8d6a4b"))


static func _flower_arch(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var wood := Color("8d6a4b")
	var leaf := LEAF
	var leaf_l := LEAF_L
	var blooms := [Color("e8637a"), Color("f2b23f"), Color("f7f2e4"),
		Color("b57ad6"), Color("ef8a3c"), Color("e9a0c4")]
	# 两根立柱 + 石墩
	for sx in [-1.0, 1.0]:
		_cyl(st, Vector3(sx * 0.36, 0.0, 0), 0.09, 0.07, 0.05, STONE, 8)
		_cyl(st, Vector3(sx * 0.36, 0.05, 0), 0.04, 0.032, 0.72, wood, 8)
		# 柱上的藤与花
		for j in 5:
			var yy: float = 0.18 + float(j) * 0.135
			var off: float = 0.05 * (1.0 if j % 2 == 0 else -1.0)
			_ball(st, Vector3(sx * 0.36 + off, yy, rng.range_float(-0.03, 0.03)),
				0.058, leaf.lerp(leaf_l, rng.next_float()), 1.0, 6, 4)
			if j % 2 == 0:
				_ball(st, Vector3(sx * 0.36 - off * 0.6, yy + 0.04, -0.05),
					0.048, blooms[int(rng.next_float() * blooms.size()) % blooms.size()],
					1.0, 7, 4)
	# 拱顶：一圈绿藤 + 一串花
	var seg := 11
	for i in seg + 1:
		var a: float = PI * float(i) / float(seg)
		var p := Vector3(cos(a) * 0.36, 0.77 + sin(a) * 0.34, 0)
		_ball(st, p, 0.066 + rng.range_float(-0.01, 0.012),
			leaf.lerp(leaf_l, rng.next_float()), 1.0, 6, 4)
		if i % 2 == 1:
			var p2 := p + Vector3(cos(a) * 0.055, sin(a) * 0.055, -0.04)
			_ball(st, p2, 0.052, blooms[int(rng.next_float() * blooms.size()) % blooms.size()],
				1.0, 7, 4)
	# 拱顶正中挂一盏小灯
	_box(st, Vector3(0, 1.03, 0), Vector3(0.03, 0.05, 0.03), Color("4a4038"))
	_ball(st, Vector3(0, 0.97, 0), 0.045, Color("ffe0a0"), 1.0, 7, 4)


static func _lighthouse(st: SurfaceTool) -> void:
	var white := Color("f2ede2")
	var white_d := Color("d9d2c4")
	var red := Color("c9463d")
	var dark := Color("4a4038")
	var warm := Color("ffe6a6")
	# 礁石底座
	_cyl(st, Vector3(0, 0.0, 0), 0.36, 0.32, 0.08, Color("9a958a"), 14)
	_cyl(st, Vector3(0, 0.08, 0), 0.30, 0.27, 0.06, STONE_D, 14)
	# 塔身（向上收）
	_cyl(st, Vector3(0, 0.14, 0), 0.23, 0.155, 1.10, white, 16)
	# 两道红箍（比塔身略粗一圈，才不会陷进里面）
	_cyl(st, Vector3(0, 0.40, 0), 0.2195, 0.2055, 0.16, red, 16)
	_cyl(st, Vector3(0, 0.82, 0), 0.184, 0.171, 0.15, red, 16)
	# 小门 + 两扇小窗
	_box(st, Vector3(0, 0.245, -0.218), Vector3(0.10, 0.21, 0.04), Color("5d4a3a"))
	_box(st, Vector3(0.10, 0.62, -0.185), Vector3(0.06, 0.08, 0.03), dark)
	_box(st, Vector3(-0.09, 0.36, -0.212), Vector3(0.055, 0.07, 0.03), dark)
	# 观景台（挑出一圈）+ 栏杆
	_cyl(st, Vector3(0, 1.24, 0), 0.215, 0.215, 0.045, dark, 16)
	for i in 12:
		var a: float = TAU * float(i) / 12.0
		_cyl(st, Vector3(cos(a) * 0.20, 1.285, sin(a) * 0.20),
			0.010, 0.010, 0.07, dark, 5)
	# 灯室（暖色玻璃）
	_cyl(st, Vector3(0, 1.285, 0), 0.125, 0.125, 0.20, warm, 12)
	# 灯室顶 + 尖顶 + 风向标
	_cyl(st, Vector3(0, 1.485, 0), 0.165, 0.012, 0.17, Color("b6544c"), 12)
	_cyl(st, Vector3(0, 1.655, 0), 0.014, 0.008, 0.14, dark, 6)
	_box(st, Vector3(0.04, 1.775, 0), Vector3(0.11, 0.022, 0.022), dark)


## 暖光一套：发光灯球 + 正对镜头的晕 + 地平光斑。
## 夜灯与灯塔共用（灯塔的灯更大更亮）。位置都是"格子局部坐标"。
static func _warm_glow(parent: Node3D, at: Vector3, r: float, halo: float,
		pool: float, pool_at: Vector3, tint: Color = Color(1.0, 0.86, 0.56)) -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb := SphereMesh.new()
	bulb.radius = r
	bulb.height = r * 2.0
	bulb.radial_segments = 12
	bulb.rings = 6
	var bi := MeshInstance3D.new()
	bi.mesh = bulb
	bi.position = at
	bi.material_override = GhibliStyle.glow(Color("ffe9b0"))
	bi.cast_shadow = off
	parent.add_child(bi)

	var hz := MeshInstance3D.new()
	hz.mesh = GhibliStyle.glow_patch(halo, halo, "xy",
		Color(tint.r, tint.g, tint.b, 0.78), 15)
	hz.position = at
	hz.quaternion = GhibliStyle.face_quat(Vector3(0, 0, 1))
	hz.material_override = GhibliStyle.billboard_glow_material()
	hz.cast_shadow = off
	parent.add_child(hz)

	var pl := MeshInstance3D.new()
	pl.mesh = GhibliStyle.glow_patch(pool, pool, "xz",
		Color(tint.r, tint.g, tint.b, 0.60), 16)
	pl.position = pool_at
	pl.material_override = GhibliStyle.light_pool_material()
	pl.cast_shadow = off
	parent.add_child(pl)


static func _night_lamp_lights(parent: Node3D) -> void:
	_warm_glow(parent, Vector3(0, 0.75, 0), 0.062, 0.20, 0.34, Vector3(0, 0.017, 0))


static func _lighthouse_lights(parent: Node3D) -> void:
	_warm_glow(parent, Vector3(0, 1.385, 0), 0.095, 0.34, 0.70, Vector3(0, 0.017, 0))


# --------------------------------------------------------------------------
# 12-23 新增的四件限定装饰（新故事线的礼物）
# --------------------------------------------------------------------------

static func _patrol_lamp(st: SurfaceTool) -> void:
	var navy := Color("3c4a6b")
	var navy_d := Color("232d45")
	var cool := Color("ddeeff")
	var gold := Color("e4bc58")
	_cyl(st, Vector3(0, 0.0, 0), 0.12, 0.10, 0.05, Color("6a5d50"), 10)
	_cyl(st, Vector3(0, 0.05, 0), 0.038, 0.032, 0.62, navy, 8)
	# 灯头：底座 + 冷白玻璃罩 + 帽檐 + 顶珠
	_cyl(st, Vector3(0, 0.69, 0), 0.11, 0.09, 0.035, navy_d, 10)
	_cyl(st, Vector3(0, 0.80, 0), 0.085, 0.075, 0.19, cool, 10)
	_cyl(st, Vector3(0, 0.925, 0), 0.12, 0.02, 0.09, navy, 10)
	_ball(st, Vector3(0, 0.985, 0), 0.022, gold, 1.0, 6, 4)
	# 杆上一块小盾牌
	_box(st, Vector3(0, 0.46, -0.05), Vector3(0.14, 0.10, 0.03), navy_d)
	_box(st, Vector3(0, 0.46, -0.068), Vector3(0.05, 0.05, 0.012), gold)


static func _patrol_lamp_lights(parent: Node3D) -> void:
	_warm_glow(parent, Vector3(0, 0.80, 0), 0.060, 0.22, 0.34, Vector3(0, 0.017, 0),
		Color(0.78, 0.88, 1.0))


static func _fire_bell(st: SurfaceTool) -> void:
	var wood := Color("8d6a4b")
	var wood_d := Color("6a4d34")
	var brass := Color("e0b04a")
	var brass_d := Color("b08536")
	for sx in [-1.0, 1.0]:
		_box(st, Vector3(sx * 0.24, 0.03, 0), Vector3(0.12, 0.06, 0.12), STONE)
		_cyl(st, Vector3(sx * 0.24, 0.42, 0), 0.035, 0.042, 0.72, wood, 8)
	_box(st, Vector3(0, 0.80, 0), Vector3(0.64, 0.06, 0.07), wood_d)
	_cyl(st, Vector3(0, 0.765, 0), 0.02, 0.02, 0.06, brass_d, 6)
	# 钟体（上窄下宽）+ 钟口 + 钟钮 + 钟舌
	_cyl(st, Vector3(0, 0.62, 0), 0.075, 0.13, 0.24, brass, 12)
	_cyl(st, Vector3(0, 0.50, 0), 0.145, 0.145, 0.03, brass_d, 12)
	_ball_scaled(st, Vector3(0, 0.745, 0), Vector3(0.045, 0.04, 0.045), brass_d, 8, 4)
	_ball(st, Vector3(0, 0.47, 0), 0.035, brass_d, 1.0, 8, 4)
	# 底下一块小红牌
	_box(st, Vector3(0, 0.24, 0.05), Vector3(0.20, 0.09, 0.025), Color("c4452f"))


static func _clinic_cross(st: SurfaceTool) -> void:
	var white := Color("f4f1e8")
	var border := Color("c9c2b4")
	var red := Color("c23a31")
	_cyl(st, Vector3(0, 0.0, 0), 0.14, 0.12, 0.05, Color("6a5d50"), 10)
	_cyl(st, Vector3(0, 0.05, 0), 0.035, 0.030, 0.52, white, 8)
	# 灯箱：白底灰边 + 正反两面红十字
	_box(st, Vector3(0, 0.80, 0), Vector3(0.46, 0.46, 0.10), border)
	for sz in [-1.0, 1.0]:
		_box(st, Vector3(0, 0.80, float(sz) * 0.053), Vector3(0.40, 0.40, 0.02), white)
		_box(st, Vector3(0, 0.80, float(sz) * 0.066), Vector3(0.13, 0.30, 0.02), red)
		_box(st, Vector3(0, 0.80, float(sz) * 0.066), Vector3(0.30, 0.13, 0.02), red)
	_ball(st, Vector3(0, 1.06, 0), 0.026, red, 1.0, 6, 4)


static func _clinic_cross_lights(parent: Node3D) -> void:
	_warm_glow(parent, Vector3(0, 0.80, 0), 0.050, 0.32, 0.38, Vector3(0, 0.017, 0),
		Color(1.0, 0.52, 0.44))


static func _cafe_set(st: SurfaceTool) -> void:
	var red := Color("cf6a63")
	var cream := Color("f4ecd8")
	var wood := Color("8d6a4b")
	var wood_d := Color("6a4d34")
	# 小圆桌
	_cyl(st, Vector3(0, 0.0, 0), 0.05, 0.07, 0.03, Color("5d5148"), 8)
	_cyl(st, Vector3(0, 0.24, 0), 0.022, 0.022, 0.44, Color("5d5148"), 6)
	_cyl(st, Vector3(0, 0.47, 0), 0.19, 0.19, 0.03, cream, 12)
	# 两把椅子（左右各一）
	for sx in [-1.0, 1.0]:
		_cyl(st, Vector3(sx * 0.34, 0.20, 0.02), 0.11, 0.11, 0.035, wood, 10)
		_box(st, Vector3(sx * 0.43, 0.36, 0.02), Vector3(0.035, 0.32, 0.22), wood_d)
		for sz in [-1.0, 1.0]:
			_cyl(st, Vector3(sx * 0.34 + 0.05, 0.10, 0.02 + float(sz) * 0.08),
				0.014, 0.014, 0.20, wood_d, 5)
	# 遮阳伞：木杆 + 珊瑚红伞面 + 奶油环带
	_cyl(st, Vector3(0, 0.82, 0), 0.016, 0.016, 1.16, wood, 6)
	_cyl(st, Vector3(0, 1.44, 0), 0.03, 0.52, 0.22, red, 12)
	_cyl(st, Vector3(0, 1.47, 0), 0.20, 0.24, 0.06, cream, 12)
	_ball(st, Vector3(0, 1.58, 0), 0.03, wood_d, 1.0, 6, 4)


# --------------------------------------------------------------------------
# 铺地：小山路 / 人行道 / 柏油路
#
# 路面只占一格宽度的 85%，两侧各留一道纸边 —— 太宽像贴了一张胶带。
# 而且是按"笔触"生成的：以「本格中心 → 每个同路邻居」的线段当骨架，
# 逐子格算到骨架的距离，够近才铺。于是直路、拐角、丁字、十字、断头
# 全部自动得到圆角，不用为 16 种连通情况各写一套多边形。
# 骨架里还捎带了邻居朝我伸的那一段，两格之间因此不会出现接缝或缺口。
# --------------------------------------------------------------------------

const CELL := GridCity.CELL
const PAINT_RATIO := 0.85                 # 路面宽度占一格的比例
const PAINT_HALF := CELL * PAINT_RATIO * 0.5
## 铺地离纸面的高度。曾经贴着纸面（7mm），深度精度不够，路面上浮出一排排
## 等距的明暗条纹 —— 那是和纸面抢同一层深度。抬到 2cm 就干净了。
const PAINT_Y := 0.022


static func _same(city: GridCity, g: Vector2i, id: String, dx: int, dz: int) -> bool:
	if city == null:
		return false
	return city.decor_at(g + Vector2i(dx, dz)) == id


static func _ground_quad(st: SurfaceTool, size: float, y: float, col: Color) -> void:
	var h := size * 0.5
	_quad(st, Vector3(-h, y, -h), Vector3(h, y, -h),
		Vector3(h, y, h), Vector3(-h, y, h), col)


## 骨架线段（本格局部坐标）
static func _stroke(city: GridCity, g: Vector2i, id: String) -> Array:
	var out: Array = []
	if city == null:
		return out
	var half := CELL * 0.5
	for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		var dx: int = int(d[0])
		var dz: int = int(d[1])
		if city.decor_at(g + Vector2i(dx, dz)) != id:
			continue
		out.append([Vector2.ZERO, Vector2(float(dx) * half, float(dz) * half)])
		var nc := Vector2(float(dx), float(dz)) * CELL
		out.append([nc, nc * 0.5])
	return out


static func _dist_to_stroke(segs: Array, p: Vector2) -> float:
	var best := 1e9
	for s in segs:
		var a: Vector2 = s[0]
		var ab: Vector2 = s[1] - a
		var den := ab.length_squared()
		var t := 0.0
		if den > 1e-9:
			t = clampf((p - a).dot(ab) / den, 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## 沿骨架铺一层路面：中间一块圆盘，朝相邻路格各伸一条直条。
## 圆盘管拐角的圆弧（真圆，不是台阶），直条管把相邻格子接起来。
static func _paint(st: SurfaceTool, city: GridCity, g: Vector2i, id: String,
		half_w: float, col: Color, y: float) -> void:
	var dirs: Array = []
	if city != null:
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			if city.decor_at(g + Vector2i(int(d[0]), int(d[1]))) == id:
				dirs.append(Vector2(float(d[0]), float(d[1])))
	if dirs.is_empty():
		# 孤立的一格：铺一块 85% 见方的砖，别做圆点（那像个井盖）
		_ground_quad(st, half_w * 2.0, y, col)
		return
	var reach := CELL * 0.5
	for d in dirs:
		var mid: Vector3
		var hx: float
		var hzp: float
		# 纵向片抬 0.3mm：拐角格里横竖两片会重叠，同高就会打 z-fight，出一圈毛刺
		var ly := y + (0.0003 if absf(d.x) < 0.5 else 0.0)
		if absf(d.x) > 0.5:
			mid = Vector3(d.x * reach * 0.5, ly, 0.0)
			hx = reach * 0.5
			hzp = half_w
		else:
			mid = Vector3(0.0, ly, d.y * reach * 0.5)
			hx = half_w
			hzp = reach * 0.5
		_quad(st, mid + Vector3(-hx, 0, -hzp), mid + Vector3(hx, 0, -hzp),
			mid + Vector3(hx, 0, hzp), mid + Vector3(-hx, 0, hzp), col)
		# 跨缝补片：两格的路面正好在格线上相接，浮点误差会漏出一根头发丝宽的
		# 纸色，俯视里连成一条虚线。这里补一块同色面片把接缝压住。
		var jy := y + 0.0006
		if absf(d.x) > 0.5:
			var jx: float = d.x * reach
			_quad(st, Vector3(jx - 0.016, jy, -half_w), Vector3(jx + 0.016, jy, -half_w),
				Vector3(jx + 0.016, jy, half_w), Vector3(jx - 0.016, jy, half_w), col)
		else:
			var jz: float = d.y * reach
			_quad(st, Vector3(-half_w, jy, jz - 0.016), Vector3(half_w, jy, jz - 0.016),
				Vector3(half_w, jy, jz + 0.016), Vector3(-half_w, jy, jz + 0.016), col)
	# 圆盘抬一根头发的高度压住直条接缝（同高会打z-fight）
	_disc_flat(st, Vector3(0.0, y + 0.0009, 0.0), half_w, col, 28)


## 平躺的圆盘（朝上，用三角扇拼）
static func _disc_flat(st: SurfaceTool, c: Vector3, r: float, col: Color,
		sides: int = 28) -> void:
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		_tri(st, c,
			c + Vector3(cos(a0) * r, 0.0, sin(a0) * r),
			c + Vector3(cos(a1) * r, 0.0, sin(a1) * r), col)


static func _path_dirt(st: SurfaceTool, rng: DeterministicRNG, city: GridCity,
		g: Vector2i) -> void:
	# 小山路 = 踩出来的土路：暖土色的面、深浅不一的斑块，两侧镶一圈圆石。
	# 参考图里最抢眼的就是那圈石头，它比路面本身更能读作"土路"。
	# 用色比"看着想要的那个颜色"再亮一档：铺地材质是受光的，画上去的顶点色
	# 会被灯光压掉约三成（蓝光压得更多），d6b98c 上去会变成橄榄色。
	var base := Color("ffd39a").lerp(Color("ffdfb2"), rng.next_float())
	var segs := _stroke(city, g, "path_dirt")
	var y := PAINT_Y
	_paint(st, city, g, "path_dirt", PAINT_HALF, base, y)

	# 深浅斑块：被踩实的地方发白、积土的地方发暗，路面才不是一块色板
	for i in 18:
		var ang := rng.next_float() * TAU
		var rad := sqrt(rng.next_float()) * PAINT_HALF * 0.86
		var p := Vector3(cos(ang) * rad, y + 0.0016, sin(ang) * rad)
		if not segs.is_empty() and _dist_to_stroke(segs, Vector2(p.x, p.z)) > PAINT_HALF * 0.86:
			continue
		var col: Color
		if i % 6 == 0:
			col = base.darkened(rng.range_float(0.04, 0.070))
		else:
			col = base.lerp(Color("ffeecb"), rng.range_float(0.30, 0.55))
		_disc_flat(st, p, rng.range_float(0.045, 0.115), col, 8)

	# 撒在路面上的碎石子
	for i in 6:
		var p3 := Vector3(rng.range_float(-0.42, 0.42), y + 0.004,
			rng.range_float(-0.42, 0.42))
		if not segs.is_empty() and _dist_to_stroke(segs, Vector2(p3.x, p3.z)) > PAINT_HALF * 0.80:
			continue
		_ball(st, p3, rng.range_float(0.016, 0.030),
			STONE.lerp(STONE_D, rng.next_float()), 0.42, 6, 3)

	# 两侧的圆石：沿"到骨架距离 = 半路宽"的等值线摆一圈，
	# 拐角的圆弧、丁字口的路肩都会自动跟着曲线走。
	_edge_stones(st, rng, segs, city, g, y)


## 沿路面边界镶一圈圆石。只在"真正的路肩"上摆 ——
## 朝相邻路格的那几个方向是路口，那里不该有石头，否则每格横向串一道石线。
static func _edge_stones(st: SurfaceTool, rng: DeterministicRNG, segs: Array,
		city: GridCity, g: Vector2i, y: float) -> void:
	if segs.is_empty():
		return
	# 相邻路格的方向：这些方位是路口的开口
	var open: Array = []
	for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		if city != null and city.decor_at(g + Vector2i(int(d[0]), int(d[1]))) == "path_dirt":
			open.append(d)
	var steps := 26
	for i in steps:
		var ang := TAU * (float(i) + 0.5) / float(steps)
		var dir := Vector2(cos(ang), sin(ang))
		# 落在路口开口方向 ±32° 内的跳过
		var near_open := false
		for d in open:
			var od := Vector2(float(d[0]), float(d[1]))
			if dir.dot(od) > 0.85:
				near_open = true
				break
		if near_open:
			continue
		# 二分找边界：中心一定在路内，最大搜索半径取半格多一点
		var lo := 0.0
		var hi := CELL * 0.62
		for k in 11:
			var mid := (lo + hi) * 0.5
			if _dist_to_stroke(segs, dir * mid) <= PAINT_HALF:
				lo = mid
			else:
				hi = mid
		var edge := dir * (lo + 0.004)
		var p := Vector3(edge.x, y + 0.004, edge.y)
		var r := rng.range_float(0.033, 0.049)
		_ball(st, p, r, STONE.lerp(Color("e7ddc6"), rng.next_float() * 0.85),
			0.46, 6, 3)
		# 石缝里偶尔夹一根草
		if i % 4 == 1:
			var gp := p + Vector3(rng.range_float(-0.02, 0.02), 0.020,
				rng.range_float(-0.02, 0.02))
			_ball(st, gp + Vector3(0, 0.03, 0), 0.022,
				LEAF.lerp(LEAF_L, rng.next_float()), 1.6, 5, 3)



static func _path_walk(st: SurfaceTool, rng: DeterministicRNG, city: GridCity,
		g: Vector2i) -> void:
	var base := Color("dcd3c2").lerp(Color("cfc5b3"), rng.next_float() * 0.6)
	var y := PAINT_Y + 0.0012
	_paint(st, city, g, "path_walk", PAINT_HALF, base, y)
	# 方砖缝：只铺中间那一小段，出界也不会露在路外
	var jl: float = PAINT_HALF * 1.92
	_box(st, Vector3(0, y + 0.0006, 0), Vector3(0.013, 0.004, jl), base.darkened(0.13))
	_box(st, Vector3(0, y + 0.0006, 0), Vector3(jl, 0.004, 0.013), base.darkened(0.13))
	# 靠马路那一侧长石沿（只有挨着柏油路才长，否则整条人行道镶一圈边）
	for spec in [[0, -1], [0, 1], [-1, 0], [1, 0]]:
		if not _same(city, g, "path_road", int(spec[0]), int(spec[1])):
			continue
		var dx: int = int(spec[0])
		var dz: int = int(spec[1])
		var edge: float = PAINT_HALF + 0.035     # 石沿外皮贴住人行道边，别浮在纸缝里
		var off := Vector3(dx * edge, 0.0, dz * edge)
		var sz := Vector3(0.070, 0.046, CELL) if dx != 0 else Vector3(CELL, 0.046, 0.070)
		_box(st, off + Vector3(0, y + 0.020, 0), sz, STONE.lightened(0.06))
		_box(st, off + Vector3(0, y + 0.044, 0), sz + Vector3(0, 0.008, 0), STONE)


static func _path_road(st: SurfaceTool, rng: DeterministicRNG, city: GridCity,
		g: Vector2i) -> void:
	# 沥青色别压太黑：纸面世界里一条近乎纯黑的路会显得像夜里拍的
	var base := Color("969b9e").lerp(Color("8a8f93"), rng.next_float())
	var segs := _stroke(city, g, "path_road")
	var y := PAINT_Y + 0.0024
	_paint(st, city, g, "path_road", PAINT_HALF, base, y)
	# 沥青颗粒：几块极浅的斑，近看才有质感（太亮太大就会像洒了一地碎纸）
	for i in 4:
		var p := Vector3(rng.range_float(-0.40, 0.40), y + 0.0014,
			rng.range_float(-0.40, 0.40))
		if not segs.is_empty() and _dist_to_stroke(segs, Vector2(p.x, p.z)) > PAINT_HALF * 0.75:
			continue
		_box(st, p, Vector3(rng.range_float(0.10, 0.20), 0.002,
			rng.range_float(0.10, 0.20)), base.lightened(0.035))
	# 车道虚线：横着连就是横线，竖着连就是竖线，十字路口不画线（留一块干净的空地）
	# 斑马线那一格也不画：虚线会从白条的缝里露出来，看着像白条被打了洞
	var ex := _same(city, g, "path_road", 1, 0) or _same(city, g, "path_road", -1, 0)
	var ez := _same(city, g, "path_road", 0, 1) or _same(city, g, "path_road", 0, -1)
	var paint := Color("f2e8c8")
	var cross := city.cross_axis(g) if city != null else Vector2i.ZERO
	if cross == Vector2i.ZERO:
		if ex and not ez:
			for k in 2:
				_box(st, Vector3((float(k) - 0.5) * 0.48, y + 0.0018, 0),
					Vector3(0.22, 0.004, 0.036), paint)
		elif ez and not ex:
			for k in 2:
				_box(st, Vector3(0, y + 0.0018, (float(k) - 0.5) * 0.48),
					Vector3(0.036, 0.004, 0.22), paint)

	# 斑马线
	if cross != Vector2i.ZERO:
		_zebra(st, cross, y + 0.0030)


## 斑马线：白条**顺着车走的方向**铺长，沿行人过街的方向一条条排开 ——
## 开车的人看到的是一串往远处去的长条，走路的人则是一条条踩过去。
static func _zebra(st: SurfaceTool, cross: Vector2i, y: float) -> void:
	var a := Vector2(float(cross.x), float(cross.y))       # 行人过街方向
	var r := Vector2(-a.y, a.x)                            # 车行方向
	var n := 6
	var span: float = PAINT_HALF * 2.0 * 0.94              # 沿 a 铺满路宽
	var step := span / float(n)
	var run: float = PAINT_HALF * 2.0 * 0.86               # 沿 r 的长度
	var white := Color("f6efd8")
	for i in n:
		var off := (float(i) - float(n - 1) * 0.5) * step
		var c := Vector3(a.x * off, y, a.y * off)
		var sz := Vector3(run, 0.003, 0.056) if r.x != 0.0 else Vector3(0.056, 0.003, run)
		_box(st, c, sz, white)


# --------------------------------------------------------------------------
# 花园：一团一团的花，不是一垄一垄的菜
# --------------------------------------------------------------------------

static func _garden(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var e := CELL * 0.44
	# 草地底 + 中间一条碎石小径（从这一头通到那一头，花园才像能走进去）
	_ground_quad(st, CELL * 0.94, 0.006, Color("8fb571"))
	_box(st, Vector3(0, 0.0085, 0), Vector3(0.20, 0.005, CELL * 0.94),
		Color("cfc4ad"))
	for i in 4:
		_ball(st, Vector3(rng.range_float(-0.06, 0.06), 0.010,
			-0.36 + float(i) * 0.24), 0.021,
			STONE.lightened(0.10).lerp(Color("e3d8bf"), rng.next_float()), 0.35, 6, 3)

	# 白栅栏：吉卜力的花园几乎都是白的，棕色栅栏读作菜地
	var white := Color("f4efe2")
	for i in 4:
		var horizontal := i < 2
		var sgn := 1.0 if i % 2 == 0 else -1.0
		for k in 5:
			var t := (float(k) - 2.0) * 0.195
			var p: Vector3 = Vector3(t, 0.075, sgn * e) if horizontal else \
				Vector3(sgn * e, 0.075, t)
			_box(st, p, Vector3(0.030, 0.150, 0.030), white)
			_box(st, p + Vector3(0, 0.082, 0), Vector3(0.046, 0.026, 0.046), white)
		for k in 2:
			var y := 0.055 + float(k) * 0.062
			var p2: Vector3 = Vector3(0, y, sgn * e) if horizontal else \
				Vector3(sgn * e, y, 0)
			var sz: Vector3 = Vector3(CELL * 0.90, 0.024, 0.020) if horizontal else \
				Vector3(0.020, 0.024, CELL * 0.90)
			_box(st, p2, sz, white.darkened(0.04))

	# 花丛：左右各三团，每团一个主色，高矮不同
	var clusters: Array = []
	for side in [-1.0, 1.0]:
		for k in 3:
			clusters.append(Vector3(side * 0.250,
				0.0, (float(k) - 1.0) * 0.265 + rng.range_float(-0.03, 0.03)))
	for i in clusters.size():
		var c: Vector3 = clusters[i]
		var main_c: Color = BLOOM[(i * 3 + rng.range_int(0, 4)) % BLOOM.size()]
		# 叶垫：压得很低、比花头小，只当"土上有点绿"
		_ball(st, c + Vector3(0, 0.018, 0), 0.060,
			LEAF.lerp(LEAF_L, rng.next_float()), 0.34, 6, 3)
		# 四朵花：茎 + 五瓣 + 花心。花头必须比叶垫大，不然远看是一地绿疙瘩
		for k in 4:
			var a: float = TAU * float(k) / 4.0 + rng.range_float(0.0, 0.9)
			var base := c + Vector3(cos(a) * 0.046, 0.0, sin(a) * 0.046)
			var h := rng.range_float(0.11, 0.18)
			_cyl(st, base, 0.007, 0.005, h, LEAF.lerp(LEAF_L, 0.3), 4)
			var head := base + Vector3(0, h, 0)
			var col: Color = main_c if k < 3 else BLOOM[rng.range_int(0, BLOOM.size())]
			for pt in 5:
				var ang: float = TAU * float(pt) / 5.0
				_ball(st, head + Vector3(cos(ang) * 0.031, 0.004, sin(ang) * 0.031),
					0.031, col, 0.62, 7, 4)
			_ball(st, head + Vector3(0, 0.016, 0), 0.019,
				col.darkened(0.22).lerp(Color("f2c14e"), 0.55), 0.7, 6, 3)
	# 两株"穗状"的（像薰衣草）：给花园一点高度差，不然一片矮墩墩
	for s2 in [-1.0, 1.0]:
		var base2 := Vector3(s2 * 0.300, 0.0, 0.325)
		_cyl(st, base2, 0.008, 0.005, 0.26, LEAF, 4)
		var spike: Color = [Color("9b7ad0"), Color("e88fa2")][0 if s2 < 0.0 else 1]
		for k in 5:
			_ball(st, base2 + Vector3(0, 0.155 + float(k) * 0.028, 0),
				0.030 - float(k) * 0.003, spike.lerp(Color.WHITE, 0.10 * float(k)),
				0.85, 6, 3)


static func _park(st: SurfaceTool, _rng: DeterministicRNG) -> void:
	_cyl(st, Vector3(0, 0, 0), 0.52, 0.50, 0.035, Color("94b571"), 14)
	# 两棵树
	for spec in [[Vector3(-0.16, 0.03, -0.12), 0.95], [Vector3(0.18, 0.03, 0.10), 0.80]]:
		var base: Vector3 = spec[0]
		var s: float = spec[1]
		_cyl(st, base, 0.035 * s, 0.028 * s, 0.46 * s, Color("7b5c42"), 7)
		var sf: float = float(s)
		_ball(st, base + Vector3(0, 0.58 * sf, 0), 0.24 * sf, LEAF, 0.85)
		_ball(st, base + Vector3(-0.10 * sf, 0.70 * sf, 0.06 * sf), 0.17 * sf, LEAF_L, 0.9)
		_ball(st, base + Vector3(0.11 * sf, 0.66 * sf, -0.05 * sf), 0.15 * sf, LEAF, 0.9)
	# 长椅
	_box(st, Vector3(0, 0.115, 0.28), Vector3(0.36, 0.030, 0.11), Color("a8814f"))
	_box(st, Vector3(0, 0.175, 0.335), Vector3(0.36, 0.075, 0.022), Color("a8814f"))
	for s2 in [-1.0, 1.0]:
		_box(st, Vector3(s2 * 0.14, 0.055, 0.28), Vector3(0.026, 0.11, 0.10), WOOD_D)


# --------------------------------------------------------------------------
# 五件"让它有意思一点"的东西
# --------------------------------------------------------------------------

## 复活节彩蛋：车一个蛋形，一圈一圈换颜色 —— 条纹是画上去的，不是贴的
static func _egg(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var hh := 0.24
	var rr := 0.145
	var bands := 12
	var seg := 14
	var cream := Color("f7f0df")
	var stripe_a := Color("e06b7d")
	var stripe_b := Color("6fb3a8")
	var stripe_c := Color("f2c14e")
	var rows: Array = []
	for b in bands + 1:
		var phi := lerpf(-PI * 0.5, PI * 0.5, float(b) / float(bands))
		# 蛋形：下半鼓、上半尖。cos 给半径，sin 给高度，再偏一点
		var rad: float = rr * cos(phi) * (1.0 - 0.20 * sin(phi))
		var yy: float = 0.020 + hh + hh * sin(phi)
		var row: Array = []
		for s in seg:
			var th := TAU * float(s) / float(seg)
			row.append(Vector3(cos(th) * rad, yy, sin(th) * rad))
		rows.append(row)

	for b in bands:
		var t := float(b) / float(bands)
		var c := cream
		# 两道腰箍 + 顶部一条金边，读作"画过的蛋"
		if b == 3 or b == 4:
			c = stripe_a
		elif b == 7:
			c = stripe_b
		elif b == 9:
			c = stripe_c
		if b % 2 == 0:
			c = c.lightened(0.035)
		var r0: Array = rows[b]
		var r1: Array = rows[b + 1]
		for s in seg:
			var s2: int = (s + 1) % seg
			var p00: Vector3 = r0[s]
			var p01: Vector3 = r0[s2]
			var p11: Vector3 = r1[s2]
			var p10: Vector3 = r1[s]
			if t < 0.05:
				continue
			_tri(st, p00, p01, p11, c)
			_tri(st, p00, p11, p10, c)
	# 底部一圈托草
	for i in 5:
		var a: float = TAU * float(i) / 5.0
		_ball(st, Vector3(cos(a) * 0.11, 0.020, sin(a) * 0.11), 0.040,
			LEAF.lerp(LEAF_L, rng.next_float()), 0.45, 6, 3)


## 圣诞树：冷杉三层 + 树干 + 一把小彩球 + 顶上那颗星
static func _xmas(st: SurfaceTool, rng: DeterministicRNG) -> void:
	_cyl(st, Vector3(0, 0, 0), 0.075, 0.060, 0.16, Color("6a4d34"), 8)
	var green := Color("3f6b4a")
	var green_l := Color("4f7f57")
	for i in 3:
		var base_y := 0.10 + float(i) * 0.22
		var rad := 0.34 - float(i) * 0.075
		var hgt := 0.40 - float(i) * 0.045
		_cyl(st, Vector3(0, base_y, 0), rad, 0.004, hgt,
			green.lerp(green_l, 0.25 * float(i)), 12)
	# 彩球：贴在锥面上
	var colors := [Color("d9474f"), Color("f2c14e"), Color("e0e6ea"),
		Color("6d9fd0"), Color("e08bb0")]
	for i in 14:
		var a: float = TAU * float(i) / 14.0 + rng.range_float(-0.2, 0.2)
		var t := rng.next_float()
		var yy: float = 0.16 + t * 0.62
		var level: int = clampi(int((yy - 0.10) / 0.22), 0, 2)
		var rad2: float = (0.34 - float(level) * 0.075) * (1.0 - \
			((yy - 0.10 - float(level) * 0.22) / (0.40 - float(level) * 0.045))) * 0.94 + 0.01
		_ball(st, Vector3(cos(a) * rad2, yy, sin(a) * rad2), 0.030,
			colors[i % colors.size()], 1.0, 7, 4)
	# 顶星：一颗小球 + 六道短芒（比两块交叉的方块更像星星）
	var star := Color("f6d05a")
	_ball(st, Vector3(0, 0.885, 0), 0.040, star.lightened(0.10), 1.0, 8, 5)
	var spikes := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.BACK,
		Vector3.FORWARD, Vector3(0, -1, 0)]
	for sp in spikes:
		var d: Vector3 = sp
		_strut(st, Vector3(0, 0.885, 0) + d * 0.020,
			Vector3(0, 0.885, 0) + d * 0.135, 0.016, star)


# --------------------------------------------------------------------------
# 圣诞树的小惊喜：红玫瑰海 / 洒满一格的情书 / 低空气球吊着情书 / 蜡烛钢琴
#
# 每样奖励拿到后都会一直装饰在树边（状态存在 Community.xmas_trees 里，退出重开也在）：
# 主界面 `_xmas_claim()` 领到哪一种，就把这棵树已经拿到的几样都摆出来。
# 位置全部用"格子局部坐标"（原点 = 格子中心，一格 1.15 宽）。
# --------------------------------------------------------------------------

## 钢琴摆在格子的右前角（镜头在 -Z 一侧，所以 -Z 是前面）
const XMAS_PIANO_X := 0.30
const XMAS_PIANO_Z := -0.31


## 琴顶上的 5 支蜡烛（底端位置，y 是琴顶托盘的上表面）
static func xmas_piano_candles() -> Array:
	var out: Array = []
	for k in 5:
		out.append(Vector3(XMAS_PIANO_X + (float(k) - 2.0) * 0.044,
			0.328, XMAS_PIANO_Z + 0.012))
	return out


## 地上的 5 支蜡烛（底端位置；避开树根和钢琴）
static func xmas_ground_candles() -> Array:
	return [
		Vector3(-0.44, 0.020, -0.18),
		Vector3(-0.34, 0.020, 0.34),
		Vector3(0.05, 0.020, -0.48),
		Vector3(-0.06, 0.020, 0.47),
		Vector3(-0.48, 0.020, 0.12),
	]


## 在圣诞树脚下生成一份奖励的摆设（每样各一个节点，已拿到的几样可以同时挂着）。
## `kind`: "roses" | "letters" | "balloons" | "piano"（"points" 没有摆设，只闪光加分）
static func build_xmas_reward(root: Node3D, city: GridCity, g: Vector2i,
		kind: String) -> Node3D:
	var node := Node3D.new()
	node.name = "XmasReward_%s" % kind
	node.position = city.world_pos(g)
	node.set_meta("grid", g)
	node.set_meta("kind", kind)
	root.add_child(node)
	var rng := DeterministicRNG.new(DeterministicRNG.hash_text(
		"xmas_reward_%s_%d_%d" % [kind, g.x, g.y]))
	match kind:
		"roses":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_xmas_roses(st, rng)
			_reward_mesh(node, st, "Roses", true)
		"letters":
			var st2 := SurfaceTool.new()
			st2.begin(Mesh.PRIMITIVE_TRIANGLES)
			_xmas_letters_ground(st2, rng)
			_reward_mesh(node, st2, "Letters", true)
		"balloons":
			_xmas_letter_balloons(node, rng)
		"piano":
			var st3 := SurfaceTool.new()
			st3.begin(Mesh.PRIMITIVE_TRIANGLES)
			_xmas_piano(st3)
			_reward_mesh(node, st3, "Piano", false)
			_xmas_candles(node)
		_:
			pass
	return node


static func _reward_mesh(parent: Node3D, st: SurfaceTool, nm: String,
		no_shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = st.commit()
	mi.material_override = GhibliStyle.decor_material()
	mi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if no_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	parent.add_child(mi, true)
	return mi


## 绕 Y 轴转过 yaw 的小盒子（散落的情书、叠起来的信封要用）
static func _box_yaw(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float,
		col: Color) -> void:
	var h := size * 0.5
	var raw := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var cy := cos(yaw)
	var sy := sin(yaw)
	var p: Array = []
	for v in raw:
		var q: Vector3 = v
		p.append(center + Vector3(q.x * cy + q.z * sy, q.y, -q.x * sy + q.z * cy))
	_quad(st, p[4], p[5], p[6], p[7], col)
	_quad(st, p[1], p[0], p[2], p[3], col)
	_quad(st, p[5], p[1], p[2], p[6], col)
	_quad(st, p[0], p[4], p[7], p[3], col)
	_quad(st, p[3], p[7], p[6], p[2], col)
	_quad(st, p[0], p[1], p[5], p[4], col)


## 平贴在纸面上的小爱心（两颗圆瓣 + 一个尖角），情书的封蜡 / 爱心贴纸
static func _xmas_heart(st: SurfaceTool, c: Vector3, r: float, yaw: float,
		col: Color) -> void:
	var rt := Vector3(cos(yaw), 0.0, -sin(yaw))
	var fw := Vector3(sin(yaw), 0.0, cos(yaw))
	_ball(st, c + rt * (r * 0.42) + fw * (r * 0.16), r * 0.42, col, 0.5, 6, 3)
	_ball(st, c - rt * (r * 0.42) + fw * (r * 0.16), r * 0.42, col, 0.5, 6, 3)
	var a := c - rt * r * 0.76 + fw * (r * 0.42) + Vector3(0, 0.003, 0)
	var b := c + rt * r * 0.76 + fw * (r * 0.42) + Vector3(0, 0.003, 0)
	var tip := c + fw * (r * 1.34) + Vector3(0, 0.003, 0)
	_tri(st, a, b, tip, col)
	_tri(st, b, a, tip, col)


## 红玫瑰海：把圣诞树这一格铺得满满当当
static func _xmas_roses(st: SurfaceTool, rng: DeterministicRNG) -> void:
	# 叶丛底：深绿圆片 + 一团团叶子，边缘也铺到格子边上
	_disc_flat(st, Vector3(0, 0.024, 0), 0.555, Color("44703f"), 20)
	for i in 30:
		var a := rng.range_float(0.0, TAU)
		var rr := sqrt(rng.next_float()) * 0.47
		var p := Vector3(cos(a) * rr, 0.045 + rng.range_float(0.0, 0.018),
			sin(a) * rr)
		var lc := Color("55884a").lerp(Color("6f9f5d"), rng.next_float())
		_ball_scaled(st, p, Vector3(rng.range_float(0.075, 0.115), 0.024,
			rng.range_float(0.065, 0.105)), lc, 7, 3)
	# 花头：6×6 格点 + 抖动，每格都有一朵，一朵挨一朵
	var cols := [Color("c8393f"), Color("d94a52"), Color("e2535c"),
		Color("b8303a"), Color("ec7f86"), Color("d03b45")]
	var n := 6
	for ix in n:
		for iz in n:
			var fx := (float(ix) + 0.5) / float(n) * 2.0 - 1.0
			var fz := (float(iz) + 0.5) / float(n) * 2.0 - 1.0
			var x := fx * 0.46 + rng.range_float(-0.035, 0.035)
			var z := fz * 0.46 + rng.range_float(-0.035, 0.035)
			var r := rng.range_float(0.052, 0.072)
			var c: Color = cols[rng.range_int(0, cols.size())]
			var yy := rng.range_float(0.070, 0.098)
			# 外圈花瓣 + 中心深一层的花心
			_ball(st, Vector3(x, yy, z), r, c, 0.78, 7, 4)
			_ball(st, Vector3(x, yy + r * 0.48, z), r * 0.50,
				c.darkened(0.24), 1.0, 6, 3)
			_ball(st, Vector3(x, yy + r * 0.72, z), r * 0.22,
				Color("f6c9a8"), 1.0, 5, 3)


## 洒满一格的情书：满地信封，每个都贴着红爱心
static func _xmas_letters_ground(st: SurfaceTool, rng: DeterministicRNG) -> void:
	# 底下一层浅粉信纸色，让整格看起来"铺满了信"
	_disc_flat(st, Vector3(0, 0.024, 0), 0.555, Color("ead8c6"), 20)
	for i in 30:
		var a := rng.range_float(0.0, TAU)
		var rr := sqrt(rng.next_float()) * 0.46
		var x := cos(a) * rr
		var z := sin(a) * rr
		var w := rng.range_float(0.135, 0.175)
		var d := rng.range_float(0.092, 0.115)
		var yaw := rng.range_float(-PI, PI)
		var paper := Color("fbf4e6").lerp(Color("f7d9dc"), rng.next_float())
		var yy := 0.034 + rng.range_float(0.0, 0.022)
		_box_yaw(st, Vector3(x, yy, z), Vector3(w, 0.010, d), yaw, paper)
		# 信封口的折线 + 封蜡小红心
		_box_yaw(st, Vector3(x, yy + 0.006, z), Vector3(w * 0.74, 0.004, 0.011),
			yaw, paper.darkened(0.14))
		_xmas_heart(st, Vector3(x, yy + 0.012, z), 0.024, yaw,
			Color("d94a5a"))
		# 偶尔再撒一颗小点的爱心在信封角上
		if i % 3 == 0:
			_xmas_heart(st, Vector3(x + 0.030, yy + 0.011, z - 0.022), 0.014,
				yaw + 0.5, Color("ea7a86"))


## 悬在低空的气球，每个下面挂着一沓情书
static func _xmas_letter_balloons(parent: Node3D, rng: DeterministicRNG) -> void:
	var bob: Script = load("res://scripts/rendering/decor_bob.gd")
	var specs := [
		{"pos": Vector3(-0.31, 0.58, -0.04), "col": Color("e0525e"), "s": 1.00},
		{"pos": Vector3(0.33, 0.72, 0.12), "col": Color("f2a0b0"), "s": 0.90},
		{"pos": Vector3(-0.02, 0.86, 0.30), "col": Color("f6efe0"), "s": 0.96},
	]
	for si in specs.size():
		var sp: Dictionary = specs[si]
		var col: Color = sp["col"]
		var r: float = 0.112 * float(sp["s"])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# 气球本体：上大下小的一颗水滴；结在下面
		var by := 0.26
		_ball_scaled(st, Vector3(0, by, 0), Vector3(r, r * 1.18, r), col, 11, 6)
		_ball(st, Vector3(0, by - r * 1.05, 0), 0.026, col.darkened(0.28),
			1.0, 6, 4)
		# 高光：气球才有"鼓起来"的感觉
		_ball_scaled(st, Vector3(-r * 0.36, by + r * 0.48, -r * 0.66),
			Vector3(r * 0.26, r * 0.34, r * 0.18), Color(1, 1, 1, 1), 6, 4)
		# 悬线
		_strut(st, Vector3(0, by - r * 1.16, 0), Vector3(0, 0.075, 0), 0.0045,
			Color("8a6f54"))
		# 一沓情书：三层小信封叠着，最上面贴着红心
		var paper := Color("fbf3e3")
		for k in 3:
			var yy := 0.024 + float(k) * 0.017
			var yaw := 0.22 * float(k - 1)
			_box_yaw(st, Vector3(0.010 * float(k - 1), yy, 0.0),
				Vector3(0.150, 0.010, 0.105), yaw, paper.darkened(0.05 * float(k)))
		_box_yaw(st, Vector3(0, 0.070, 0), Vector3(0.125, 0.005, 0.013),
			0.22, paper.darkened(0.20))
		_xmas_heart(st, Vector3(0.002, 0.076, 0), 0.024, 0.22, Color("d94a5a"))
		# 捆信的红丝带
		_strut(st, Vector3(-0.045, 0.060, 0), Vector3(0.045, 0.060, 0), 0.007,
			Color("d94a5a"))
		var mi := _reward_mesh(parent, st, "Balloon", false)
		mi.position = sp["pos"]
		if bob != null:
			mi.set_script(bob)
			mi.set("amp", 0.040)
			mi.set("speed", 0.78 + 0.16 * float(si))


## 一架立式钢琴 + 琴顶与地上的蜡烛（蜡体烘进主体网格，火苗/光晕另挂）
static func _xmas_piano(st: SurfaceTool) -> void:
	var cx := XMAS_PIANO_X
	var cz := XMAS_PIANO_Z
	var wood := Color("2e2930")
	var wood_l := Color("463c46")
	var wood_d := Color("211c22")
	var ivory := Color("fbf5e6")
	var ink := Color("2a2520")
	var gold := Color("d8b25a")
	# 四条琴腿
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(st, Vector3(cx + sx * 0.118, 0.072, cz + sz * 0.070),
				Vector3(0.026, 0.145, 0.026), wood_d)
			_ball(st, Vector3(cx + sx * 0.118, 0.012, cz + sz * 0.070), 0.020,
				gold, 0.8, 6, 3)
	# 琴身
	_box(st, Vector3(cx, 0.215, cz), Vector3(0.335, 0.160, 0.205), wood)
	# 顶盖（亮一点点的一层盖板）+ 盖子前缘的金线
	_box(st, Vector3(cx - 0.008, 0.304, cz + 0.008), Vector3(0.362, 0.022, 0.238),
		wood_l)
	_box(st, Vector3(cx, 0.148, cz - 0.108), Vector3(0.335, 0.012, 0.014), gold)
	# 键盘：白键条 + 一排黑键
	_box(st, Vector3(cx + 0.015, 0.205, cz - 0.112), Vector3(0.250, 0.044, 0.038),
		ivory)
	for k in 5:
		_box(st, Vector3(cx - 0.055 + float(k) * 0.043, 0.214, cz - 0.133),
			Vector3(0.018, 0.016, 0.020), ink)
	# 琴顶放蜡烛的小托盘
	_box(st, Vector3(cx - 0.008, 0.320, cz + 0.010), Vector3(0.285, 0.010, 0.100),
		wood_d)
	# 蜡体：琴顶 5 支 + 地上 5 支
	for p in xmas_piano_candles():
		var c: Vector3 = p
		_cyl(st, c, 0.013, 0.012, 0.050, Color("fbf1dc"), 7)
		_ball(st, c + Vector3(0, 0.055, 0), 0.012, Color("fff6df"), 1.2, 5, 3)
	for p2 in xmas_ground_candles():
		var c2: Vector3 = p2
		_disc_flat(st, Vector3(c2.x, c2.y, c2.z), 0.040, Color("f2e2c2"), 10)
		_cyl(st, c2, 0.016, 0.014, 0.062, Color("fbf1dc"), 7)
		# 蜡泪：一小圈滴在烛根
		_ball(st, c2 + Vector3(0.010, 0.010, 0.004), 0.013, Color("f2e2c2"),
			0.5, 6, 3)


## 蜡烛的火焰 + 加色光晕（不依赖昼夜：火苗永远亮着）
static func _xmas_candles(parent: Node3D) -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.86, 0.42)
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.vertex_color_use_as_albedo = true
	halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo_mat.albedo_color = Color(1, 1, 1, 0.78)
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.014
	flame_mesh.height = 0.040
	flame_mesh.radial_segments = 8
	flame_mesh.rings = 4
	var halo_mesh := GhibliStyle.glow_patch(0.060, 0.072, "xy",
		Color(1.0, 0.74, 0.38, 0.80), 12)
	var spots: Array = []
	for p in xmas_piano_candles():
		spots.append((p as Vector3) + Vector3(0, 0.070, 0))
	for p2 in xmas_ground_candles():
		spots.append((p2 as Vector3) + Vector3(0, 0.082, 0))
	for at in spots:
		var f := MeshInstance3D.new()
		f.name = "Flame"
		f.mesh = flame_mesh
		f.position = at
		f.material_override = flame_mat
		f.cast_shadow = off
		parent.add_child(f, true)
		var halo := MeshInstance3D.new()
		halo.name = "FlameGlow"
		halo.mesh = halo_mesh
		halo.position = at
		halo.material_override = halo_mat
		halo.cast_shadow = off
		parent.add_child(halo, true)


## 矮人小屋：圆滚滚的土墙 + 长草的屋顶 + 一扇拱门 + 歪烟囱
static func _dwarf(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var wall := Color("e9dcc2")
	var roof := Color("6f8f56")
	_cyl(st, Vector3(0, 0, 0), 0.30, 0.31, 0.30, wall, 16)
	# 屋顶：压扁的半球，往下扣住墙顶
	_ball_scaled(st, Vector3(0, 0.30, 0), Vector3(0.355, 0.255, 0.355), roof, 16, 7)
	# 屋顶上的草：贴着圆顶长，别做成一堆飘着的绿块
	for i in 7:
		var a: float = TAU * float(i) / 7.0 + 0.3
		var rr := 0.155 + 0.055 * float(i % 3)
		_ball(st, Vector3(cos(a) * rr, 0.505 - rr * 0.22, sin(a) * rr), 0.032,
			Color("8fb571"), 1.2, 5, 3)
	# 拱门：方门 + 半圆门头
	_box(st, Vector3(0, 0.072, -0.302), Vector3(0.17, 0.145, 0.03), Color("8a5b3d"))
	_ball(st, Vector3(0, 0.145, -0.303), 0.085, Color("8a5b3d"), 1.0, 12, 6)
	_ball(st, Vector3(0.045, 0.098, -0.320), 0.014, Color("e8c46a"), 1.0, 6, 4)
	# 两扇圆窗（带一圈深色窗框，不然远看就是墙上一块奶油色斑）
	for s in [-1.0, 1.0]:
		_cyl(st, Vector3(s * 0.175, 0.215, -0.262), 0.050, 0.050, 0.010,
			Color("6b4a34"), 12)
		_cyl(st, Vector3(s * 0.175, 0.218, -0.270), 0.038, 0.038, 0.010,
			Color("f7e4ab"), 12)
	# 烟囱：从圆顶偏后冒出来的一小截（原来是一根斜杆顶着方块，远看像骰子）
	_box(st, Vector3(0.105, 0.520, 0.030), Vector3(0.078, 0.135, 0.078),
		Color("b9b2a4"))
	_box(st, Vector3(0.105, 0.592, 0.030), Vector3(0.094, 0.020, 0.094),
		Color("9c9486"))
	# 门口两块踏石
	for i in 2:
		_box(st, Vector3(0, 0.012, -0.36 - float(i) * 0.075),
			Vector3(0.16 - float(i) * 0.03, 0.022, 0.07), STONE)


## 矮人小屋的窗光。
## 小屋整间是一张烘焙成顶点色的网格，要让它夜里"亮"只能另挂发光件 ——
## 做法跟路灯一样：一颗小灯球 + 一圈贴着墙的光晕 + 门前地上一片暖光。
static func _dwarf_lights(parent: Node3D) -> void:
	var mat := GhibliStyle.light_pool_material()
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in [-1.0, 1.0]:
		var at := Vector3(s * 0.175, 0.218, -0.298)
		var bulb := SphereMesh.new()
		bulb.radius = 0.037
		bulb.height = 0.074
		bulb.radial_segments = 12
		var bi := MeshInstance3D.new()
		bi.mesh = bulb
		bi.position = at
		bi.material_override = GhibliStyle.glow(Color("ffe9b0"))
		bi.cast_shadow = off
		parent.add_child(bi)

		var halo := MeshInstance3D.new()
		halo.mesh = GhibliStyle.glow_patch(0.112, 0.112, "xy",
			Color(1.0, 0.84, 0.54, 0.90), 14, true)
		halo.position = at + Vector3(0, 0, -0.014)
		halo.quaternion = GhibliStyle.face_quat(Vector3(0, 0, -1))
		halo.material_override = mat
		halo.cast_shadow = off
		parent.add_child(halo)

	var pool := MeshInstance3D.new()
	pool.mesh = GhibliStyle.glow_patch(0.30, 0.26, "xz",
		Color(1.0, 0.82, 0.52, 0.58), 16)
	pool.position = Vector3(0, 0.017, -0.34)
	pool.material_override = mat
	pool.cast_shadow = off
	parent.add_child(pool)


## 飞艇身上两盏小灯：挂在**吊舱（船舱）的前后两端**。
##
## 吊舱在气囊下面（局部 y≈0.94，x 从 -0.19 到 0.15）。灯座是一小截
## 横着的小铜管，灯球再接在管口 —— 直接贴一颗发光球的话，远看像
## "舱壁上粘了两只萤火虫"，有灯座才读得出"灯"。
## 高度压在舱顶稍下（0.966）：气囊的肚子在 1.005 以上，灯不会被壳吞掉。
static func _airship_lamps(parent: Node3D) -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo_mat := GhibliStyle.billboard_glow_material()
	for s in [-1.0, 1.0]:
		var at := Vector3(s * 0.198, 0.948, 0.0)
		# 灯座：横着的短铜管，把灯接到舱壁上
		var socket := CylinderMesh.new()
		socket.top_radius = 0.026
		socket.bottom_radius = 0.032
		socket.height = 0.060
		socket.radial_segments = 10
		var si := MeshInstance3D.new()
		si.mesh = socket
		si.rotation = Vector3(0, 0, PI * 0.5 * s)
		si.position = at - Vector3(s * 0.034, 0, 0)
		si.material_override = GhibliStyle.flat(Color("7c6440"))
		si.cast_shadow = off
		parent.add_child(si)

		var bulb := SphereMesh.new()
		bulb.radius = 0.034
		bulb.height = 0.068
		bulb.radial_segments = 12
		bulb.rings = 6
		var bi := MeshInstance3D.new()
		bi.mesh = bulb
		bi.position = at
		bi.material_override = GhibliStyle.glow(Color("ffe4ad"))
		bi.cast_shadow = off
		parent.add_child(bi)

		var halo := MeshInstance3D.new()
		halo.mesh = GhibliStyle.glow_patch(0.145, 0.145, "xy",
			Color(1.0, 0.84, 0.52, 0.85), 14)
		halo.position = at
		halo.material_override = halo_mat
		halo.cast_shadow = off
		parent.add_child(halo)


## 每帧把飞艇挪到该在的地方：绕"家"慢慢漂一圈，高度永远在楼顶之上。
## `secs` 取绝对时间（Time.get_ticks_msec 换算），于是写完一条心事重建
## 场景时它不会突然跳回圆圈起点。
static func tick_airship(node: Node3D, city: GridCity, secs: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var home: Vector3 = node.get_meta("home", Vector3.ZERO)
	var ph: float = float(node.get_meta("phase", 0.0))
	var a: float = ph + secs * TAU / AIRSHIP_PERIOD
	var p := home + Vector3(cos(a) * AIRSHIP_DRIFT, 0.0, sin(a) * AIRSHIP_DRIFT * 0.74)
	var hx: float = city.paper_half_x() - 0.9
	var hz: float = city.paper_half_z() - 0.9
	p.x = clampf(p.x, -hx, hx)
	p.z = clampf(p.z, -hz, hz)
	# 肚皮高度 = max(最低高度, 脚下最高的楼顶 + 余量)。楼再高也只是从旁边飘过。
	var belly := maxf(AIRSHIP_MIN_ALT, _skyline(city, p) + AIRSHIP_CLEAR)
	node.position = Vector3(p.x, belly - AIRSHIP_BELLY + sin(secs * 1.1 + ph) * 0.07, p.z)
	# 船头（局部 +X）对着前进方向
	node.rotation.y = atan2(-cos(a) * 0.74, -sin(a))


## 飞艇脚下这几格最高的楼顶（含屋顶）。没有房子就是 0。
static func _skyline(city: GridCity, p: Vector3) -> float:
	var best := 0.0
	var g0 := city.world_to_grid(p)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var g: Vector2i = g0 + Vector2i(dx, dz)
			if not city.cells.has(g):
				continue
			var c := city.world_pos(g)
			# 只算真正在它身子底下的那几格
			if Vector2(c.x - p.x, c.z - p.z).length() > GridCity.CELL * 1.85:
				continue
			best = maxf(best, float(int(city.cells[g]["layers"])) * GridCity.FLOOR_H + 0.62)
	return best


## 大榕树：粗干 + 板根 + 一大片伞盖 + 垂到地上的气根
static func _banyan(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var bark := Color("8b7154")
	var bark_d := Color("6d573f")
	# 主干（放大两倍以后 9 段的棱太显眼，加到 14）
	_cyl(st, Vector3.ZERO, 0.150, 0.112, 0.52, bark, 14)
	# 板根：七条从树干爬到地面
	for i in 7:
		var a: float = TAU * float(i) / 7.0 + 0.35
		_strut(st, Vector3(cos(a) * 0.12, 0.24, sin(a) * 0.12),
			Vector3(cos(a) * 0.40, 0.006, sin(a) * 0.40), 0.046, bark_d)
	# 主枝：斜撑进树冠，让这把"伞"有来处
	for i in 3:
		var a2: float = TAU * float(i) / 3.0 + 0.95
		_strut(st, Vector3(cos(a2) * 0.05, 0.46, sin(a2) * 0.05),
			Vector3(cos(a2) * 0.24, 0.70, sin(a2) * 0.24), 0.040, bark)
	# 伞盖：七八团压在一起。原来是一整团大球，放大以后就是一个绿气球 ——
	# 现在靠团块之间的高低错落撑出树冠的起伏。
	var can := Color("5c8656")
	var lumps := [
		[Vector3(0.00, 0.80, 0.00), Vector3(0.42, 0.200, 0.42), 0.00],
		[Vector3(-0.30, 0.80, 0.12), Vector3(0.29, 0.150, 0.27), 0.10],
		[Vector3(0.31, 0.78, -0.10), Vector3(0.27, 0.145, 0.26), 0.05],
		[Vector3(0.05, 0.76, 0.30), Vector3(0.26, 0.135, 0.24), -0.06],
		[Vector3(-0.10, 0.76, -0.31), Vector3(0.25, 0.130, 0.24), -0.12],
		[Vector3(0.20, 0.93, 0.16), Vector3(0.20, 0.105, 0.19), 0.08],
		[Vector3(-0.23, 0.93, -0.13), Vector3(0.18, 0.098, 0.17), 0.02],
		[Vector3(0.00, 0.64, 0.00), Vector3(0.33, 0.105, 0.33), -0.20],
	]
	for l in lumps:
		var c: Vector3 = l[0]
		var rad: Vector3 = l[1]
		var sh := float(l[2])
		var col: Color = can
		if sh > 0.001:
			col = can.lightened(sh)
		elif sh < -0.001:
			col = can.darkened(-sh)
		_ball_scaled(st, c, rad, col, 16, 8)
	# 气根：从伞盖底下垂到地上（有的只垂一半）。分两段变细 ——
	# 整根等粗的圆柱从上面看就是"桌腿"，不是气根。
	for i in 12:
		var a3: float = TAU * float(i) / 12.0 + rng.range_float(-0.12, 0.12)
		var rr := rng.range_float(0.22, 0.34)
		var top := Vector3(cos(a3) * rr, rng.range_float(0.58, 0.66), sin(a3) * rr)
		var foot := Vector3(cos(a3) * (rr + 0.10), 0.015, sin(a3) * (rr + 0.10))
		if i % 3 == 0:
			foot.y = 0.28        # 三分之一只垂一半
		var mid := top.lerp(foot, 0.55)
		mid += Vector3(rng.range_float(-0.02, 0.02), 0, rng.range_float(-0.02, 0.02))
		var thick := rng.range_float(0.009, 0.014)
		_strut(st, top, mid, thick, bark_d.lightened(0.12))
		_strut(st, mid, foot, thick * 0.7, bark_d.lightened(0.16))


## 小月球：一颗落在草地上的月亮，周围一圈淡淡的光
static func _moon(st: SurfaceTool, rng: DeterministicRNG) -> void:
	# 地上的光斑
	_cyl(st, Vector3(0, 0.004, 0), 0.40, 0.40, 0.006,
		Color("efe6c6").lerp(Color("e9e0c0"), 0.5), 18)
	var ctr := Vector3(0, 0.26, 0)
	# 月面：偏冷一点的白，单色不刷渐变（否则一圈一圈像沙滩球）
	var surface := Color("e6e0cd")
	_ball_scaled(st, ctr, Vector3(0.255, 0.255, 0.255), surface, 26, 14, true)
	# 陨石坑：贴在球面上的灰色圆片，不凸出、只有颜色差
	var pit := Color("b8b29e")
	var dirs := [
		Vector3(0.30, 0.92, 0.24), Vector3(-0.42, 0.86, 0.28),
		Vector3(0.08, 0.97, -0.22), Vector3(0.46, 0.84, -0.30),
		Vector3(-0.24, 0.88, -0.40), Vector3(-0.52, 0.82, 0.30),
	]
	for i in dirs.size():
		var n: Vector3 = (dirs[i] as Vector3).normalized()
		_disc_on(st, ctr + n * 0.2545, n, 0.044 + 0.013 * float(i % 3),
			pit.lerp(surface, 0.12), 12)
	# 一株从月亮边上长出来的小草（"落在草地上"的线索）
	for i in 3:
		var a2: float = TAU * float(i) / 3.0 + 0.7
		_ball(st, Vector3(cos(a2) * 0.31, 0.03, sin(a2) * 0.31), 0.033,
			LEAF.lerp(LEAF_L, rng.next_float()), 1.3, 5, 3)


static func _windmill(st: SurfaceTool) -> void:
	_cyl(st, Vector3(0, 0, 0), 0.25, 0.15, 0.86, Color("e6ddc7"), 12)
	_cyl(st, Vector3(0, 0.86, 0), 0.18, 0.02, 0.30, Color("b06a4a"), 12)
	# 门和窗
	_box(st, Vector3(0, 0.13, -0.235), Vector3(0.13, 0.24, 0.05), WOOD_D)
	_box(st, Vector3(0, 0.50, -0.20), Vector3(0.09, 0.10, 0.05), Color("f0dda6"))
	# 底座一圈
	_cyl(st, Vector3(0, 0, 0), 0.28, 0.27, 0.06, STONE, 12)


static func _blades(st: SurfaceTool, _rng: DeterministicRNG) -> void:
	for i in 4:
		var a: float = TAU * float(i) / 4.0
		var dir := Vector3(cos(a), sin(a), 0)
		var mid := dir * 0.22
		# 一条臂 + 一块布，两者都绕 Z 轴转到该叶片的角度
		_box_rot(st, mid, Vector3(0.42, 0.020, 0.010), Color("f4ecd8"), a)
		_box_rot(st, mid + dir.cross(Vector3.BACK).normalized() * 0.006
			+ Vector3(cos(a + PI * 0.5), sin(a + PI * 0.5), 0) * 0.075,
			Vector3(0.34, 0.145, 0.008), Color("f7f1e2"), a)
	# 中心毂
	_ball(st, Vector3.ZERO, 0.055, WOOD_D, 1.0)


static func _fountain(st: SurfaceTool) -> void:
	# 池壁做成真正的圆环 —— 用实心圆柱的话，水面会被整个埋进石头里，
	# 看起来就是一个水泥墩子，完全没有"水"的意思。
	_cyl(st, Vector3(0, 0, 0), 0.47, 0.47, 0.020, STONE_D, 18)
	_ring(st, Vector3(0, 0.018, 0), 0.46, 0.37, 0.175, STONE, 18)
	# 水面：落在池壁内，比池沿低一点
	_cyl(st, Vector3(0, 0.130, 0), 0.372, 0.372, 0.012, Color("9fc6cb"), 18)
	# 中柱
	_cyl(st, Vector3(0, 0.140, 0), 0.086, 0.070, 0.320, STONE, 10)
	# 上盘
	_cyl(st, Vector3(0, 0.455, 0), 0.240, 0.200, 0.055, STONE, 16)
	_cyl(st, Vector3(0, 0.508, 0), 0.200, 0.180, 0.012, Color("9fc6cb"), 16)
	# 水柱 + 水花
	_cyl(st, Vector3(0, 0.515, 0), 0.032, 0.020, 0.175, Color("cfe3e2"), 8)
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		_ball(st, Vector3(cos(a) * 0.086, 0.676, sin(a) * 0.086), 0.024,
			Color("dceceb"), 1.0, 8, 4)


static func _statue(st: SurfaceTool) -> void:
	_box(st, Vector3(0, 0.10, 0), Vector3(0.42, 0.20, 0.42), STONE)
	_box(st, Vector3(0, 0.22, 0), Vector3(0.32, 0.06, 0.32), STONE_D)
	var bronze := Color("8f9e93")
	_box(st, Vector3(-0.05, 0.40, 0), Vector3(0.09, 0.32, 0.09), bronze)
	_box(st, Vector3(0.06, 0.40, 0), Vector3(0.09, 0.32, 0.09), bronze)
	_box(st, Vector3(0, 0.62, 0), Vector3(0.17, 0.24, 0.13), bronze)
	_ball(st, Vector3(0, 0.80, 0), 0.085, bronze, 1.05)
	for s in [-1.0, 1.0]:
		_box(st, Vector3(s * 0.13, 0.66, 0.02), Vector3(0.055, 0.22, 0.055), bronze)
	# 一只举起来的手
	_box(st, Vector3(0.16, 0.86, 0.02), Vector3(0.05, 0.16, 0.05), bronze)


static func _balloon(st: SurfaceTool) -> void:
	# 气囊
	_ball(st, Vector3(0, 1.16, 0), 0.40, Color("d9765f"), 1.15)
	_ball(st, Vector3(0, 1.40, 0), 0.26, Color("f0c86a"), 0.85)
	# 腰环
	_cyl(st, Vector3(0, 1.10, 0), 0.405, 0.405, 0.035, Color("f4ead2"), 16)
	# 篮子
	_box(st, Vector3(0, 0.44, 0), Vector3(0.22, 0.17, 0.22), Color("a8814f"))
	_box(st, Vector3(0, 0.53, 0), Vector3(0.24, 0.03, 0.24), WOOD_D)
	# 四根绳
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + PI * 0.25
		var p0 := Vector3(cos(a) * 0.11, 0.52, sin(a) * 0.11)
		var p1 := Vector3(cos(a) * 0.20, 1.02, sin(a) * 0.20)
		_strut(st, p0, p1, 0.012, Color("e8e0cc"))
	# 地绳 + 木桩：整件放大一倍以后，篮子会离地 0.88 ——
	# 没有这根绳子，它读起来就成了"已经飞走的气球"，不再是被拴住的那一个
	_strut(st, Vector3(0, 0.355, 0), Vector3(0, 0.02, 0), 0.009, Color("e8e0cc"))
	_box(st, Vector3(0, 0.014, 0), Vector3(0.070, 0.028, 0.070), WOOD_D)


## 蘑菇小屋：一朵大蘑菇长成了一间屋子。
##
## 原来是"蘑菇上贴了一扇门"——远看还是蘑菇。现在把柄做成墙、把伞盖压成屋顶，
## 再加圆窗、台阶、门口一盏小灯：远远看过去先是一间小屋，然后才是蘑菇。
## 一格三间：三间小屋挤在**同一格**里（买一次 = 一格三间，仍然只占一格）。
## 尺寸收到 0.6~0.86、位置错开一点 —— 三间并排也出不了这一格（半格 0.575）。
## 第三间（最靠镜头那间）由 build 单独挂成子节点，只有它会跑。
const FAIRY_HUTS := [
	{"o": Vector3(-0.300, 0.0, 0.300), "s": 0.66, "y": 0.34},
	{"o": Vector3(0.300, 0.0, -0.300), "s": 0.66, "y": -0.34},
	{"o": Vector3(0.0, 0.0, 0.0), "s": 0.72, "y": 0.0},
]
## 三扇窗（小屋本地坐标：位置 + 朝外的法线）
const HUT_WINDOWS := [
	{"c": Vector3(0.0, 0.234, -0.140), "n": Vector3(0, 0, -1)},
	{"c": Vector3(0.148, 0.226, 0.0), "n": Vector3(1, 0, 0)},
	{"c": Vector3(-0.148, 0.226, 0.0), "n": Vector3(-1, 0, 0)},
]


static func _hut_xf(h: Dictionary) -> Transform3D:
	var s := float(h["s"])
	var b := Basis(Vector3.UP, float(h["y"])).scaled(Vector3.ONE * s)
	return Transform3D(b, h["o"] as Vector3)


## 三间小屋：两间直接烘焙进这件装饰的网格，第三间留给 _attach_fairy_runner。
static func _fairy(st: SurfaceTool, _rng: DeterministicRNG) -> void:
	for i in 2:
		var hs := SurfaceTool.new()
		hs.begin(Mesh.PRIMITIVE_TRIANGLES)
		_fairy_hut(hs)
		st.append_from(hs.commit(), 0, _hut_xf(FAIRY_HUTS[i]))


## 会跑的那一间：单独的 MeshInstance3D，灯也挂在它身上（跑起来灯跟着走）。
static func _attach_fairy_runner(mi: Node3D) -> void:
	var h: Dictionary = FAIRY_HUTS[2]
	var hs := SurfaceTool.new()
	hs.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fairy_hut(hs)
	var rm := MeshInstance3D.new()
	rm.name = "Runner"
	rm.mesh = hs.commit()
	rm.material_override = GhibliStyle.decor_material()
	rm.position = h["o"] as Vector3
	rm.scale = Vector3.ONE * float(h["s"])
	mi.add_child(rm)
	_hut_bulbs(rm, Transform3D.IDENTITY, 1.0)
	rm.set_script(preload("res://scripts/rendering/decor_walk.gd"))


## 一间蘑菇小屋的形体（原点在脚下，门朝 -Z）
static func _fairy_hut(st: SurfaceTool) -> void:
	var wall := Color("f4ebd8")
	var wall_d := Color("ddcfb4")
	var cap := Color("c9605a")
	var cap_d := Color("a84a48")
	var spot := Color("f8f2e4")
	var wood := Color("7a5238")
	var wood_d := Color("5f3e2a")
	var warm := Color("f7dfa6")

	# 门口一块薄石阶
	_cyl(st, Vector3(0, 0.0, 0), 0.225, 0.215, 0.026, Color("b8b0a0"), 14)

	# 蘑菇柄 = 屋身。要高一点：柄太短的话，伞盖一扣下来就只剩一朵蘑菇，
	# 门和窗全被盖住 —— 那不是"小屋"。
	_cyl(st, Vector3(0, 0.024, 0), 0.152, 0.135, 0.396, wall, 14)
	# 墙根一圈深一点的"泥"：不然白墙会像浮在石阶上
	_cyl(st, Vector3(0, 0.024, 0), 0.160, 0.155, 0.034, wall_d, 14)

	# 伞盖 = 屋顶：压扁的球，边沿伸出墙外一圈（中心抬到 0.46，压扁到 0.175）
	_ball_scaled(st, Vector3(0, 0.460, 0), Vector3(0.300, 0.175, 0.300), cap, 18, 9)
	# 盖沿：一圈薄薄的深色，把"屋顶"和"墙"分开
	_cyl(st, Vector3(0, 0.300, 0), 0.312, 0.292, 0.030, cap_d, 16)

	# 白点：贴着伞盖的表面长，不是飘在屋顶上
	var dots := [
		{"dir": Vector3(0.30, 0.90, -0.30), "r": 0.042},
		{"dir": Vector3(-0.52, 0.78, -0.24), "r": 0.036},
		{"dir": Vector3(0.16, 0.82, 0.56), "r": 0.040},
		{"dir": Vector3(-0.28, 0.72, 0.52), "r": 0.032},
		{"dir": Vector3(0.62, 0.68, 0.28), "r": 0.030},
		{"dir": Vector3(-0.66, 0.62, -0.06), "r": 0.028},
	]
	for dot in dots:
		var nd: Vector3 = (dot["dir"] as Vector3).normalized()
		var p := Vector3(0, 0.460, 0) + Vector3(
			nd.x * 0.300, nd.y * 0.175, nd.z * 0.300) * 0.94
		_ball_scaled(st, p, Vector3(float(dot["r"]), float(dot["r"]) * 0.55,
			float(dot["r"])), spot, 8, 5)

	# 门：方门 + 半圆门头，朝 -Z（镜头这一侧）
	_box(st, Vector3(0, 0.100, -0.146), Vector3(0.108, 0.190, 0.018), wood)
	_ball(st, Vector3(0, 0.198, -0.147), 0.056, wood, 1.0, 12, 6)
	_box(st, Vector3(0, 0.006, -0.152), Vector3(0.124, 0.012, 0.026), wood_d)
	# 门把
	_ball(st, Vector3(0.034, 0.100, -0.160), 0.009, Color("e2c072"), 1.0, 6, 4)

	# 正面一扇圆窗（在门上方），侧面各一扇 —— 门和窗都贴着墙，
	# 不做"浮在墙上的一块板"：窗框只比墙面厚一公分
	var win := [
		{"c": Vector3(0, 0.234, -0.140), "n": Vector3(0, 0, -1)},
		{"c": Vector3(0.140, 0.226, 0.0), "n": Vector3(1, 0, 0)},
		{"c": Vector3(-0.140, 0.226, 0.0), "n": Vector3(-1, 0, 0)},
	]
	for w in win:
		var c: Vector3 = w["c"]
		var n: Vector3 = w["n"]
		var sz := Vector3(0.062, 0.062, 0.014) if absf(n.z) > 0.5 \
			else Vector3(0.014, 0.062, 0.062)
		_box(st, c, sz, wood_d)
		var pane := Vector3(0.044, 0.044, 0.016) if absf(n.z) > 0.5 \
			else Vector3(0.016, 0.044, 0.044)
		_box(st, c + n * 0.006, pane, warm)
		# 十字窗棂
		var mull_v := Vector3(0.006, 0.048, 0.018) if absf(n.z) > 0.5 \
			else Vector3(0.018, 0.048, 0.006)
		var mull_h := Vector3(0.048, 0.006, 0.018) if absf(n.z) > 0.5 \
			else Vector3(0.018, 0.006, 0.048)
		_box(st, c + n * 0.008, mull_v, wood_d)
		_box(st, c + n * 0.008, mull_h, wood_d)

	# 门边一盏小灯（夜里由 _fairy_lights 点亮）
	_box(st, Vector3(0.078, 0.166, -0.126), Vector3(0.016, 0.014, 0.020), wood_d)
	_ball(st, Vector3(0.078, 0.176, -0.144), 0.024, Color("ffe6a6"), 1.0, 7, 5)

	# 墙根几簇苔
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + 0.6
		_ball(st, Vector3(cos(a) * 0.148, 0.038, sin(a) * 0.148), 0.026,
			Color("8fb571"), 0.45, 5, 3)


## 蘑菇小屋的窗光：三扇窗 + 门边那盏小灯 + 地上一圈光池。
## 和矮人小屋同一套做法 —— 整间屋是一张烘焙网格，夜里要亮只能另挂发光件。
## xf 是这一间小屋的变换（位置 / 朝向 / 大小），k 是它的缩放（灯珠也要跟着小）。
static func _fairy_lights(parent: Node3D) -> void:
	for i in 2:
		var xf := _hut_xf(FAIRY_HUTS[i])
		_hut_bulbs(parent, xf, float(FAIRY_HUTS[i]["s"]))


static func _hut_bulbs(parent: Node3D, xf: Transform3D, k: float) -> void:
	var mat := GhibliStyle.light_pool_material()
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for w in HUT_WINDOWS:
		var at: Vector3 = xf * (w["c"] as Vector3)
		var nn: Vector3 = (xf.basis * (w["n"] as Vector3)).normalized()
		var bulb := SphereMesh.new()
		bulb.radius = 0.032 * k
		bulb.height = 0.064 * k
		bulb.radial_segments = 10
		var bi := MeshInstance3D.new()
		bi.mesh = bulb
		# 灯珠要**凸出窗面**：贴在窗框中心的话整颗都埋在墙里，夜里什么也看不见
		bi.position = at + nn * (0.014 * k)
		bi.material_override = GhibliStyle.glow(Color("ffe9b0"))
		bi.cast_shadow = off
		parent.add_child(bi)

		# 只有**真的朝着镜头**的那扇窗挂光晕：侧对镜头的窗，光晕片夜里会
		# 变成一片悬在墙外的暗红胶囊 —— 不如只留灯珠
		if nn.z < -0.5:
			var halo := MeshInstance3D.new()
			halo.mesh = GhibliStyle.glow_patch(0.120 * k, 0.120 * k, "xy",
				Color(1.0, 0.84, 0.54, 0.88), 14, true)
			halo.position = at + nn * (0.028 * k)
			halo.quaternion = GhibliStyle.face_quat(nn)
			halo.material_override = mat
			halo.cast_shadow = off
			parent.add_child(halo)

	# 门边那盏灯
	var lamp := SphereMesh.new()
	lamp.radius = 0.022 * k
	lamp.height = 0.044 * k
	lamp.radial_segments = 10
	var li := MeshInstance3D.new()
	li.mesh = lamp
	li.position = xf * Vector3(0.078, 0.176, -0.150)
	li.material_override = GhibliStyle.glow(Color("ffdca0"))
	li.cast_shadow = off
	parent.add_child(li)

	var pool := MeshInstance3D.new()
	pool.mesh = GhibliStyle.glow_patch(0.30 * k, 0.26 * k, "xz",
		Color(1.0, 0.82, 0.52, 0.50), 16)
	pool.position = xf * Vector3(0, 0.030, -0.20)
	pool.material_override = mat
	pool.cast_shadow = off
	parent.add_child(pool)

static func _ferris_tower(st: SurfaceTool) -> void:
	# A 字支架
	for s in [-1.0, 1.0]:
		_strut(st, Vector3(s * 0.34, 0, 0.16), Vector3(0, 0.86, 0), 0.026, STONE_D)
		_strut(st, Vector3(s * 0.34, 0, -0.16), Vector3(0, 0.86, 0), 0.026, STONE_D)
	_box(st, Vector3(0, 0.03, 0), Vector3(0.80, 0.06, 0.40), STONE)
	# 站台
	_box(st, Vector3(0, 0.14, 0.30), Vector3(0.40, 0.05, 0.18), Color("a8814f"))


static func _wheel(st: SurfaceTool) -> void:
	# 两个圆环（16 段小盒拼成）
	for side in [-1.0, 1.0]:
		for i in 16:
			var a0: float = TAU * float(i) / 16.0
			var a1: float = TAU * float(i + 1) / 16.0
			var p0 := Vector3(cos(a0) * 0.42, sin(a0) * 0.42, side * 0.10)
			var p1 := Vector3(cos(a1) * 0.42, sin(a1) * 0.42, side * 0.10)
			_strut(st, p0, p1, 0.018, Color("d8d2c0"))
	# 辐条
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		_strut(st, Vector3.ZERO, Vector3(cos(a) * 0.42, sin(a) * 0.42, 0), 0.012,
			Color("d8d2c0"))
	# 座舱
	for i in 8:
		var a: float = TAU * float(i) / 8.0 + TAU / 16.0
		var p := Vector3(cos(a) * 0.44, sin(a) * 0.44, 0)
		_ball(st, p, 0.055, [Color("e0887f"), Color("f0c86a"), Color("8fb5c9"),
			Color("a8c48c")][i % 4], 1.0)
	_ball(st, Vector3.ZERO, 0.06, WOOD_D, 1.0)


static func _airship(st: SurfaceTool) -> void:
	var hull := Color("e3dcc8")
	var rose := Color("cf6a63")
	# 气囊：压扁拉长的球。放大两倍以后 14×7 的段数会看出棱，加到 20×10
	# 气囊：压扁拉长的球。放大两倍以后 14×7 的段数会看出棱，加到 20×10；
	# 长宽比也从 1.8 拉到 2.2 —— 太圆就成了气球，不像飞艇
	_ball_scaled(st, Vector3(0, 1.34, 0), Vector3(0.76, 0.335, 0.335), hull, 20, 10)
	# 红鼻子：半径等于气囊在 x=0.44 处的横截面，于是那一圈是齐的，
	#   往前收成一个红船头 —— 随手糊一颗红球的话，读起来是"粘了个红气球"
	_ball_scaled(st, Vector3(0.44, 1.34, 0), Vector3(0.34, 0.273, 0.273), rose, 16, 8)
	# 龙骨缝：一道细线把气囊"分上下两半"，不然就是一颗光滑的蛋
	_strut(st, Vector3(-0.62, 1.30, 0), Vector3(0.60, 1.30, 0), 0.009,
		hull.darkened(0.22))
	# 尾鳍：四片，45° 一片，从后面看是个 X
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + PI * 0.25
		_box_rot(st, Vector3(-0.62, 1.34, 0), Vector3(0.24, 0.20, 0.012), rose, a, 0)
	# 吊舱 + 一圈窗
	_box(st, Vector3(-0.02, 0.94, 0), Vector3(0.34, 0.15, 0.16), Color("a8814f"))
	_box(st, Vector3(-0.02, 1.02, 0), Vector3(0.36, 0.02, 0.18), WOOD_D)
	for i in 3:
		for s in [-1.0, 1.0]:
			_box(st, Vector3(-0.10 + float(i) * 0.09, 0.955, s * 0.082),
				Vector3(0.052, 0.048, 0.008), Color("f0d79c"))
	# 吊索
	for s in [-1.0, 1.0]:
		_strut(st, Vector3(s * 0.13, 1.00, 0), Vector3(s * 0.11, 1.14, 0), 0.010,
			Color("d8d2c0"))
	# 尾巴上的一支小舵
	_box(st, Vector3(-0.74, 1.34, 0), Vector3(0.10, 0.16, 0.010),
		hull.darkened(0.10))


# --------------------------------------------------------------------------
# 插在地上的 UFO
#
# 整只碟子是斜着埋进土里的：一半还在外面，另一半被翻起来的土盖住。
# 几何先写在"碟子平躺"的局部空间里，最后一次 append_from 带上倾斜矩阵 ——
# 直接在世界空间里手算旋转后的每个点，改一次倾角就要重算三十个环。
# --------------------------------------------------------------------------

## 局部（碟面平躺、y=0 是盘面）→ 世界
## 倾角 66°：58° 时从默认视角看还是个圆盘，"斜插"全被圆的轮廓吃掉了。
static func _ufo_xform() -> Transform3D:
	var b := Basis(Vector3.UP, 0.62) * Basis(Vector3.RIGHT, deg_to_rad(-66.0))
	return Transform3D(b, Vector3(0.0, 0.255, 0.0))


static func _ufo(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var tmp := SurfaceTool.new()
	tmp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull := Color("a6aeb6")
	var hull_d := Color("818b94")
	var glass := Color("8ec7bb")
	var seg := 28
	var r_out := 0.46
	var r_in := 0.150
	var top_y := 0.120
	var bot_y := -0.080

	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		# 上盘面：外缘 → 中心，略微鼓起
		_tri(tmp, d0 * r_out + Vector3(0, 0.012, 0), d0 * r_in + Vector3(0, top_y, 0),
			d1 * r_in + Vector3(0, top_y, 0), hull)
		_tri(tmp, d0 * r_out + Vector3(0, 0.012, 0), d1 * r_in + Vector3(0, top_y, 0),
			d1 * r_out + Vector3(0, 0.012, 0), hull)
		# 下盘面
		_tri(tmp, d0 * r_out + Vector3(0, -0.012, 0), d1 * r_out + Vector3(0, -0.012, 0),
			d1 * r_in + Vector3(0, bot_y, 0), hull_d)
		_tri(tmp, d0 * r_out + Vector3(0, -0.012, 0), d1 * r_in + Vector3(0, bot_y, 0),
			d0 * r_in + Vector3(0, bot_y, 0), hull_d)
		# 外缘那道窄边：没有它，盘子从侧面看是一张刀片
		_tri(tmp, d0 * r_out + Vector3(0, 0.012, 0), d0 * r_out + Vector3(0, -0.012, 0),
			d1 * r_out + Vector3(0, -0.012, 0), hull.lightened(0.10))
		_tri(tmp, d0 * r_out + Vector3(0, 0.012, 0), d1 * r_out + Vector3(0, -0.012, 0),
			d1 * r_out + Vector3(0, 0.012, 0), hull.lightened(0.10))

	# 穹顶座 + 压扁的玻璃罩 + 一根小天线
	_cyl(tmp, Vector3(0, top_y - 0.012, 0), 0.172, 0.156, 0.034, hull, 20)
	_ball_scaled(tmp, Vector3(0, top_y + 0.004, 0), Vector3(0.150, 0.098, 0.150),
		glass, 20, 10)
	_cyl(tmp, Vector3(0, top_y + 0.094, 0), 0.011, 0.006, 0.060, hull_d, 6)

	# 盘沿一圈舷窗：12 个小方灯，沿着锥面排。做小做密，
	# 大颗的黄色方块读起来像贴纸，不像舷窗。
	for i in 12:
		var a: float = TAU * float(i) / 12.0 + 0.2
		var rr := 0.352
		var yy: float = top_y * (1.0 - (rr - r_in) / (r_out - r_in))
		var c := Vector3(cos(a) * rr, yy + 0.008, sin(a) * rr)
		_box(tmp, c, Vector3(0.031, 0.008, 0.031), Color("f6e6b4"))

	# 碟底那一小截"发动机"，插进土里之前还露着一点
	_cyl(tmp, Vector3(0, bot_y - 0.030, 0), 0.085, 0.062, 0.052, hull_d.darkened(0.12), 14)

	st.append_from(tmp.commit(), 0, _ufo_xform())

	# 翻起来的土：沿着入土那一侧堆一道矮土埂（三团压扁的球叠出来），
	# 再在埂外散几块土坷垃。一整颗大球会读成"旁边放了块棕色石头"。
	# 入土侧在局部 **-Z**（倾斜矩阵把 -Z 压到地下）。
	# 第一版写成 +Z，土堆被抬到了碟子上面，整堆土全被盘面挡住 —— 图里只剩几块土坷垃。
	var x := _ufo_xform()
	var side := x * Vector3(0, 0, -0.30)
	var tan := x.basis.x.normalized()
	for k in 3:
		var c := side + tan * ((float(k) - 1.0) * 0.215)
		var rr := 0.255 - absf(float(k) - 1.0) * 0.045
		_ball_scaled(st, Vector3(c.x, 0.010, c.z), Vector3(rr, 0.072, rr * 0.82),
			SOIL.darkened(absf(float(k) - 1.0) * 0.05), 14, 6)
	for i in 7:
		var a: float = TAU * float(i) / 7.0 + rng.range_float(-0.3, 0.3)
		var rr2 := rng.range_float(0.44, 0.62)
		var c2 := Vector3(cos(a) * rr2, 0.032, sin(a) * rr2)
		_box_rot(st, c2, Vector3(0.062, 0.050, 0.055),
			SOIL.darkened(rng.range_float(-0.05, 0.12)), rng.range_float(0, TAU), 1)
	# 几根被翻出来的草
	for i in 5:
		var a2: float = TAU * float(i) / 5.0 + 0.9
		var c3 := Vector3(cos(a2) * 0.56, 0.0, sin(a2) * 0.56)
		_strut(st, c3, c3 + Vector3(rng.range_float(-0.05, 0.05), 0.10, rng.range_float(-0.05, 0.05)),
			0.008, LEAF.darkened(0.10))


## UFO 上的灯：穹顶一盏主灯 + 盘沿三盏，都会一闪一闪。
## 光晕用**复制出来**的 billboard 材质 —— 共享那份的透明度由昼夜驱动，
## 复制一份才能自己闪，而且白天也看得到（这个外星物件不按镇上的规矩来）。
## 小月球的夜光：月面外面套一层稍大的加色球（白天 alpha 0，入夜才亮），
## 再在草地上铺一圈月光。
##
## 为什么要另挂一层而不是把月面本身点亮：月球是一次烘焙好的网格（陨石坑是
## 贴在球面上的色片），给整块材质加 emission 会把坑一起烧白 —— 那就成了
## 一颗光秃秃的白球。
static func _moon_lights(parent: Node3D) -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ctr := Vector3(0, 0.26, 0)
	var glow := SphereMesh.new()
	glow.radius = 0.30
	glow.height = 0.60
	glow.radial_segments = 20
	glow.rings = 10
	var gi := MeshInstance3D.new()
	gi.mesh = glow
	gi.position = ctr
	gi.material_override = _moon_material()
	gi.cast_shadow = off
	parent.add_child(gi)
	# 草地上的一圈月光
	var pool := MeshInstance3D.new()
	pool.mesh = _pool_mesh(0.78)
	pool.position = Vector3(0, 0.0135, 0)
	pool.material_override = pool_material()
	pool.cast_shadow = off
	parent.add_child(pool)


## 月光材质（加色、半透明、亮度由夜色浓度驱动；见 set_night）
static var _moon_mat: StandardMaterial3D


static func _moon_material() -> StandardMaterial3D:
	if _moon_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(0.93, 0.96, 1.0, 0.0)
		_moon_mat = m
	return _moon_mat


static func _ufo_lights(parent: Node3D) -> void:
	var x := _ufo_xform()
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scr: Script = load("res://scripts/rendering/decor_blink.gd")
	var spots := [
		Vector3(0.0, 0.286, 0.0),
		Vector3(0.440, 0.030, 0.075),
		Vector3(-0.205, 0.030, 0.400),
		Vector3(-0.235, 0.030, -0.360),
	]
	for i in spots.size():
		var at: Vector3 = x * (spots[i] as Vector3)
		var r := 0.030 if i == 0 else 0.022
		var bulb := SphereMesh.new()
		bulb.radius = r
		bulb.height = r * 2.0
		bulb.radial_segments = 12
		bulb.rings = 6
		var bi := MeshInstance3D.new()
		bi.mesh = bulb
		bi.position = at
		bi.material_override = GhibliStyle.glow(
			Color("d7fff0") if i == 0 else Color("bdf3e2"))
		bi.cast_shadow = off
		parent.add_child(bi)

		var halo := MeshInstance3D.new()
		var hr := 0.135 if i == 0 else 0.085
		halo.mesh = GhibliStyle.glow_patch(hr, hr, "xy",
			Color(0.66, 1.0, 0.86, 0.72), 14)
		halo.position = at
		# 复制一份材质并**当场**把透明度写进去：昼夜系统把共享那份的 alpha
		# 压到 0（白天），只靠脚本在 _ready 里改的话，万一脚本没跑起来
		# 白天就是一颗光秃秃的小白球。
		var hm: StandardMaterial3D = GhibliStyle.billboard_glow_material().duplicate()
		hm.albedo_color = Color(1, 1, 1, 0.60)
		halo.material_override = hm
		halo.cast_shadow = off
		parent.add_child(halo)
		if scr != null:
			halo.set_script(scr)
			halo.set("period", 0.85 + 0.22 * float(i))
			halo.set("phase", 0.41 * float(i))


# --------------------------------------------------------------------------
# 圆桌会议：一张白布圆桌，五头猪各占一边
# --------------------------------------------------------------------------

## 一边几头猪。默认四头 —— "圆桌会议"少了一位，等玩家把五猪任务做完，
## 主场景会把它改成 5 再重建一次。
static var roundtable_pigs := 4
## 石中剑的剑刃是不是已经变成木剑了（拔出来之后）
static var sword_wooden := false
## 巨人还剩几只眼睛：2 = 双眼巨人，1 = 被拿走一只
static var giant_eyes := 2
## 乌龟任务做完了没有：做完了，壳上那口棺材里坐着一个人
static var turtle_raised := false


## 从外面改这几个状态只能走这里。
## 本工程是直接跑二进制、class_name 不进全局缓存，`Decor` 是 preload 出来的
## 一个 GDScript 资源；对资源对象直接 `Decor.roundtable_pigs = 5` 会报
## "Invalid assignment ... on a base object of type 'GDScript'"。
## 在脚本内部赋值才认得到那个 static。
static func set_story(pigs: int, wooden: bool,
		g_eyes: int = 2, raised: bool = false) -> void:
	roundtable_pigs = maxi(3, mini(6, pigs))
	sword_wooden = wooden
	giant_eyes = clampi(g_eyes, 1, 2)
	turtle_raised = raised


## 读静态变量的入口（和 set_story 同理：直接从外面读也不稳）
static func pig_count() -> int:
	return roundtable_pigs


## 乌龟壳上是不是已经坐着人了（验收要读它）
static func turtle_is_raised() -> bool:
	return turtle_raised

static func _roundtable(st: SurfaceTool, rng: DeterministicRNG,
		pig_n: int = 4) -> void:
	var cloth := Color("efe7d2")
	# 桌面高度：猪头大约在 0.35，桌子原来 0.446 —— 猪站在桌边像站在茶几前。
	# 现在桌沿压到 0.344，正好卡在猪下巴底下，读起来才是"围着一张桌子"。
	_cyl(st, Vector3(0, 0, 0), 0.112, 0.096, 0.034, STONE_D, 14)
	_cyl(st, Vector3(0, 0.034, 0), 0.150, 0.245, 0.280, cloth.darkened(0.03), 30)
	_cyl(st, Vector3(0, 0.314, 0), 0.245, 0.245, 0.030, cloth, 30)
	_cyl(st, Vector3(0, 0.302, 0), 0.250, 0.250, 0.016, cloth.darkened(0.06), 30)

	# 桌上一圈杯子 + 中间摊着的文件
	for i in 5:
		var a: float = TAU * float(i) / 5.0 + 0.55
		var p := Vector3(cos(a) * 0.168, 0.344, sin(a) * 0.168)
		_cyl(st, p, 0.026, 0.022, 0.040, Color("e9e0cb"), 8)
		_cyl(st, p + Vector3(0, 0.036, 0), 0.024, 0.024, 0.006, Color("8f7a5e"), 8)
	_box(st, Vector3(0.015, 0.347, 0.0), Vector3(0.150, 0.005, 0.108), Color("fbf7ea"))
	_box(st, Vector3(0.015, 0.350, 0.0), Vector3(0.086, 0.004, 0.007), Color("b9ad96"))

	var tints := [
		Color("e8bcb2"), Color("f0cdc2"), Color("dcaea8"),
		Color("e6c3b6"), Color("d8a8a0"),
	]
	# 桌椅围成一圈；少一头的时候空出一个位置 —— 这是"少了一个朋友"最直观的写法
	var turns: Array = [0.0, -22.0, 55.0, 12.0, -48.0]
	for i in pig_n:
		var a2: float = TAU * float(i) / 5.0 + 0.30
		var at := Vector3(cos(a2) * 0.505, 0.0, sin(a2) * 0.505)
		# 猪头朝桌心，但各偏一个角度：五头正对桌心的猪，从任何角度看
		# 都只有后脑勺。偏得最多的一头（55°）侧脸对着外面，一眼能认出鼻子。
		var yaw := atan2(at.z, -at.x) + deg_to_rad(float(turns[i])
			+ rng.range_float(-5.0, 5.0))
		_pig(st, at, yaw, tints[i], rng, i)


## 一头猪：面朝局部 +X，四只脚落在 y=0。
## 单独建一条小网格再 append 过来，这样"朝向"只是一次矩阵变换，
## 不用把每个球的圆心都拿三角函数转一遍。
static func _pig(st: SurfaceTool, at: Vector3, yaw: float, tint: Color,
		rng: DeterministicRNG, idx: int) -> void:
	var tmp := SurfaceTool.new()
	tmp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := tint.darkened(0.16)
	var snout := tint.darkened(0.06)
	var head_tint := tint.darkened(0.05)
	# 身子：短、圆、有点往下坠
	_ball_scaled(tmp, Vector3(0, 0.190, 0), Vector3(0.152, 0.112, 0.118), tint, 12, 7)
	# 头要"伸出来"：第一版头心几乎和身体同心，整只猪就成了一颗粉色团子。
	# 现在头心推到 0.180，而且头几乎和身体一样大 —— 卡通猪的比例就是头大，
	# 头一小就退化成一团。头和身子还差一点点色，轮廓才分得开。
	_ball_scaled(tmp, Vector3(0.180, 0.245, 0), Vector3(0.112, 0.104, 0.100),
		head_tint, 12, 7)
	# 鼻子：在 X 方向压扁的一颗球 —— 正面就是一个圆盘（竖着的圆柱反而会戳到额头）
	_ball_scaled(tmp, Vector3(0.286, 0.222, 0), Vector3(0.030, 0.055, 0.052), snout, 10, 6)
	# 两个鼻孔（正面看才像猪，不是一只粉兔子）
	for s in [-1.0, 1.0]:
		_ball(tmp, Vector3(0.312, 0.214, s * 0.019), 0.0095, dark.darkened(0.25), 1.0, 5, 3)
	# 两只耳朵：压在头顶两侧，往外翻
	for s in [-1.0, 1.0]:
		_ball_scaled(tmp, Vector3(0.172, 0.338, s * 0.070),
			Vector3(0.056, 0.050, 0.016), dark, 8, 4)
	# 眼睛
	for s in [-1.0, 1.0]:
		_ball(tmp, Vector3(0.262, 0.282, s * 0.052), 0.0135,
			Color("3a3330"), 1.0, 6, 4)
	# 四条短粗腿：细长腿会读成羊；颜色只比身子深一点点，深了像穿靴子。
	# 腿要"长进肚子"里 —— 原来只做到 0.088 高，而腿根所在的肚皮在 0.123，
	# 中间空着 3 公分，五头猪全是悬空的腿。
	for s in [-1.0, 1.0]:
		_cyl(tmp, Vector3(0.082, 0.0, s * 0.070), 0.031, 0.026, 0.142,
			tint.darkened(0.10), 6)
		_cyl(tmp, Vector3(-0.082, 0.0, s * 0.070), 0.031, 0.026, 0.142,
			tint.darkened(0.10), 6)
	# 尾巴（一小卷，猪的招牌）
	_ball(tmp, Vector3(-0.155, 0.212, 0.0), 0.019, tint.darkened(0.10), 1.0, 6, 4)
	_ball(tmp, Vector3(-0.174, 0.236, 0.014), 0.013, tint.darkened(0.10), 1.0, 6, 4)
	# 每头猪歪一点点，五头一模一样的猪会像复制粘贴。
	# 再统一抬一点头（绕 Z 轴）：脸朝桌心的时候，俯视只能看见后脑勺，
	# 抬 10° 才露出一截鼻子，读得出来"这是猪"。
	var lean := deg_to_rad(rng.range_float(-4.0, 4.0) + float(idx - 2) * 1.2)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, 0.17 + lean * 0.4) \
		* Basis(Vector3.RIGHT, lean * 0.6)
	st.append_from(tmp.commit(), 0, Transform3D(b, at))


static func _dino(st: SurfaceTool) -> void:
	var body := Color("7fa06a")
	var body_d := Color("6b8c58")
	var belly := Color("d6d5a2")
	var toe := Color("5d7a4e")

	# ---- 身体：一个略扁的长椭球，胸口再垫一块浅色肚子 ----
	_ball_scaled(st, Vector3(-0.02, 0.52, 0), Vector3(0.35, 0.265, 0.245), body, 14, 8)
	# 肚子要**露在身体下缘外面**才有用：整颗埋进去等于没画
	_ball_scaled(st, Vector3(0.03, 0.375, 0), Vector3(0.285, 0.150, 0.210),
		belly, 12, 6)
	# 肩：脖子根和身体之间垫一团，不然管子的圆口会从背上"斜插"出来
	_ball_scaled(st, Vector3(0.10, 0.615, 0), Vector3(0.185, 0.180, 0.180),
		body, 11, 6)

	# ---- 脖子：一根连续变径的管子，从肩膀拱到头 ----
	# 关键在这：不再是"一串球"，是同一张曲面 —— 所以不会一颗一颗地鼓出来。
	var neck := [
		Vector3(0.10, 0.60, 0.0), Vector3(0.22, 0.82, 0.0),
		Vector3(0.34, 1.06, 0.0), Vector3(0.45, 1.26, 0.0),
		Vector3(0.52, 1.38, 0.0),
	]
	var nr := [0.155, 0.128, 0.104, 0.086, 0.074]
	_tube(st, neck, nr, body, 16, 6)

	# ---- 头：卵形头骨 + 长吻 + 一点下颌 ----
	var hc := Vector3(0.565, 1.425, 0.0)
	_ball_scaled(st, hc, Vector3(0.118, 0.094, 0.086), body, 12, 7)
	_ball_scaled(st, hc + Vector3(0.098, -0.012, 0.0),
		Vector3(0.070, 0.055, 0.058), body, 10, 6)
	# 吻端一点浅色，脸才有"鼻子在前"的方向
	_ball_scaled(st, hc + Vector3(0.135, -0.026, 0.0),
		Vector3(0.030, 0.028, 0.036), belly, 8, 5)
	# 下颌
	_ball_scaled(st, hc + Vector3(0.072, -0.062, 0.0),
		Vector3(0.070, 0.026, 0.052), body_d, 9, 4)
	# 眼睛（贴着头的表面，不再是悬空的小球）
	for s in [-1.0, 1.0]:
		var ed := Vector3(0.30, 0.46, s * 0.84).normalized()
		var ep := hc + Vector3(ed.x * 0.118, ed.y * 0.094, ed.z * 0.086) - ed * 0.004
		_ball(st, ep, 0.023, Color("33402f"), 1.0, 8, 5)
		_ball(st, ep + ed * 0.016 + Vector3(0.0, 0.006, 0.0), 0.008,
			Color("f6f2e2"), 1.0, 6, 4)
	# 鼻孔
	for s2 in [-1.0, 1.0]:
		_ball(st, hc + Vector3(0.155, -0.004, s2 * 0.020), 0.008, body_d, 1.0, 5, 3)

	# ---- 尾巴：同样是一根管子，从屁股一路收到尖 ----
	var tail := [
		Vector3(-0.26, 0.520, 0.0), Vector3(-0.42, 0.470, 0.01),
		Vector3(-0.57, 0.395, 0.02), Vector3(-0.71, 0.300, 0.02),
		Vector3(-0.80, 0.230, 0.01),
	]
	var tr := [0.140, 0.100, 0.062, 0.032, 0.013]
	_tube(st, tail, tr, body, 14, 6)

	# ---- 背脊：一排小三角板，远看就知道"这是一条龙" ----
	# 只摆在**背的后半段**：再往前就顶到脖子根了，一块三角会竖在脖子旁边，
	# 像身上插了片塑料板。
	for i in 5:
		var u := float(i) / 4.0
		var px: float = lerpf(-0.30, -0.05, u)
		var py: float = 0.52 + 0.265 * sqrt(maxf(0.0, 1.0 - pow(px / 0.35, 2.0)))
		var hgt: float = 0.072 - 0.024 * u
		var w := 0.034 - 0.008 * u
		for zz in [0.0, 0.004]:
			_v(st, Vector3(px + w, py - 0.006, zz), Vector3(0, 0, 1), body_d)
			_v(st, Vector3(px - w, py - 0.006, zz), Vector3(0, 0, 1), body_d)
			_v(st, Vector3(px - w * 0.30, py + hgt, zz), Vector3(0, 0, 1),
				body_d.lightened(0.12))
			_v(st, Vector3(px + w, py - 0.006, zz), Vector3(0, 0, 1), body_d)
			_v(st, Vector3(px - w * 0.30, py + hgt, zz), Vector3(0, 0, 1),
				body_d.lightened(0.12))
			_v(st, Vector3(px + w * 0.30, py + hgt, zz), Vector3(0, 0, 1),
				body_d.lightened(0.12))

	# ---- 四条腿：上粗下细的柱子 + 圆脚掌 + 三只脚趾 ----
	# 长颈龙的前腿比后腿长一点，所以前半身是抬着的。
	for spec in [[0.20, 0.155, 0.44], [0.20, -0.155, 0.44],
			[-0.16, 0.155, 0.40], [-0.16, -0.155, 0.40]]:
		var lx: float = spec[0]
		var lz: float = spec[1]
		var lh: float = spec[2]
		_cyl(st, Vector3(lx, 0.0, lz), 0.062, 0.085, lh, body, 9)
		# 大腿根：一小团肉，腿和身子之间不留缝
		_ball_scaled(st, Vector3(lx, lh - 0.02, lz), Vector3(0.105, 0.115, 0.100),
			body, 10, 6)
		# 脚掌
		_ball_scaled(st, Vector3(lx + 0.018, 0.024, lz),
			Vector3(0.086, 0.030, 0.078), body_d, 9, 5)
		for k in 3:
			var tz: float = lz + (float(k) - 1.0) * 0.030
			_ball_scaled(st, Vector3(lx + 0.086, 0.020, tz),
				Vector3(0.026, 0.018, 0.018), toe, 6, 4)


static func _giant(st: SurfaceTool) -> void:
	# 他是**朝着镜头**坐的（-Z 那一侧才是正面）：盘着的膝、撑着的手、
	# 两只眼睛都在 -Z，不然从纸面上看过去只有一个后脑勺。
	var rock := Color("93998a")
	var moss := Color("7d9464")
	# 盘着的腿
	for s in [-1.0, 1.0]:
		_box(st, Vector3(s * 0.24, 0.13, -0.20), Vector3(0.24, 0.26, 0.46), rock)
	# 身体
	_ball_scaled(st, Vector3(0, 0.58, 0), Vector3(0.38, 0.40, 0.32), rock, 12, 7)
	# 头
	_ball_scaled(st, Vector3(0, 1.04, -0.02), Vector3(0.20, 0.20, 0.19), rock, 10, 6)
	# 肩上的苔
	_ball(st, Vector3(-0.20, 0.82, 0.04), 0.13, moss, 0.55)
	_ball(st, Vector3(0.18, 0.86, 0.0), 0.10, moss, 0.5)
	# 手臂：撑在膝上
	for s in [-1.0, 1.0]:
		_strut(st, Vector3(s * 0.30, 0.74, 0), Vector3(s * 0.30, 0.30, -0.26), 0.10, rock)
		_ball(st, Vector3(s * 0.30, 0.26, -0.28), 0.09, rock, 0.9)
	# 眼睛：他是**双眼**巨人。石头的眼皮很厚，眼球嵌在两道石缝里，
	# 深色的眼窝 + 浅色的眼白 + 黑眼珠，三层才在远看时读得出"眼睛"。
	var socket := Color("565c50")
	var white := Color("efe9d6")
	var ink := Color("2f2b24")
	# 两只眼 → 脸两侧各一只；被拿走一只之后，剩下那只**挪到脸正中间** ——
	# 独眼巨人就该是一只眼端端正正看着你，而不是歪在一边。
	var eyes: Array = [0.0] if giant_eyes < 2 else [-0.078, 0.078]
	for side_v in eyes:
		var side := float(side_v)
		# 独眼要略大一点，才撑得住整张脸的空
		var k: float = 1.22 if giant_eyes < 2 else 1.0
		_ball_scaled(st, Vector3(side, 1.045, -0.182),
			Vector3(0.064, 0.050, 0.034) * k, socket, 8, 5)
		_ball_scaled(st, Vector3(side, 1.045, -0.202),
			Vector3(0.048, 0.036, 0.020) * k, white, 9, 5)
		_ball(st, Vector3(side, 1.043, -0.218 - 0.006 * k), 0.017 * k, ink, 1.0, 7, 4)
		# 眼皮：上沿压下来一点，显得他刚睡醒
		_box(st, Vector3(side, 1.078, -0.196), Vector3(0.100, 0.016, 0.028) * k, rock)
		# 眉骨
		_box(st, Vector3(side + 0.002, 1.098, -0.192), Vector3(0.104, 0.022, 0.030) * k,
			rock.darkened(0.06))
	# 底座
	_cyl(st, Vector3(0, 0, 0), 0.52, 0.50, 0.05, Color("a8a294"), 14)


# --------------------------------------------------------------------------
# 肉身成圣的法师：深紫的巫师帽和斗篷，倒三角的身板
# --------------------------------------------------------------------------

static func _mage(st: SurfaceTool) -> void:
	var purple := Color("3f2c5e")
	var purple_d := Color("2d1f45")
	var purple_l := Color("55407a")
	var lining := Color("241a38")
	var leather := Color("4a3623")
	var gold := Color("c9a24a")
	var skin := Color("e2bc98")
	var hair := Color("2a2233")
	var ink := Color("2b2521")

	# ---- 腿与靴 ----
	for s in [-1.0, 1.0]:
		_cyl(st, Vector3(s * 0.075, 0.045, 0), 0.058, 0.052, 0.300, purple_d, 8)
		_box(st, Vector3(s * 0.080, 0.032, -0.030), Vector3(0.110, 0.064, 0.180), lining)
		_box(st, Vector3(s * 0.080, 0.012, -0.030), Vector3(0.120, 0.024, 0.190),
			Color("171221"))

	# ---- 袍摆：下宽上窄，收在腰上 ----
	_cyl(st, Vector3(0, 0.180, 0), 0.215, 0.135, 0.240, purple, 16)
	_cyl(st, Vector3(0, 0.176, 0), 0.222, 0.218, 0.026, purple_d, 16)
	# 袍摆开衩：正面一道深色缝
	_box(st, Vector3(0, 0.240, -0.190), Vector3(0.026, 0.130, 0.026), lining)

	# ---- 躯干：腰细肩宽，倒三角 ----
	_cyl(st, Vector3(0, 0.400, 0), 0.135, 0.245, 0.280, purple, 16)
	# 胸肌：一块压扁的球，把肩线再撑宽一点
	_ball_scaled(st, Vector3(0, 0.600, 0.0), Vector3(0.255, 0.155, 0.160), purple, 12, 7)
	# 两片胸肌：上面那一大块是"肩宽"，这两片才是"壮"。
	# 要压得很扁 —— 圆鼓鼓的两颗会读成别的东西。
	for s in [-1.0, 1.0]:
		_ball_scaled(st, Vector3(s * 0.070, 0.590, -0.150),
			Vector3(0.112, 0.070, 0.036), purple_l, 10, 6)
	# 肩甲：两颗圆球做出"三角"的两个顶角
	for s in [-1.0, 1.0]:
		_ball_scaled(st, Vector3(s * 0.216, 0.664, 0.0), Vector3(0.086, 0.076, 0.090),
			purple_l, 10, 6)
	# 背后的斗篷：从肩后垂下来的一片，给侧面一点厚度
	_ball_scaled(st, Vector3(0, 0.505, 0.098), Vector3(0.285, 0.225, 0.105),
		purple_d, 12, 7)
	# 腰带 + 金扣
	_cyl(st, Vector3(0, 0.382, 0), 0.155, 0.148, 0.052, leather, 16)
	_box(st, Vector3(0, 0.408, -0.148), Vector3(0.062, 0.048, 0.014), gold)

	# ---- 手臂：粗，肘部外撑 ----
	for s in [-1.0, 1.0]:
		_strut(st, Vector3(s * 0.228, 0.640, 0.0), Vector3(s * 0.312, 0.452, 0.020),
			0.066, purple)
		# 二头肌
		_ball(st, Vector3(s * 0.262, 0.566, 0.006), 0.070, purple_l, 1.0, 8, 5)
		_strut(st, Vector3(s * 0.312, 0.452, 0.020), Vector3(s * 0.268, 0.312, -0.010),
			0.058, purple_d)
		_ball(st, Vector3(s * 0.264, 0.300, -0.014), 0.058, skin, 1.0, 8, 5)

	# ---- 头 ----
	_ball(st, Vector3(0, 0.700, 0), 0.062, skin, 1.0, 8, 5)      # 脖子
	_ball_scaled(st, Vector3(0, 0.812, -0.004), Vector3(0.100, 0.106, 0.098), skin, 12, 7)
	# 头发/后脑（帽子压住大半）
	_ball_scaled(st, Vector3(0, 0.824, 0.036), Vector3(0.102, 0.104, 0.096), hair, 10, 6)
	# 五官
	_ball(st, Vector3(0, 0.804, -0.100), 0.020, skin.darkened(0.06), 1.0, 6, 4)
	for s in [-1.0, 1.0]:
		_ball(st, Vector3(s * 0.036, 0.836, -0.094), 0.012, ink, 1.0, 6, 4)
		_box(st, Vector3(s * 0.038, 0.858, -0.092), Vector3(0.044, 0.011, 0.016), hair)
	# 络腮胡：一小块深色的球，压在下半张脸上
	_ball_scaled(st, Vector3(0, 0.762, -0.058), Vector3(0.080, 0.056, 0.052), hair, 10, 6)
	_box(st, Vector3(0, 0.778, -0.112), Vector3(0.040, 0.010, 0.014), ink.darkened(0.2))

	# ---- 巫师帽：帽檐 + 高帽筒 + 压弯的尖 ----
	# 帽檐不能又低又宽：这个俯角下，前檐会把整张脸盖住（眼睛就看不见了）。
	# 抬到 0.902、收到 0.17，视线正好从檐外过去。
	_cyl(st, Vector3(0, 0.902, 0), 0.170, 0.158, 0.020, purple_d, 16)
	_cyl(st, Vector3(0, 0.918, 0), 0.150, 0.046, 0.195, purple, 14)
	_cyl(st, Vector3(0, 0.922, 0), 0.154, 0.148, 0.030, purple_l, 14)
	_strut(st, Vector3(0, 1.110, 0), Vector3(0, 1.212, -0.058), 0.032, purple)
	_ball(st, Vector3(0, 1.212, -0.058), 0.026, purple_d, 1.0, 7, 4)
	# 帽子上的一枚小金星
	_box(st, Vector3(0, 0.988, -0.108), Vector3(0.014, 0.068, 0.012), gold)
	_box(st, Vector3(0, 0.988, -0.108), Vector3(0.064, 0.016, 0.012), gold)

	# 袍摆下沿一道浅紫滚边：深紫在纸上是一整块，没这道边就看不出"袍子"
	_cyl(st, Vector3(0, 0.196, 0), 0.214, 0.208, 0.018, purple_l, 16)


# --------------------------------------------------------------------------
# 气球奶牛 / 鸡窝
# --------------------------------------------------------------------------

## 奶牛挂在气球下面的高度（局部坐标原点在地面，奶牛身子从 ~0.88 起）。
## 建模时就把高度一起做进去，只在摆进场景时整体再抬一次。

static func _cow_balloon(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var hide := Color("f7f2e7")
	var spot := Color("4a453d")
	var pink := Color("e8a4aa")
	var horn := Color("e6d9ba")
	var by := 1.06

	# ---- 奶牛 ----
	var body_c := Vector3(0, by, 0)
	var body_r := Vector3(0.205, 0.132, 0.135)
	# 黑斑：不是贴上去的片，是**这个球自己的顶点颜色**（见 _ball_spotty）。
	# 斑要"小而多"：早先每块角半径给到 0.6 弧度，七八块互相吃掉，
	# 远看整头牛是一坨黑；收细到 0.2 上下、块数加到十来块，
	# 才是荷斯坦牛那种"白底上撒一群不规则黑岛"。
	var body_spots := [
		{"dir": Vector3(0.55, 0.62, -0.58), "ang": 0.26, "lobe": 4, "wob": 0.20, "phase": 0.3},
		{"dir": Vector3(-0.14, 0.74, -0.66), "ang": 0.24, "lobe": 3, "wob": 0.22, "phase": 1.1},
		{"dir": Vector3(-0.72, 0.36, -0.60), "ang": 0.22, "lobe": 4, "wob": 0.18, "phase": 2.2},
		{"dir": Vector3(0.30, 0.02, -0.95), "ang": 0.26, "lobe": 5, "wob": 0.20, "phase": 0.7},
		{"dir": Vector3(-0.46, -0.12, -0.88), "ang": 0.22, "lobe": 3, "wob": 0.22, "phase": 1.8},
		{"dir": Vector3(0.88, 0.18, -0.44), "ang": 0.20, "lobe": 4, "wob": 0.18, "phase": 2.7},
		{"dir": Vector3(-0.90, -0.16, -0.40), "ang": 0.18, "lobe": 3, "wob": 0.20, "phase": 0.2},
		{"dir": Vector3(0.10, 0.95, -0.30), "ang": 0.20, "lobe": 5, "wob": 0.18, "phase": 1.4},
		# 背面三块：城里镜头会绕着转，转过去也得认得出是奶牛
		{"dir": Vector3(0.44, 0.46, 0.78), "ang": 0.26, "lobe": 4, "wob": 0.20, "phase": 0.9},
		{"dir": Vector3(-0.36, 0.10, 0.93), "ang": 0.24, "lobe": 3, "wob": 0.20, "phase": 2.0},
		{"dir": Vector3(0.06, -0.54, 0.84), "ang": 0.20, "lobe": 5, "wob": 0.18, "phase": 2.5},
	]
	_ball_spotty(st, body_c, body_r, hide, spot, body_spots, 24, 13)
	# 头（朝 +X）
	var head_c := Vector3(0.215, by + 0.045, 0)
	var head_r := Vector3(0.082, 0.078, 0.072)
	# 脸侧两块（避开眼睛）
	_ball_spotty(st, head_c, head_r, hide, spot, [
		{"dir": Vector3(0.30, 0.55, 0.76), "ang": 0.34, "lobe": 3, "wob": 0.18, "phase": 0.5},
		{"dir": Vector3(-0.20, 0.80, -0.55), "ang": 0.30, "lobe": 4, "wob": 0.18, "phase": 1.7},
	], 18, 10)
	_ball_scaled(st, Vector3(0.282, by + 0.020, 0), Vector3(0.045, 0.038, 0.042), pink, 10, 5)
	for s in [-1.0, 1.0]:
		# 耳朵 / 角
		_ball_scaled(st, Vector3(0.190, by + 0.088, s * 0.070),
			Vector3(0.030, 0.014, 0.038), hide, 8, 4)
		_strut(st, Vector3(0.190, by + 0.100, s * 0.045),
			Vector3(0.178, by + 0.148, s * 0.058), 0.011, horn)
		# 眼睛
		_ball(st, Vector3(0.252, by + 0.068, s * 0.040), 0.013, Color("3a352f"), 1.0, 6, 4)
	# 四条腿：从肚子里面长出来（腿根埋进身体，别在肚皮下面留一道缝）
	for sx in [-0.10, 0.10]:
		for sz in [-0.075, 0.075]:
			_strut(st, Vector3(sx, by - 0.040, sz), Vector3(sx, by - 0.205, sz), 0.020, hide)
			_ball(st, Vector3(sx, by - 0.210, sz), 0.021, Color("5a5349"), 0.7, 6, 4)
	# 尾巴
	_strut(st, Vector3(-0.195, by + 0.030, 0), Vector3(-0.235, by - 0.110, 0.012), 0.010, hide)
	_ball(st, Vector3(-0.238, by - 0.126, 0.012), 0.022, spot, 1.2, 6, 4)
	# 牛乳（这是点它会滴奶的地方）
	_ball_scaled(st, Vector3(0, 0.915, 0), Vector3(0.070, 0.050, 0.062), pink, 10, 5)
	for sx in [-0.030, 0.030]:
		for sz in [-0.024, 0.024]:
			_cyl(st, Vector3(sx, 0.862, sz), 0.010, 0.008, 0.030, Color("f0b9bd"), 6)

	# ---- 绳 + 气球 ----
	var knot := Vector3(0, by + 0.135, 0)
	_strut(st, Vector3(0.09, by + 0.090, 0.045), knot, 0.004, Color("e8e0cc"))
	_strut(st, Vector3(-0.09, by + 0.090, 0.045), knot, 0.004, Color("e8e0cc"))
	_strut(st, Vector3(0.09, by + 0.090, -0.045), knot, 0.004, Color("e8e0cc"))
	_strut(st, Vector3(-0.09, by + 0.090, -0.045), knot, 0.004, Color("e8e0cc"))
	var cols := [Color("d97a72"), Color("f0c86a"), Color("8fb5c9"),
		Color("a8c48c"), Color("c39ac9"), Color("e8a0b4")]
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		var rr := 0.085 if i > 0 else 0.0
		var c := knot + Vector3(cos(a) * rr, 0.30 + (0.035 if i % 2 == 0 else 0.0),
			sin(a) * rr)
		_strut(st, knot, c - Vector3(0, 0.055, 0), 0.0035, Color("e8e0cc"))
		_ball_scaled(st, c, Vector3(0.072, 0.082, 0.072), cols[i], 12, 7)
		# 气球的高光
		_ball(st, c + Vector3(-0.022, 0.028, 0.030), 0.018, Color(1, 1, 1, 1), 1.0, 6, 4)


## 鸡窝：小木屋 + 屋顶蹲着一只鸡（鸡是雕塑，不会动 —— 会动的是点出来的那位）
static func _coop(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var wood := Color("a87c53")
	var wood_d := Color("7d5836")
	var roof_c := Color("b05b4c")
	var cream := Color("f5ecda")

	# 石脚 + 底板
	_box(st, Vector3(0, 0.018, 0), Vector3(0.44, 0.036, 0.40), Color("9a9184"))
	# 屋身
	_box(st, Vector3(0, 0.150, 0), Vector3(0.34, 0.230, 0.30), wood)
	# 竖向木条（四面都贴，转到哪一面都不像一块纯色板）
	for i in 4:
		var bx := -0.115 + float(i) * 0.077
		_box(st, Vector3(bx, 0.150, 0.152), Vector3(0.016, 0.230, 0.006), wood_d)
		_box(st, Vector3(bx, 0.150, -0.152), Vector3(0.016, 0.230, 0.006), wood_d)
	# 门洞朝 -Z（本作里正脸统一朝 -Z，和房子一致）+ 门口歇脚板
	_box(st, Vector3(0, 0.112, -0.156), Vector3(0.118, 0.150, 0.010), Color("33291f"))
	_box(st, Vector3(0, 0.036, -0.196), Vector3(0.210, 0.016, 0.080), wood_d)
	# 门里透出的暖光
	_box(st, Vector3(0, 0.170, -0.150), Vector3(0.090, 0.020, 0.006), Color("f2d79a"))

	# 双坡屋顶：直接拼一个带厚度的三棱柱，两坡在脊线上共用一条边。
	# 不再用"两块各自旋转的厚板"—— 那样两块的端面永远对不齐，
	# 脊上必然裂一道 V 形缝，脊瓦也就成了浮在半空的棍子。
	var ridge_y := 0.364       # 屋脊
	var gutter_y := 0.272      # 檐口
	var eave_z := 0.158        # 檐口到中线的水平距离（比屋身 0.15 各探出一点）
	var half_x := 0.225        # 半宽
	var thick := 0.018
	var under := roof_c.darkened(0.26)
	for s2 in [-1.0, 1.0]:
		var a := Vector3(-half_x, ridge_y, 0)
		var b := Vector3(half_x, ridge_y, 0)
		var c := Vector3(half_x, gutter_y, s2 * eave_z)
		var d := Vector3(-half_x, gutter_y, s2 * eave_z)
		# 顶面（按坡向决定绕序，保证法线朝外上方）
		if s2 > 0.0:
			_quad(st, a, d, c, b, roof_c)
		else:
			_quad(st, a, b, c, d, roof_c.darkened(0.06))
		# 底面
		var dn := Vector3(0, -thick, 0)
		if s2 > 0.0:
			_quad(st, a + dn, b + dn, c + dn, d + dn, under)
		else:
			_quad(st, a + dn, d + dn, c + dn, b + dn, under)
		# 檐口封边
		_quad(st, c, d, d + dn, c + dn, roof_c.darkened(0.34))
		# 两端的三角封头（山墙已用墙色填了大部分，这里补上探出的一圈）
		for sx in [-1.0, 1.0]:
			var pa := Vector3(sx * half_x, ridge_y, 0)
			var pb := Vector3(sx * half_x, gutter_y, eave_z)
			var pc := Vector3(sx * half_x, gutter_y, -eave_z)
			if sx > 0.0:
				_tri(st, pa, pb, pc, wood_d)
			else:
				_tri(st, pa, pc, pb, wood_d)
	# 脊瓦：压在两坡相交的那条线上
	_box(st, Vector3(0, ridge_y + 0.006, 0), Vector3(0.456, 0.022, 0.034),
		roof_c.darkened(0.14))
	# 注：这里不再塞一整块木箱当"山墙"—— 它的顶面会从屋面里戳出来一圈。
	# 山墙由上面按坡面轮廓走的三角封头负责。

	# ---- 屋顶上的鸡（雕塑）----
	var ky := 0.384
	_ball_scaled(st, Vector3(0.010, ky + 0.048, 0), Vector3(0.072, 0.060, 0.056), cream, 12, 7)
	_ball(st, Vector3(0.058, ky + 0.112, 0), 0.037, cream, 1.0, 10, 6)      # 头
	_box(st, Vector3(0.092, ky + 0.112, 0), Vector3(0.030, 0.014, 0.016),
		Color("e8a93c"))                                                     # 喙
	_box(st, Vector3(0.020, ky + 0.146, 0), Vector3(0.026, 0.026, 0.012),
		Color("cf5a4e"))                                                     # 冠
	_box(st, Vector3(0.062, ky + 0.086, 0), Vector3(0.010, 0.020, 0.008),
		Color("cf5a4e"))                                                     # 肉垂
	# 尾羽：三片向后上方翘
	for i in 3:
		_box_rot(st, Vector3(-0.068 - float(i) * 0.008, ky + 0.062 + float(i) * 0.016, 0),
			Vector3(0.070, 0.010, 0.028), Color("e4d5b6").lerp(cream, 0.35),
			-0.42 - float(i) * 0.18, 2)
	# 眼睛
	for s3 in [-1.0, 1.0]:
		_ball(st, Vector3(0.072, ky + 0.122, s3 * 0.026), 0.007, Color("3a352f"), 1.0, 6, 4)
	# 两条细腿 + 爪
	for s4 in [-1.0, 1.0]:
		_strut(st, Vector3(0.010, ky + 0.010, s4 * 0.020),
			Vector3(0.010, ky - 0.004, s4 * 0.020), 0.005, Color("e0a83c"))
		_box(st, Vector3(0.018, ky - 0.006, s4 * 0.020), Vector3(0.026, 0.006, 0.012),
			Color("e0a83c"))
	# 门口两枚蛋（放在踏板上，别塞进门洞里 —— 那里只能看见一团白）
	_ball_scaled(st, Vector3(-0.078, 0.072, -0.200), Vector3(0.026, 0.030, 0.026),
		Color("f6efdd"), 8, 5)
	_ball_scaled(st, Vector3(-0.022, 0.066, -0.216), Vector3(0.022, 0.026, 0.022),
		Color("f2e8d2"), 8, 5)



## 吃彩虹的长颈鹿：一道彩虹从地里拱起来，末端正落进它嘴里
##
## 彩虹不是"天上的一道弧"，而是**一根能被咬住的带子** —— 所以它从地面起步、
## 拱过整头鹿的头顶，最后收进嘴。按二次贝塞尔采样，沿法线方向一层层加宽成六条
## 色带（紫在内、红在外），每条带子前后各铺一片（z = ±0.014），侧面看才有厚度。
##
## 脖子是用**一串半径递减、间距只有 0.035 的球**叠出来的 —— 第一版间距 0.11、
## 球又小，整条脖子是一串断开的珠子。间距必须远小于半径，才连成一根。
static func _giraffe(st: SurfaceTool, _rng: DeterministicRNG) -> void:
	var coat := Color("e8c477")
	var coat_d := Color("c69d55")
	var spot := Color("6b5232")
	var hoof := Color("4a3d2c")
	var muzzle := Color("f4e3bd")

	# ---- 四条细长腿 ----
	# 腿要做到 0.60：身子在这四个位置的下缘大约在 0.52~0.55，
	# 原来只做到 0.48 —— 中间空着几公分，四条腿和身体是分开的。
	for sx in [-0.130, 0.130]:
		for sz in [-0.070, 0.070]:
			_cyl(st, Vector3(sx, 0.0, sz), 0.034, 0.028, 0.60, coat, 8)
			# 膝上一小截深色，腿才不是一根黄棍子
			_cyl(st, Vector3(sx, 0.235, sz), 0.032, 0.031, 0.040, coat_d, 8)
			# 蹄
			_cyl(st, Vector3(sx, 0.0, sz), 0.037, 0.035, 0.062, hoof, 8)

	# ---- 身子 ----
	var body_c := Vector3(0, 0.580, 0)
	var body_r := Vector3(0.210, 0.128, 0.110)
	# 斑是球本身的顶点色，不是贴片（见 _ball_spotty）。
	# 位置按**镜头能看到的那半边**排：本作是等距视角（偏航 -134°），
	# 相机在 -X / -Z 那一侧，所以斑要压在 -Z 面和 -X 端盖上。
	# 早先七八块全撒在 +Z 背光面 —— 玩家一眼看去是一头没有斑的黄鹿。
	var body_spots := [
		{"dir": Vector3(-0.30, 0.74, -0.60), "ang": 0.26, "lobe": 3, "wob": 0.20, "phase": 0.4},
		{"dir": Vector3(0.36, 0.62, -0.70), "ang": 0.24, "lobe": 4, "wob": 0.18, "phase": 1.3},
		{"dir": Vector3(-0.64, 0.12, -0.76), "ang": 0.24, "lobe": 3, "wob": 0.22, "phase": 2.4},
		{"dir": Vector3(0.16, -0.34, -0.93), "ang": 0.22, "lobe": 5, "wob": 0.18, "phase": 0.8},
		{"dir": Vector3(-0.86, -0.24, -0.44), "ang": 0.20, "lobe": 4, "wob": 0.20, "phase": 1.9},
		{"dir": Vector3(-0.95, 0.28, -0.16), "ang": 0.22, "lobe": 3, "wob": 0.22, "phase": 2.9},
		# 背面两块：镜头绕到另一边时也不至于是一片纯黄
		{"dir": Vector3(0.42, 0.30, 0.86), "ang": 0.26, "lobe": 4, "wob": 0.20, "phase": 0.6},
		{"dir": Vector3(-0.28, -0.10, 0.95), "ang": 0.22, "lobe": 3, "wob": 0.20, "phase": 1.6},
	]
	_ball_spotty(st, body_c, body_r, coat, spot, body_spots, 24, 13)

	# ---- 脖子：从肩上斜伸到 1.10，半径 0.072 → 0.042 ----
	var nb := Vector3(0.140, 0.620, 0.0)
	var nt := Vector3(0.255, 1.100, 0.0)
	var steps := 20
	# 脖子上的斑不能像身子那样"一大块"：脖子最细处半径只有 0.042，
	# 给 0.5 弧度的斑等于把整圈糊住，一串球叠起来就是一根深棕色的松果。
	# 改成每颗球**两列**小斑、绕脖子轴逐颗错开一点 —— 像真长颈鹿那样
	# 顺着脖子排成一溜溜的斜行，斑与斑之间留出体色。
	for i in steps + 1:
		var u := float(i) / float(steps)
		var rr: float = lerpf(0.072, 0.042, u)
		# 绕脖子轴转的角：每颗球推进 0.30 弧度，21 颗正好绕一圈半
		var spin: float = 0.30 * float(i)
		var nspots: Array = []
		for k in 2:
			var a: float = spin + PI * float(k)
			nspots.append({
				"dir": Vector3(cos(a) * 0.55, 0.0, sin(a)),
				"ang": 0.34,
				"lobe": 3,
				"wob": 0.20,
				"phase": float(i) * 0.7,
			})
		_ball_spotty(st, nb.lerp(nt, u), Vector3(rr, rr, rr * 0.90),
			coat, spot, nspots, 16, 10)

	# ---- 头：口鼻朝 +X（和它要吃的彩虹接上）----
	_ball_scaled(st, Vector3(0.285, 1.135, 0), Vector3(0.072, 0.056, 0.050), coat, 11, 6)
	_ball_scaled(st, Vector3(0.348, 1.112, 0), Vector3(0.044, 0.035, 0.035), muzzle, 9, 5)
	for s in [-1.0, 1.0]:
		# 眼睛
		_ball(st, Vector3(0.302, 1.156, s * 0.038), 0.0115, Color("3a352f"), 1.0, 6, 4)
		# 角：头顶那两只小天线，末端带一颗球
		_strut(st, Vector3(0.272, 1.176, s * 0.020), Vector3(0.262, 1.222, s * 0.024),
			0.008, coat_d)
		_ball(st, Vector3(0.262, 1.226, s * 0.024), 0.014, spot, 1.0, 6, 4)
		# 耳朵
		_ball_scaled(st, Vector3(0.250, 1.166, s * 0.054), Vector3(0.026, 0.012, 0.032),
			coat_d, 7, 4)

	# ---- 尾巴 + 一撮须 ----
	_strut(st, Vector3(-0.195, 0.600, 0.0), Vector3(-0.235, 0.440, 0.018), 0.008, coat_d)
	_ball_scaled(st, Vector3(-0.238, 0.418, 0.020), Vector3(0.014, 0.026, 0.014), spot, 6, 4)

	# ---- 彩虹不在这里画 ----
	# 它要半透明，而整只长颈鹿是同一张不透明网格（一个材质）。
	# 半透明的面塞进不透明网格里，要么被当成实心、要么把身后的鹿身也一起
	# 透掉。所以彩虹单独建一片网格，挂在同一格上 —— 见 _giraffe_rainbow()。

## 彩虹：从地里拱起来，末端落进嘴里。单独一片网格，材质半透明。
static func _giraffe_rainbow(st: SurfaceTool) -> void:
	# 起点埋在土里（y 为负，收口看不见），控制点把它顶到头顶之上，终点是鼻尖
	var p0 := Vector3(-0.380, -0.050, 0.0)
	var pc := Vector3(-0.020, 1.820, 0.0)
	var p1 := Vector3(0.386, 1.100, 0.0)
	var seg_n := 22
	var pts: Array = []
	var nrms: Array = []
	for i in seg_n + 1:
		var u := float(i) / float(seg_n)
		var a := p0.lerp(pc, u)
		var b := pc.lerp(p1, u)
		pts.append(a.lerp(b, u))
	for i in seg_n:
		var tan: Vector3 = (pts[i + 1] - pts[i])
		tan.z = 0.0
		tan = tan.normalized()
		# 法线在 XY 平面上朝"外上方"转 90°
		nrms.append(Vector3(-tan.y, tan.x, 0.0))
	nrms.append(nrms[nrms.size() - 1] if not nrms.is_empty() else Vector3.UP)

	# 紫在内、红在外
	var bands := [
		Color("9a72c8"), Color("5b7fc4"), Color("6fb08a"),
		Color("e6d05a"), Color("e59a4e"), Color("d4615a"),
	]
	var bw := 0.026
	var half_z := 0.014
	for k in bands.size():
		var r0: float = float(k) * bw
		var r1: float = float(k) * bw + bw
		var col: Color = bands[k]
		for i in seg_n:
			var n0: Vector3 = nrms[i]
			var n1: Vector3 = nrms[i + 1]
			var a0: Vector3 = pts[i] + n0 * r0
			var a1: Vector3 = pts[i] + n0 * r1
			var b0: Vector3 = pts[i + 1] + n1 * r0
			var b1: Vector3 = pts[i + 1] + n1 * r1
			for zz in [-half_z, half_z]:
				var dz2 := Vector3(0, 0, zz)
				_quad(st, a0 + dz2, a1 + dz2, b1 + dz2, b0 + dz2, col)
			# 带子的两条侧边：从侧面看才有厚度
			_quad(st, a0 + Vector3(0, 0, -half_z), b0 + Vector3(0, 0, -half_z),
				b0 + Vector3(0, 0, half_z), a0 + Vector3(0, 0, half_z), col)
			_quad(st, a1 + Vector3(0, 0, -half_z), b1 + Vector3(0, 0, -half_z),
				b1 + Vector3(0, 0, half_z), a1 + Vector3(0, 0, half_z), col)
	# 咬住的那一点白光
	_ball(st, p1, 0.024, Color(1, 1, 1, 1), 1.0, 8, 5)


## 彩虹的材质：半透明 + 不受光（它该像一道光，而不是一块塑料板）。
## 顶点色仍然当颜色用，透明度统一压在 0.55 —— 太透就看不见了，
## 太实又回到"一道彩色的板子"。
static func _rainbow_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 0.55)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


# --------------------------------------------------------------------------
# 活得比主人长的乌龟：一只老龟，背上驮着主人的小棺材
# --------------------------------------------------------------------------

static func _turtle(st: SurfaceTool, rng: DeterministicRNG) -> void:
	var skin := Color("8b9c6c")
	var skin_d := Color("6d7d52")
	var shell := Color("5f7a52")
	var shell_d := Color("455e3c")
	var shell_l := Color("8fa76e")
	var wood := Color("7b5437")
	var wood_l := Color("96704a")
	var wood_d := Color("5b3c25")
	var brass := Color("c9a24a")
	var strap := Color("4a3623")

	# 四条腿：短短的柱子，从壳底下探出来
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(st, Vector3(sx * 0.160, 0.0, sz * 0.190), 0.052, 0.044, 0.135,
				skin_d, 7)
			_ball(st, Vector3(sx * 0.160, 0.014, sz * 0.190), 0.050,
				skin_d.darkened(0.08), 0.45, 7, 4)

	# 脖子 + 头（朝 -Z）：龟壳的长轴是 Z（0.63 长、0.49 宽），
	# 头当然要长在长轴的一端。原来把头伸到 +X 的侧面去了 ——
	# 一是解剖上就不对，二是等距镜头在 -Z 那一侧，侧脸看过去正好没有五官。
	_strut(st, Vector3(0.0, 0.222, -0.168), Vector3(0.0, 0.300, -0.298),
		0.045, skin)
	var hc := Vector3(0.0, 0.322, -0.388)
	# 头比脖子粗一截，否则两截连成一根绿香肠，远看没有脑袋
	_ball_scaled(st, hc, Vector3(0.066, 0.072, 0.082), skin, 12, 7)
	# 口鼻一块浅色，脸上才有层次
	_ball_scaled(st, hc + Vector3(0.0, -0.016, -0.050),
		Vector3(0.040, 0.028, 0.034), skin.lightened(0.14), 8, 5)
	for s in [-1.0, 1.0]:
		# 眼睛：黑眼珠 + 一点高光。白眼球在这个"亮纸"场景里和受光的绿皮
		# 几乎同亮度，远看等于没有；深色反而一眼就认得出来。
		var nd: Vector3 = Vector3(float(s) * 0.62, 0.40, -0.68).normalized()
		var e0: Vector3 = hc + Vector3(nd.x * 0.066, nd.y * 0.072, nd.z * 0.082) \
			- nd * 0.006
		_ball(st, e0, 0.024, Color("2b251d"), 1.0, 8, 5)
		_ball(st, e0 + nd * 0.014 + Vector3(0.0, 0.006, 0.0), 0.008,
			Color("fbf6e8"), 1.0, 6, 4)
		# 眼上一小块浅色，远看才分得清"眼睛"和"壳纹"
		_ball(st, hc + Vector3(nd.x * 0.066, nd.y * 0.072 + 0.020, nd.z * 0.082),
			0.012, skin.lightened(0.20), 0.55, 6, 3)
	# 嘴缝
	_box(st, Vector3(0.0, 0.288, -0.452), Vector3(0.040, 0.006, 0.028), skin_d)
	# 尾巴
	_strut(st, Vector3(0.0, 0.150, 0.230), Vector3(0.0, 0.078, 0.318), 0.020,
		skin_d)

	# 壳：压扁的大椭球 + 一圈裙边（龟壳的边缘是往外的，不是收口的）
	var shell_c := Vector3(0, 0.205, 0)
	var shell_r := Vector3(0.245, 0.140, 0.315)
	_cyl(st, Vector3(0, 0.140, 0), 0.258, 0.248, 0.055, shell_d, 18)

	# 壳纹：和牛斑同一套做法 —— 不是贴片，是壳这个球自己的顶点色。
	# 底色取浅、斑取深，斑与斑之间留出来的浅色就是"甲片之间那道缝"。
	var plates := [
		{"dir": Vector3(0.0, 1.0, 0.0), "ang": 0.36},
		{"dir": Vector3(0.55, 0.82, 0.0), "ang": 0.36},
		{"dir": Vector3(-0.55, 0.82, 0.0), "ang": 0.36},
		{"dir": Vector3(0.0, 0.80, 0.60), "ang": 0.36},
		{"dir": Vector3(0.0, 0.80, -0.60), "ang": 0.36},
		{"dir": Vector3(0.60, 0.58, 0.60), "ang": 0.34},
		{"dir": Vector3(-0.60, 0.58, 0.60), "ang": 0.34},
		{"dir": Vector3(0.60, 0.58, -0.60), "ang": 0.34},
		{"dir": Vector3(-0.60, 0.58, -0.60), "ang": 0.34},
	]
	_ball_spotty(st, shell_c, shell_r, shell_l, Color("40593a"), plates, 24, 13)

	# ---- 棺材 / 人 ----
	# 乌龟任务做完之后，壳上那口棺材里坐起来一个人（见 _turtle_person）。
	if turtle_raised:
		_turtle_person(st)
	else:
		# 一口真正的棺：脚窄、肩宽、头略收的六边形轮廓，用 _prism_poly 拉出来。
		# 底面逐点跟着壳面的高度走（沉进壳里 1.2 公分），读起来是"用带子捆在壳上"。
		var out := [
			Vector2(0.052, -0.250),
			Vector2(0.104, 0.030),
			Vector2(0.082, 0.225),
			Vector2(-0.082, 0.225),
			Vector2(-0.104, 0.030),
			Vector2(-0.052, -0.250),
		]
		var bot: Array = []
		for q in out:
			var zz: float = (q as Vector2).y
			var kk: float = clampf(zz / 0.315, -1.0, 1.0)
			bot.append(0.205 + 0.140 * sqrt(maxf(0.0, 1.0 - kk * kk)) - 0.012)
		var lid_y := 0.360
		_prism_poly(st, out, bot, lid_y, wood)
		# 盖板：轮廓放大 7%，比箱体宽出一圈边
		var out2: Array = []
		for q in out:
			var qq: Vector2 = q
			out2.append(Vector2(qq.x * 1.07, qq.y * 1.03))
		var flat: Array = []
		for i in out2.size():
			flat.append(lid_y)
		_prism_poly(st, out2, flat, lid_y + 0.020, wood_l)
		# 盖上一枚黄铜小十字（落在宽的那一头 = 头朝里、脚朝外）
		_box(st, Vector3(0.0, lid_y + 0.028, 0.150), Vector3(0.014, 0.008, 0.086), brass)
		_box(st, Vector3(0.0, lid_y + 0.028, 0.172), Vector3(0.054, 0.008, 0.014), brass)
		# 两道深色皮带：贴着棺盖横过（只高出一公分），不额外拉斜撑 ——
		# 四条斜绳在这个俯角下会横跨棺盖连成一个 X，像搭了个脚手架。
		# 盖脊也一并去掉：它沿长轴走，和皮带叠在一起同样是个 X。
		for sz in [-0.062, 0.062]:
			_box(st, Vector3(0.0, lid_y + 0.026, sz), Vector3(0.244, 0.026, 0.022), strap)

	# 壳上几粒青苔：一只活得很久的龟，不是一件新玩具
	for i in 5:
		var a: float = rng.range_float(0.0, TAU)
		var rr: float = rng.range_float(0.19, 0.24)
		var kk3: float = clampf(rr / 0.245, 0.0, 1.0)
		var yy3: float = 0.205 + 0.140 * sqrt(maxf(0.0, 1.0 - kk3 * kk3))
		_ball(st, Vector3(cos(a) * rr, yy3 + rng.range_float(-0.010, 0.004),
			sin(a) * rr * 1.10), rng.range_float(0.014, 0.024),
			Color("8aa06a"), 0.45, 5, 3)


## 复活之后，壳上坐着的那个人。
## 盘腿坐在原来放棺材的位置，手搭在膝上，脸朝 -Z（镜头这一侧）。
## 做得比他身下这口棺材小一点 —— 棺材是"装得下一个人的盒子"，
## 人坐起来只占它一半，才读得出"从盒子里坐起来"。
static func _turtle_person(st: SurfaceTool) -> void:
	var skin := Color("e6c1a0")
	var shirt := Color("eee6d2")
	var shirt_d := Color("cfc6b0")
	var pants := Color("6b6a5c")
	var hair := Color("4a3a2c")
	var ink := Color("2b251d")

	# 盘着的腿：两条大腿从胯往两侧铺开，小腿折回来
	for s in [-1.0, 1.0]:
		_strut(st, Vector3(s * 0.026, 0.352, 0.030), Vector3(s * 0.105, 0.336, -0.070),
			0.040, pants)
		_strut(st, Vector3(s * 0.105, 0.336, -0.070), Vector3(s * 0.038, 0.316, -0.155),
			0.033, pants.darkened(0.06))
		# 脚
		_ball_scaled(st, Vector3(s * 0.030, 0.316, -0.176),
			Vector3(0.034, 0.024, 0.040), Color("8a7a62"), 7, 4)

	# 身子
	_ball_scaled(st, Vector3(0, 0.430, 0.010), Vector3(0.088, 0.088, 0.070), shirt, 11, 6)
	# 衣襟
	_box(st, Vector3(0, 0.440, -0.062), Vector3(0.016, 0.130, 0.014), shirt_d)
	# 两只手搭在膝上
	for s in [-1.0, 1.0]:
		_strut(st, Vector3(s * 0.076, 0.470, 0.000), Vector3(s * 0.100, 0.372, -0.078),
			0.026, shirt)
		_ball(st, Vector3(s * 0.104, 0.360, -0.100), 0.030, skin, 1.0, 7, 4)

	# 脖子 + 头
	_cyl(st, Vector3(0, 0.492, 0.006), 0.030, 0.032, 0.040, skin, 7)
	var hc := Vector3(0, 0.560, -0.006)
	_ball_scaled(st, hc, Vector3(0.062, 0.066, 0.060), skin, 11, 6)
	# 头发：后脑一顶，额前一小撮
	_ball_scaled(st, hc + Vector3(0, 0.020, 0.018), Vector3(0.063, 0.056, 0.058),
		hair, 10, 5)
	_box(st, Vector3(0, 0.606, -0.052), Vector3(0.070, 0.016, 0.024), hair)
	# 五官：刚醒来的样子 —— 眼睛半睁，嘴是一条短短的笑
	for s in [-1.0, 1.0]:
		_ball(st, Vector3(s * 0.024, 0.566, -0.056), 0.009, ink, 1.0, 6, 4)
	_box(st, Vector3(0, 0.532, -0.058), Vector3(0.030, 0.007, 0.010), Color("b98b74"))


# --------------------------------------------------------------------------
# 石中剑：一块石头里插着一把剑，天黑了剑会亮
# --------------------------------------------------------------------------

static func _sword(st: SurfaceTool) -> void:
	var rock := Color("b6b0a3")
	var rock_d := Color("948e80")
	var rock_l := Color("c9c3b5")
	# 石头：一大两小挤在一起，中间留一道插剑的缝
	_ball_scaled(st, Vector3(0, 0.135, 0), Vector3(0.270, 0.165, 0.240), rock, 14, 6)
	_ball_scaled(st, Vector3(0.120, 0.155, 0.080), Vector3(0.140, 0.115, 0.125),
		rock_d, 11, 5)
	_ball_scaled(st, Vector3(-0.115, 0.140, -0.075), Vector3(0.125, 0.105, 0.115),
		rock_l, 11, 5)
	# 石头根上一圈草
	_cyl(st, Vector3(0, 0.0, 0), 0.245, 0.232, 0.014, Color("6d7a55"), 14)

	# 真剑被拔走之后，石头里插着的是一把**假木剑** ——
	# 短、钝、歪，连护手都是木头削的。以前这里画的是"一把变成木头颜色的长剑"，
	# 看上去像剑锈了，一点也不好笑。现在它明显是被人随手削出来糊弄人的。
	if sword_wooden:
		_fake_wood_sword(st)
		return

	# 剑：从石缝里斜插着，朝 +X 倾一点。
	# 刃只露出石头以上那一段（原来 0.72 长，像一根白旗杆）。
	var tilt := 0.10
	var hilt_y := 0.70
	var base := Vector3(-0.010, 0.16, 0.0)
	var tip := base + Vector3(sin(tilt), cos(tilt), 0.0) * (hilt_y - 0.16)
	var axis := (tip - base).normalized()
	var mid := base.lerp(tip, 0.50)
	# 剑刃：钢材的灰蓝，不是接近白的浅灰 —— 浅灰在亮天光下看着像一块磨砂玻璃。
	# 刃口两侧各一条更亮的面，中脊压暗，才有"剑"的断面感。
	var blade := Color("9a6b3f") if sword_wooden else Color("a9b3bc")
	var blade_d := Color("7f5430") if sword_wooden else Color("7d8791")
	var edge := Color("c69a68") if sword_wooden else Color("dfe6ea")
	_box_rot(st, mid, Vector3(0.086, 0.545, 0.026), blade, -tilt, 2)
	# 中脊一条深色，剑才有"面"
	_box_rot(st, mid + Vector3(0.004, 0.0, 0.0), Vector3(0.022, 0.532, 0.030),
		blade_d, -tilt, 2)
	# 两条刃口：贴在最外侧的一层亮线
	for s in [-1.0, 1.0]:
		_box_rot(st, mid + Vector3(s * 0.040, 0.0, 0.0),
			Vector3(0.010, 0.540, 0.022), edge, -tilt, 2)
	# 剑尖：收窄的一小段
	_box_rot(st, tip + axis * 0.014, Vector3(0.046, 0.062, 0.024), blade, -tilt, 2)
	# 护手（横着的一段，两头各压一颗小球当收口）
	var guard := tip + axis * 0.028
	_box_rot(st, guard, Vector3(0.238, 0.026, 0.044), Color("b6923f"), -tilt, 2)
	for s in [-1.0, 1.0]:
		_ball(st, guard + Vector3(0.0, 0.0, s * 0.112), 0.021,
			Color("b6923f"), 0.8, 6, 4)
	# 柄 + 柄头
	_box_rot(st, guard + axis * 0.074, Vector3(0.040, 0.118, 0.040),
		Color("6b4a30"), -tilt, 2)
	_ball(st, guard + axis * 0.146, 0.032, Color("c9a24a"), 1.0, 8, 5)


## 石中剑的夜光：沿剑身的一层冷光 + 脚下一小片光斑。
## 全用 GhibliStyle 的加色光斑（白天透明、夜里亮起来），不额外加发光球 ——
## 一颗白球挂在剑中间，白天看像剑上穿了颗高尔夫球。
## 石头里的假木剑：一截没削完的木条，钝头，护手是两片木片钉上去的，
## 柄上还留着没磨平的节疤。整把剑是歪的 —— 摆明了不值钱。
static func _fake_wood_sword(st: SurfaceTool) -> void:
	var wood := Color("c09257")
	var wood_d := Color("966b39")
	var wood_l := Color("d8ad72")
	var tilt := 0.24
	var base := Vector3(-0.010, 0.22, 0.0)
	var axis := Vector3(sin(tilt), cos(tilt), 0.0)
	var tip := base + axis * 0.38
	var mid := base.lerp(tip, 0.5)

	# 剑身：比真剑短一截、粗一倍，一眼看出是木条
	_box_rot(st, mid, Vector3(0.080, 0.330, 0.038), wood, -tilt, 2)
	# 木纹：一条浅、一条深，别做太整齐
	_box_rot(st, mid + Vector3(0.013, 0.0, 0.021), Vector3(0.014, 0.300, 0.006),
		wood_l, -tilt, 2)
	_box_rot(st, mid - Vector3(0.017, 0.0, 0.021), Vector3(0.010, 0.230, 0.006),
		wood_d, -tilt, 2)
	# 钝头：顶上是个圆乎乎的木疙瘩，没有剑尖
	_ball(st, tip, 0.042, wood_d, 1.0, 8, 5)
	# 护手：两片木片横着钉上去，一边比另一边长（削歪了）
	_box_rot(st, tip - axis * 0.050, Vector3(0.225, 0.032, 0.050), wood_d, -tilt, 2)
	_box_rot(st, tip - axis * 0.050 + Vector3(0.104, 0.0, 0.0),
		Vector3(0.066, 0.030, 0.046), wood, -tilt + 0.22, 2)
	# 柄：短一截，柄头是一个节疤
	_box_rot(st, tip - axis * 0.098, Vector3(0.036, 0.080, 0.036), wood_d, -tilt, 2)
	_ball(st, tip - axis * 0.146, 0.032, wood, 0.9, 8, 5)


static func _sword_glow(parent: Node3D) -> void:
	var off = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := GhibliStyle.light_pool_material()

	# 剑身外的一层光晕：两片交叉的竖直光斑，绕剑一圈都看得见
	for yy in [0.30, 0.52]:
		var g1 := MeshInstance3D.new()
		g1.mesh = GhibliStyle.glow_patch(0.16, 0.30, "xy",
			Color(0.76, 0.90, 1.0, 0.50), 14, true)
		g1.position = Vector3(0.02, yy, 0.0)
		g1.material_override = mat
		g1.cast_shadow = off
		parent.add_child(g1)
	var g2 := MeshInstance3D.new()
	g2.mesh = GhibliStyle.glow_patch(0.16, 0.30, "xy",
		Color(0.76, 0.90, 1.0, 0.50), 14, true)
	g2.position = Vector3(0.02, 0.40, 0.0)
	g2.quaternion = GhibliStyle.face_quat(Vector3(1, 0, 0))
	g2.material_override = mat
	g2.cast_shadow = off
	parent.add_child(g2)

	# 脚下的一小片冷光
	var pool := MeshInstance3D.new()
	pool.mesh = GhibliStyle.glow_patch(0.34, 0.30, "xz",
		Color(0.72, 0.86, 1.0, 0.55), 18)
	pool.position = Vector3(0.0, 0.022, 0.0)
	pool.material_override = mat
	pool.cast_shadow = off
	parent.add_child(pool)

# --------------------------------------------------------------------------
# 几何小工具
# --------------------------------------------------------------------------
static func _v(st: SurfaceTool, p: Vector3, n: Vector3, c: Color) -> void:
	st.set_color(c)
	st.set_normal(n)
	st.add_vertex(p)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()
	_v(st, a, n, col)
	_v(st, b, n, col)
	_v(st, c, n, col)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	_quad(st, p[4], p[5], p[6], p[7], col)   # +z
	_quad(st, p[1], p[0], p[3], p[2], col)   # -z
	_quad(st, p[5], p[1], p[2], p[6], col)   # +x
	_quad(st, p[0], p[4], p[7], p[3], col)   # -x
	_quad(st, p[3], p[7], p[6], p[2], col)   # +y
	_quad(st, p[0], p[1], p[5], p[4], col)   # -y


## 把一个凸多边形（XZ 平面上的点列，Vector2 的 y 当 z 用）沿 Y 拉成柱体。
##
## 棺材的六边形轮廓只能这样做出来：用几个等宽的箱子去拼，永远是一排台阶。
## ys_bot 允许每个点单独给底高 —— 棺材要贴着龟壳这种曲面，平底的话
## 要么中间埋掉半截，要么两头悬空一寸。
static func _prism_poly(st: SurfaceTool, pts: Array, ys_bot: Array, y_top: float,
		col: Color, cap_col: Color = Color(-1, -1, -1)) -> void:
	var n := pts.size()
	var cc: Color = col if cap_col.r < 0.0 else cap_col
	var cx := 0.0
	var cz := 0.0
	var cy := 0.0
	for i in n:
		var q: Vector2 = pts[i]
		cx += q.x
		cz += q.y
		cy += float(ys_bot[i])
	cx /= float(n)
	cz /= float(n)
	cy /= float(n)
	# 侧面
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var e := b - a
		var nrm := Vector3(e.y, 0.0, -e.x).normalized()
		if nrm.dot(Vector3((a.x + b.x) * 0.5 - cx, 0.0, (a.y + b.y) * 0.5 - cz)) < 0.0:
			nrm = -nrm
		var ya: float = ys_bot[i]
		var yb: float = ys_bot[(i + 1) % n]
		_v(st, Vector3(a.x, ya, a.y), nrm, col)
		_v(st, Vector3(b.x, yb, b.y), nrm, col)
		_v(st, Vector3(b.x, y_top, b.y), nrm, col)
		_v(st, Vector3(a.x, ya, a.y), nrm, col)
		_v(st, Vector3(b.x, y_top, b.y), nrm, col)
		_v(st, Vector3(a.x, y_top, a.y), nrm, col)
	# 顶面 / 底面
	for i in n:
		var a2: Vector2 = pts[i]
		var b2: Vector2 = pts[(i + 1) % n]
		_v(st, Vector3(a2.x, y_top, a2.y), Vector3.UP, cc)
		_v(st, Vector3(b2.x, y_top, b2.y), Vector3.UP, cc)
		_v(st, Vector3(cx, y_top, cz), Vector3.UP, cc)
		_v(st, Vector3(a2.x, float(ys_bot[i]), a2.y), Vector3.DOWN, cc)
		_v(st, Vector3(cx, cy, cz), Vector3.DOWN, cc)
		_v(st, Vector3(b2.x, float(ys_bot[(i + 1) % n]), b2.y), Vector3.DOWN, cc)


## 绕 Z 轴（axis=2）或 X 轴（axis=0）旋转过的盒子
static func _box_rot(st: SurfaceTool, center: Vector3, size: Vector3, col: Color,
		ang: float, axis: int = 2) -> void:
	var h := size * 0.5
	var raw := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var ca := cos(ang)
	var sa := sin(ang)
	var p: Array = []
	for v in raw:
		var q: Vector3
		if axis == 2:
			q = Vector3(v.x * ca - v.y * sa, v.x * sa + v.y * ca, v.z)
		else:
			q = Vector3(v.x, v.y * ca - v.z * sa, v.y * sa + v.z * ca)
		p.append(center + q)
	_quad(st, p[4], p[5], p[6], p[7], col)
	_quad(st, p[1], p[0], p[3], p[2], col)
	_quad(st, p[5], p[1], p[2], p[6], col)
	_quad(st, p[0], p[4], p[7], p[3], col)
	_quad(st, p[3], p[7], p[6], p[2], col)
	_quad(st, p[0], p[1], p[5], p[4], col)


static func _ball(st: SurfaceTool, c: Vector3, r: float, col: Color, squash: float = 1.0,
		seg: int = 10, bands: int = 6) -> void:
	_ball_scaled(st, c, Vector3(r, r * squash, r), col, seg, bands)


static func _ball_scaled(st: SurfaceTool, c: Vector3, rad: Vector3, col: Color,
		seg: int = 10, bands: int = 6, flat_col: bool = false) -> void:
	var rows: Array = []
	for b in bands + 1:
		var phi: float = PI * float(b) / float(bands)
		var row: Array = []
		for s in seg:
			var th: float = TAU * float(s) / float(seg)
			row.append(Vector3(sin(phi) * cos(th) * rad.x,
				cos(phi) * rad.y, sin(phi) * sin(th) * rad.z))
		rows.append(row)
	for b in bands:
		var shade := 1.0 if flat_col else 0.92 + 0.12 * (1.0 - float(b) / float(bands))
		var cc := Color(col.r * shade, col.g * shade, col.b * shade)
		var rb: Array = rows[b]
		var rb1: Array = rows[b + 1]
		for s in seg:
			var s2: int = (s + 1) % seg
			var a: Vector3 = c + (rb[s] as Vector3)
			var bb: Vector3 = c + (rb[s2] as Vector3)
			var c2: Vector3 = c + (rb1[s2] as Vector3)
			var d: Vector3 = c + (rb1[s] as Vector3)
			_tri_smooth(st, a, bb, c2, c, cc)
			_tri_smooth(st, a, c2, d, c, cc)


## 贴在任意表面上的一枚薄圆片（月球的坑、地面的光斑都用它）。
## 它没有厚度，所以不会像小球那样凸出来 —— 看上去就是"画在表面上的一个圆"。
static func _disc_on(st: SurfaceTool, c: Vector3, nrm: Vector3, r: float,
		col: Color, seg: int = 10) -> void:
	var up := Vector3.UP if absf(nrm.y) < 0.9 else Vector3.RIGHT
	var e1: Vector3 = nrm.cross(up).normalized()
	var e2: Vector3 = nrm.cross(e1).normalized()
	for s in seg:
		var a0: float = TAU * float(s) / float(seg)
		var a1: float = TAU * float(s + 1) / float(seg)
		_tri(st, c, c + e1 * cos(a0) * r + e2 * sin(a0) * r,
			c + e1 * cos(a1) * r + e2 * sin(a1) * r, col)


static func _tri_smooth(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		center: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	# 退化判断的阈值必须**极小**。原来写的是 1e-7，而半径两公分的球
	# （眼球、鼻孔、小铆钉）三角形叉积的平方只有 1e-8 量级 ——
	# 整颗球都被当成退化三角形丢掉。牛和马的眼睛一直是"没有"的，就是这个原因。
	if n.length_squared() < 1e-14:
		return
	_v(st, a, (a - center).normalized(), col)
	_v(st, b, (b - center).normalized(), col)
	_v(st, c, (c - center).normalized(), col)


## 带斑纹的球：斑**长在球本身的顶点颜色里**，不是另贴一片上去。
##
## 早先试过两种写法，都不行：
##   · 压扁的小球贴上去 —— 远看是一身鼓包，"像长了疙瘩"；
##   · 沿曲面另建一片贴片 —— 抬低了会被自己的身体顶穿（斑中间透出体色，
##     远看是"黑圈白心"），抬高了整块浮在皮上，像贴了一枚硬币。
## 干脆不让它成为"另一层皮"：同一个球，落在斑里的顶点直接给斑的颜色。
## 于是斑和身体是同一个曲面，永远不会有缝、有影子、有穿透；
## 边缘按顶点插值，正好是这种低模画风里"画上去的一块"。
##
## spots: [{"dir": Vector3, "ang": float}]，dir 是斑心方向（球心往外指），
## ang 是角半径（弧度）。
static func _ball_spotty(st: SurfaceTool, c: Vector3, rad: Vector3, col: Color,
		spot_col: Color, spots: Array, seg: int = 20, bands: int = 11) -> void:
	var rows: Array = []
	for b in bands + 1:
		var phi: float = PI * float(b) / float(bands)
		var row: Array = []
		for s in seg:
			var th: float = TAU * float(s) / float(seg)
			row.append(Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th)))
		rows.append(row)
	for b in bands:
		var shade := 0.92 + 0.12 * (1.0 - float(b) / float(bands))
		var cc := Color(col.r * shade, col.g * shade, col.b * shade)
		var sc := Color(spot_col.r * shade, spot_col.g * shade, spot_col.b * shade)
		var rb: Array = rows[b]
		var rb1: Array = rows[b + 1]
		for s in seg:
			var s2: int = (s + 1) % seg
			var ds: Array = [rb[s], rb[s2], rb1[s2], rb1[s]]
			var ps: Array = []
			var ns: Array = []
			var cs: Array = []
			for d in ds:
				var dv: Vector3 = d
				var p := c + Vector3(dv.x * rad.x, dv.y * rad.y, dv.z * rad.z)
				ps.append(p)
				ns.append(_ellip_normal(c, rad, p))
				cs.append(sc if _in_spot(dv, spots) else cc)
			# 每格的四个顶点各自定色 → 边缘落在格子里插值，看起来是"画上去的"
			_v(st, ps[0], ns[0], cs[0])
			_v(st, ps[1], ns[1], cs[1])
			_v(st, ps[2], ns[2], cs[2])
			_v(st, ps[0], ns[0], cs[0])
			_v(st, ps[2], ns[2], cs[2])
			_v(st, ps[3], ns[3], cs[3])


## 判断球面上的单位方向 d 是否落在某块斑里。
##
## 只做"到斑心的角距离 < ang"会得到一个正圆 —— 正圆贴在牛羊身上像波点布。
## 真斑块是有棱有角的：给每块斑加一层 lobes/wob 的极坐标抖动，
## 角半径随绕斑心的方位角变化，边缘就变成 3~5 边的歪多边形。
##
## spots: [{"dir": Vector3, "ang": float, "lobe": int, "wob": float, "phase": float}]
static func _in_spot(d: Vector3, spots: Array) -> bool:
	for sp in spots:
		var dir: Vector3 = (sp["dir"] as Vector3).normalized()
		var ang := float(sp["ang"])
		var dot: float = d.dot(dir)
		var lobe := int(sp.get("lobe", 0))
		var wob := float(sp.get("wob", 0.0))
		if lobe < 2 or wob <= 0.0:
			if dot > cos(ang):
				return true
			continue
		var ad: float = acos(clampf(dot, -1.0, 1.0))
		# 先按最大/最小半径快速否掉，省掉大半的三角函数
		if ad > ang * (1.0 + wob):
			continue
		if ad < ang * (1.0 - wob):
			return true
		var u: Vector3 = Vector3.UP.cross(dir)
		if u.length_squared() < 0.0001:
			u = Vector3.RIGHT.cross(dir)
		u = u.normalized()
		var v: Vector3 = dir.cross(u)
		var th: float = atan2(d.dot(v), d.dot(u))
		if ad < ang * (1.0 + wob * sin(float(lobe) * th + float(sp.get("phase", 0.0)))):
			return true
	return false


## 椭球在 p 点的法线（不是 p - 球心：压扁的球上两者方向不一样）
static func _ellip_normal(c: Vector3, rad: Vector3, p: Vector3) -> Vector3:
	var q := p - c
	return Vector3(q.x / maxf(rad.x * rad.x, 0.000001),
		q.y / maxf(rad.y * rad.y, 0.000001),
		q.z / maxf(rad.z * rad.z, 0.000001)).normalized()


static func _cyl(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float,
		col: Color, seg: int = 10) -> void:
	var top := base + Vector3(0, h, 0)
	for s in seg:
		var a0: float = TAU * float(s) / float(seg)
		var a1: float = TAU * float(s + 1) / float(seg)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var p0 := base + d0 * r0
		var p1 := base + d1 * r0
		var q0 := top + d0 * r1
		var q1 := top + d1 * r1
		if r1 > 0.002:
			_v(st, p0, d0, col)
			_v(st, p1, d1, col)
			_v(st, q1, d1, col)
			_v(st, p0, d0, col)
			_v(st, q1, d1, col)
			_v(st, q0, d0, col)
			_v(st, q0, Vector3.UP, col)
			_v(st, q1, Vector3.UP, col)
			_v(st, top, Vector3.UP, col)
		else:
			var n: Vector3 = (d0 + d1).normalized()
			_v(st, p0, d0, col)
			_v(st, p1, d1, col)
			_v(st, q0, n, col)
		_v(st, p0, Vector3.DOWN, col)
		_v(st, base, Vector3.DOWN, col)
		_v(st, p1, Vector3.DOWN, col)


## 圆环（内圈 + 外圈 + 顶面），用于池壁这种"中间要装东西"的构件
static func _ring(st: SurfaceTool, base: Vector3, r_out: float, r_in: float, h: float,
		col: Color, seg: int = 16) -> void:
	var top := base + Vector3(0, h, 0)
	for s in seg:
		var a0: float = TAU * float(s) / float(seg)
		var a1: float = TAU * float(s + 1) / float(seg)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		# 外壁
		_v(st, base + d0 * r_out, d0, col)
		_v(st, base + d1 * r_out, d1, col)
		_v(st, top + d1 * r_out, d1, col)
		_v(st, base + d0 * r_out, d0, col)
		_v(st, top + d1 * r_out, d1, col)
		_v(st, top + d0 * r_out, d0, col)
		# 内壁（法线朝内）
		_v(st, base + d0 * r_in, -d0, col)
		_v(st, top + d1 * r_in, -d1, col)
		_v(st, base + d1 * r_in, -d1, col)
		_v(st, base + d0 * r_in, -d0, col)
		_v(st, top + d0 * r_in, -d0, col)
		_v(st, top + d1 * r_in, -d1, col)
		# 顶环
		_quad(st, top + d0 * r_out, top + d1 * r_out, top + d1 * r_in,
			top + d0 * r_in, col)


## 沿一条折线扫出一根**连续变径**的管子（脖子、尾巴、象鼻都用它）。
##
## 以前恐龙的脖子是"一串递减的球"叠出来的，远看就是一串珠子；
## 尾巴是三颗球，球与球之间还断着。管子是同一张曲面，接缝天然是通的。
## 曲线都在 XY 平面上（z 恒为 0），所以每一环只要"切线 + Z 轴"就能定基，
## 不会像自由曲线那样扭起来。
static func _tube(st: SurfaceTool, pts: Array, radii: Array, col: Color,
		sides: int = 14, subdiv: int = 5) -> void:
	if pts.size() < 2 or radii.size() < 2:
		return
	# Catmull-Rom 加密：两端各补一个重复控制点，曲线才会经过首尾
	var cps: Array = [pts[0]]
	for p in pts:
		cps.append(p)
	cps.append(pts[pts.size() - 1])
	var samples: Array = []
	for i in range(1, cps.size() - 2):
		var p0: Vector3 = cps[i - 1]
		var p1: Vector3 = cps[i]
		var p2: Vector3 = cps[i + 1]
		var p3: Vector3 = cps[i + 2]
		var ra: float = float(radii[clampi(i - 1, 0, radii.size() - 1)])
		var rb: float = float(radii[clampi(i, 0, radii.size() - 1)])
		for k in subdiv:
			var t := float(k) / float(subdiv)
			samples.append([_cr(p0, p1, p2, p3, t), lerpf(ra, rb, t)])
	samples.append([pts[pts.size() - 1], float(radii[radii.size() - 1])])

	# 每一环：位置、半径、XY 平面内的法向、Z 向
	var rings: Array = []
	var n := samples.size()
	for i in n:
		var p: Vector3 = samples[i][0]
		var pa: Vector3 = samples[maxi(0, i - 1)][0]
		var pb: Vector3 = samples[mini(n - 1, i + 1)][0]
		var tan: Vector3 = pb - pa
		if tan.length() < 0.00001:
			tan = Vector3(0, 1, 0)
		tan = tan.normalized()
		var e1 := Vector3(-tan.y, tan.x, 0.0)
		if e1.length() < 0.00001:
			e1 = Vector3(1, 0, 0)
		e1 = e1.normalized()
		var e2 := tan.cross(e1).normalized()
		rings.append([p, float(samples[i][1]), e1, e2])

	for i in n - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		var pa: Vector3 = a[0]
		var pb: Vector3 = b[0]
		var ra: float = a[1]
		var rb2: float = b[1]
		var a1: Vector3 = a[2]
		var a2: Vector3 = a[3]
		var b1: Vector3 = b[2]
		var b2: Vector3 = b[3]
		for s in sides:
			var t0: float = TAU * float(s) / float(sides)
			var t1: float = TAU * float(s + 1) / float(sides)
			var d0a: Vector3 = (a1 * cos(t0) + a2 * sin(t0)).normalized()
			var d1a: Vector3 = (a1 * cos(t1) + a2 * sin(t1)).normalized()
			var d0b: Vector3 = (b1 * cos(t0) + b2 * sin(t0)).normalized()
			var d1b: Vector3 = (b1 * cos(t1) + b2 * sin(t1)).normalized()
			var v00 := pa + d0a * ra
			var v01 := pa + d1a * ra
			var v10 := pb + d0b * rb2
			var v11 := pb + d1b * rb2
			_v(st, v00, d0a, col)
			_v(st, v01, d1a, col)
			_v(st, v11, d1b, col)
			_v(st, v00, d0a, col)
			_v(st, v11, d1b, col)
			_v(st, v10, d0b, col)
	# 两端的圆帽
	_ball(st, pts[0], float(radii[0]) * 0.98, col, 1.0, sides, maxi(4, sides / 2))
	_ball(st, pts[pts.size() - 1], float(radii[radii.size() - 1]) * 0.98, col,
		1.0, sides, maxi(4, sides / 2))


static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3)


## 两点之间的一根杆（用于支架、绳、辐条）
static func _strut(st: SurfaceTool, p0: Vector3, p1: Vector3, r: float, col: Color) -> void:
	var axis := p1 - p0
	var l: float = axis.length()
	if l < 0.0001:
		return
	var dir := axis / l
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var e1 := dir.cross(up).normalized()
	var e2 := dir.cross(e1).normalized()
	var seg := 6
	for s in seg:
		var a0: float = TAU * float(s) / float(seg)
		var a1: float = TAU * float(s + 1) / float(seg)
		var o0 := e1 * cos(a0) * r + e2 * sin(a0) * r
		var o1 := e1 * cos(a1) * r + e2 * sin(a1) * r
		var n0 := o0.normalized()
		var n1 := o1.normalized()
		_v(st, p0 + o0, n0, col)
		_v(st, p0 + o1, n1, col)
		_v(st, p1 + o1, n1, col)
		_v(st, p0 + o0, n0, col)
		_v(st, p1 + o1, n1, col)
		_v(st, p1 + o0, n0, col)
