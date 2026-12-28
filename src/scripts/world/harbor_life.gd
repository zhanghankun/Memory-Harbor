# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name HarborLife
extends RefCounted

## 港湾的"日常与故事"：把单纯的写心事 / 盖房子，接成一件件有头有尾的事。
##
## 六样东西都在这一层算（主场景只负责把它摆到界面上 / 地上）：
##   1. 故事线（居民心愿链）：邮差的信 / 面包房的夜灯 / 花店的一束花，各三步，
##      做完送一件**限定装饰**。步骤条件都是"单调"的：建成、办过活动、计数增长。
##   2. 每日小事：跟着当天天气与时刻走 —— 雨天湖边蘑菇、雪天脚印、晴夜流星、
##      晴天风筝、陌生人纸条。每天一次，点了才有。
##   3. 装饰套装 / 图鉴：同一主题的几件凑齐 = 一套，给一笔奖励，图鉴里能看进度。
##   4. 共建大地标：共建港湾里所有人心事合起来到门槛，听见灯塔亮。
##   5. 居民好感：每天点点居民头顶的气泡能熟一点，熟到"朋友"会给回话。
##   6. 时刻模式：跟随时间 / 黄昏 / 深夜 —— 只想安安静静看一会儿的时候用。
##
## 存档：`ACC.store_dir() / memory_harbor_life.json`（私人港湾一人一份、共建港湾一份）。
## 老存档没有这个文件 → 全部从默认值起，不影响任何已有玩法。

const ACC := preload("res://scripts/core/account.gd")
const VERSION := 1

static func save_path() -> String:
	return ACC.store_dir() + "memory_harbor_life.json"


# ==========================================================================
# 1. 故事线（居民心愿链）
# ==========================================================================
##
## 每条线固定三步：
##   built  建成某种功能建筑
##   host   在这栋楼办过一场活动
##   counter 某个计数（心愿 / 户数 / 装饰 / 朋友）比"走到这一步时"再多 need 个
## counter 会在第一次走到该步时记下当时的数（bases），之后只认"之后又多了多少"，
## 老存档里早就攒够的旧计数不会让故事线一开就自动通关。
const CHAINS := [
	{
		"id": "post", "name": "邮差的信", "reward_decor": "mailbox", "reward_points": 20,
		"done_line": "远方的回信到了。邮局门口立起一只红邮筒 —— 谁路过都能投一封信。",
		"story": [
			{"who": "阿禾", "quote": "以前寄一封信，要走到镇口等邮车。现在好了，信从这儿出发，一天就能到。",
				"think": "她没说的是，那封写给远方朋友的信，她在抽屉里放了三个冬天。"},
			{"who": "老周", "quote": "加开夜班？行啊，我这把老骨头再跑一趟，保证今天的信今天走。",
				"think": "他把邮包往肩上一甩，像年轻时那样。"},
			{"who": "小满", "quote": "我许的愿是……希望明年这个时候，还能收到你的回信。",
				"think": "她把愿望折成小方块，投进了红邮筒。"},
		],
		"done_story": {"who": "阿禾",
			"quote": "你看，回信真的到了 —— 原来把话说出口，世界真的会回答。",
			"think": "红邮筒立在邮局门口，像一颗不会熄的心。"},
		"steps": [
			{"type": "built", "kind": "post", "text": "建成一间邮局",
				"hint": "点「＋ 写一条心事」，把「这是：」换成「邮局」"},
			{"type": "host", "kind": "post", "text": "在邮局办一场活动",
				"hint": "点邮局 →「办一场活动」（花 5 港湾货币）"},
			{"type": "counter", "counter": "wishes", "need": 2, "text": "再完成 2 个居民心愿",
				"hint": "「社区」里的心愿，完成两个就好"},
		],
	},
	{
		"id": "bakery", "name": "面包房的夜灯", "reward_decor": "night_lamp", "reward_points": 20,
		"done_line": "面包房的灯亮到很晚。门口的夜灯从此给晚归的人留着。",
		"story": [
			{"who": "豆豆", "quote": "我每天天不亮就来闻第一炉面包，比闹钟还准。",
				"think": "其实她是怕错过第一炉出炉时那口热气。"},
			{"who": "春生", "quote": "今晚不关炉子！夜灯亮着，晚归的人顺着光就能找到热面包。",
				"think": "他把最后一盘面团推进炉子，抹了抹额头的汗。"},
			{"who": "阿福", "quote": "人多了，面包就得多烤两炉 —— 这镇上，总算有镇上的样子了。",
				"think": "他想起刚来那天，整条街上只有一盏灯。"},
		],
		"done_story": {"who": "春生",
			"quote": "灯就挂在门口吧。谁回来得晚，看见它就知道还有热的。",
			"think": "那盏灯从此没在半夜之前熄过。"},
		"steps": [
			{"type": "built", "kind": "bakery", "text": "建成一间面包房",
				"hint": "点「＋ 写一条心事」，把「这是：」换成「面包房」"},
			{"type": "host", "kind": "bakery", "text": "在面包房办一场活动",
				"hint": "点面包房 →「办一场活动」（花 5 港湾货币）"},
			{"type": "counter", "counter": "homes", "need": 10, "text": "让镇上再住进 10 户人家",
				"hint": "多写几条心事、往高楼里加层，居民就会搬来"},
		],
	},
	{
		"id": "flower", "name": "花店的一束花", "reward_decor": "flower_arch",
		"reward_points": 20,
		"done_line": "花店门口多了一道花环拱门。走过的人都说，镇子像被谁送了一束花。",
		"story": [
			{"who": "阿月", "quote": "开一间花店，就是给这条街摆一束不会谢的花。",
				"think": "她悄悄把开得最好的一枝，留给了第一个进门的客人。"},
			{"who": "秋姨", "quote": "门口摆几盆花，走过的脚步都会慢下来。",
				"think": "她挑了一盆最不起眼的，说这个命硬，好养活。"},
			{"who": "小舟", "quote": "我来这儿交到了两个朋友 —— 一个会送花，一个会听我说话。",
				"think": "他把这两个名字，写在了包花的旧报纸上。"},
		],
		"done_story": {"who": "阿月",
			"quote": "拱门上的花是我们一起扎的。以后谁从这儿过，都算收过一束花。",
			"think": "风一吹，花瓣落在纸面上，像给镇子盖了个章。"},
		"steps": [
			{"type": "built", "kind": "flower", "text": "建成一间花店",
				"hint": "点「＋ 写一条心事」，把「这是：」换成「花店」"},
			{"type": "counter", "counter": "decor", "need": 4, "text": "再摆下 4 件装饰",
				"hint": "「装饰」里换几件摆到纸上的空格"},
			{"type": "counter", "counter": "friends", "need": 2, "text": "和 2 位居民成为朋友",
				"hint": "点点居民头顶的气泡，每天能多熟一点；熟到「朋友」才算"},
		],
	},
	{
		"id": "police", "name": "夜里的巡逻灯", "reward_decor": "patrol_lamp",
		"reward_points": 20,
		"done_line": "深蓝的巡逻灯亮在了街角。走夜路的人说，看见那点光，心里就不慌了。",
		"story": [
			{"who": "老周", "quote": "路灯不够亮的地方，总得有人走两遍。",
				"think": "他今晚又绕了远路，把每一条巷子都看了一遍。"},
			{"who": "石头", "quote": "巡逻队今晚加一班！谁家灯坏了、谁家狗没拴，都跟我说。",
				"think": "其实他最喜欢的是街角那家面包房还亮着灯。"},
			{"who": "阿灯", "quote": "我许愿镇子一直这么平安 —— 巡不巡逻都平安。",
				"think": "写完他又添了一句：也保佑巡逻的人早点回家。"},
		],
		"done_story": {"who": "老周",
			"quote": "灯挂上去了，夜里走到哪儿都看得见路。这回可以早点收队了。",
			"think": "深蓝的灯柱立在那儿，像个不说话的人，替大家守着夜。"},
		"steps": [
			{"type": "built", "kind": "police", "text": "建成一间警察局",
				"hint": "点「＋ 写一条心事」，把「这是：」换成「警察局」"},
			{"type": "host", "kind": "police", "text": "在警察局办一场活动",
				"hint": "点警察局 →「办一场活动」（花 5 港湾货币）"},
			{"type": "counter", "counter": "wishes", "need": 3, "text": "再完成 3 个居民心愿",
				"hint": "「社区」里的心愿，完成三个就好"},
		],
	},
	{
		"id": "hospital", "name": "急诊室的长明灯", "reward_decor": "clinic_cross",
		"reward_points": 20,
		"done_line": "白底红十字的灯牌立在了医院门口。夜里从这儿过的人，都会下意识放轻脚步。",
		"story": [
			{"who": "阿麦", "quote": "有了医院，发烧的孩子不用再熬一整夜等天亮了。",
				"think": "她想起去年冬天那个夜里，抱着孩子跑遍整条街。"},
			{"who": "阿檐", "quote": "义诊日我排了第一个号，医生看了我的眼睛，说没大碍。",
				"think": "他走出门时，把那张挂号纸叠好放进了口袋。"},
			{"who": "小满", "quote": "人丁兴旺了，医院才养得起 —— 我得赶紧告诉家里人。",
				"think": "她把医院的灯，悄悄记进了给远方朋友的信里。"},
		],
		"done_story": {"who": "阿麦",
			"quote": "夜里从这儿路过，总看见那盏灯亮着。心里就踏实。",
			"think": "急诊室的长明灯，是这镇子对每个人说的那句：别怕，我在。"},
		"steps": [
			{"type": "built", "kind": "hospital", "text": "建成一间医院",
				"hint": "点「＋ 写一条心事」，把「这是：」换成「医院」"},
			{"type": "host", "kind": "hospital", "text": "在医院办一场活动",
				"hint": "点医院 →「办一场活动」（花 5 港湾货币）"},
			{"type": "counter", "counter": "homes", "need": 8, "text": "让镇上再住进 8 户人家",
				"hint": "多写几条心事、往高楼里加层，居民就会搬来"},
		],
	},
	{
		"id": "fire", "name": "消防队的铜钟", "reward_decor": "fire_bell",
		"reward_points": 20,
		"done_line": "木架上挂起一口铜钟。钟身擦得能照出人影 —— 愿它一年到头都不必响。",
		"story": [
			{"who": "石头", "quote": "卷帘门一响，我立马就醒了 —— 那是消防局在说：有我们在。",
				"think": "他每晚睡觉，都把鞋头朝外摆好。"},
			{"who": "阿福", "quote": "演习那天，孩子们跟着水带跑；我也学会了怎么关煤气。",
				"think": "这镇上，总算有人替大家把最坏的事提前想好了。"},
			{"who": "阿禾", "quote": "添了六件新摆设，房子新了，人心里也松快了。",
				"think": "她看着街上新挂的彩旗，忽然觉得这里真的像个家了。"},
		],
		"done_story": {"who": "春生",
			"quote": "铜钟挂上去了，挂在最高的屋脊上。愿它一年到头都不必响。",
			"think": "可是只要它一响，全街的人都会往同一个方向跑。"},
		"steps": [
			{"type": "built", "kind": "fire", "text": "建成一间消防局",
				"hint": "点「＋ 写一条心事」，把「这是：」换成「消防局」"},
			{"type": "host", "kind": "fire", "text": "在消防局办一场活动",
				"hint": "点消防局 →「办一场活动」（花 5 港湾货币）"},
			{"type": "counter", "counter": "decor", "need": 6, "text": "再摆下 6 件装饰",
				"hint": "「装饰」里换几件摆到纸上的空格"},
		],
	},
	{
		"id": "cafe", "name": "靠窗的那个座位", "reward_decor": "cafe_set",
		"reward_points": 20,
		"done_line": "遮阳伞下多了一张小圆桌和两把椅子。靠窗的座位，终于也等到了人。",
		"story": [
			{"who": "小舟", "quote": "咖啡馆的窗边有一张桌子，下午三点，光刚好落在咖啡上。",
				"think": "他喜欢看窗外的人走来走去，自己坐着，谁也不必等。"},
			{"who": "阿月", "quote": "办活动那天，门口加了四张桌子，咖啡续到半夜。",
				"think": "她给每一杯都多拉了一条奶花。"},
			{"who": "秋姨", "quote": "我有两个能一起喝咖啡的朋友了 —— 以前窗边的位子，都是给别人的。",
				"think": "她把椅子往里挪了挪，给旁边的人留出位置。"},
		],
		"done_story": {"who": "小舟",
			"quote": "伞撑起来了，桌子摆好了。这个座位，留给谁都可以。",
			"think": "靠窗的那个座位，等的人其实一直都在。"},
		"steps": [
			{"type": "built", "kind": "cafe", "text": "建成一间咖啡馆",
				"hint": "点「＋ 写一条心事」，把「这是：」换成「咖啡馆」"},
			{"type": "host", "kind": "cafe", "text": "在咖啡馆办一场活动",
				"hint": "点咖啡馆 →「办一场活动」（花 5 港湾货币）"},
			{"type": "counter", "counter": "friends", "need": 2, "text": "和 2 位居民成为朋友",
				"hint": "点点居民头顶的气泡，每天能多熟一点；熟到「朋友」才算"},
		],
	},
]


static func chain_def(id: String) -> Dictionary:
	for ch in CHAINS:
		if str(ch["id"]) == id:
			return ch
	return {}


# ==========================================================================
# 2. 每日小事（跟天气 / 时刻走）
# ==========================================================================
##
## 这一件的"种类"不存死：每天第一次看时按当天的天气和时刻定；一天之内天气变了
## （比如上午下雨、下午放晴）地上的小事会跟着换，但**每天只能收一次**。
const DAILY_EVENTS := {
	"mushroom": {"name": "雨后蘑菇", "reward": 2,
		"line": "湖边的草地上，一朵小蘑菇顶开了落叶。"},
	"snowprints": {"name": "雪地脚印", "reward": 2,
		"line": "雪地里一串小小的脚印，一直走到路灯下就停了。"},
	"meteor": {"name": "今晚的流星", "reward": 2,
		"line": "一颗流星从港湾上空划过去，快得来不及许愿。"},
	"kite": {"name": "断线的风筝", "reward": 2,
		"line": "不知谁家的风筝断了线，落在纸边上，还挂着半截红绳。"},
	"stranger": {"name": "陌生人的纸条", "reward": 1,
		"line": "路边压着一张纸条，上面有一句陌生人留下的话。"},
	# v21：今天的小事更多样 —— 不再"一种天气只配一种小事"
	"puddle": {"name": "路边的小水洼", "reward": 2,
		"line": "路上积了一小汪水，里面装着一小片天。"},
	"paperboat": {"name": "湖边的纸船", "reward": 2,
		"line": "湖面上漂着一只折得歪歪的纸船，还没被水打湿。"},
	"snowman": {"name": "小小的雪人", "reward": 2,
		"line": "有人堆了个拳头大的雪人，胡萝卜鼻子歪在一边。"},
	"firefly": {"name": "草丛里的萤火虫", "reward": 2,
		"line": "草丛里有一点绿光，忽明忽暗，像在等人发现。"},
	"lantern": {"name": "路灯下的小灯笼", "reward": 2,
		"line": "路灯边挂着一盏迷路的小灯笼，还亮着暖暖的光。"},
	"dandelion": {"name": "路边的蒲公英", "reward": 2,
		"line": "路边一朵蒲公英，风一过就散了一半。"},
	"cat": {"name": "晒太阳的橘猫", "reward": 2,
		"line": "一只橘猫占着最暖的那块纸面，尾巴尖轻轻一甩。"},
	"book": {"name": "长椅上的旧书", "reward": 2,
		"line": "长椅上摊着一本旧书，风翻到了同一页。"},
	"pinwheel": {"name": "转个不停的小风车", "reward": 2,
		"line": "不知谁插了一架纸风车，转得正起劲。"},
	"shell": {"name": "纸边的贝壳", "reward": 2,
		"line": "纸边上躺着一枚螺旋小贝壳，凑近还能听见海。"},
}

const STRANGER_LINES := [
	"等风的人，也会被风等到。",
	"你已经走了很远，歇一会儿也没关系。",
	"把想说的话写下来，它就不会只待在脑子里了。",
	"今天也有人在很远的地方，认真地生活着。",
	"愿你想念的人，也刚好在想你。",
	"慢慢来，海不会跑。",
]

const DAILY_GONE_TEXT := {
	"mushroom": "蘑菇已经收进口袋了 —— 明天再来湖边看看",
	"snowprints": "脚印还留在雪里 —— 明天说不定还有新的",
	"meteor": "流星已经落下去了 —— 明天夜里再抬头看看",
	"kite": "风筝已经收好了 —— 明天再来看有没有新的",
	"stranger": "纸条已经收进手账了 —— 看看上面写了什么",
	"puddle": "水洼里的小片天已经收好了 —— 明天再来看看",
	"paperboat": "纸船已经靠岸了 —— 明天也许还有新的一只",
	"snowman": "小雪人已经记在日记里了 —— 明天再来看看",
	"firefly": "萤火虫飞回草丛了 —— 明天夜里再来",
	"lantern": "小灯笼已经提走了 —— 明天再来看看",
	"dandelion": "蒲公英已经吹散了 —— 明天说不定还有一朵",
	"cat": "橘猫伸了个懒腰走开了 —— 明天也许还来",
	"book": "旧书已经合上了 —— 明天再来看看",
	"pinwheel": "小风车已经收好了 —— 明天再来看它转",
	"shell": "贝壳已经收进口袋了 —— 明天再来看看",
}


## 今天的小事是什么（v21：每天从"适合这种天气 / 时段"的几件里挑一件，
## 不再一种天气只对应一件小事）。同一份（天气、时刻、日期）永远算出同一件。
const DAILY_RAIN_POOL := ["mushroom", "puddle", "paperboat", "book"]
const DAILY_SNOW_POOL := ["snowprints", "snowman", "stranger"]
const DAILY_NIGHT_POOL := ["meteor", "firefly", "lantern", "stranger"]
const DAILY_DAY_POOL := ["kite", "stranger", "dandelion", "cat", "book",
	"pinwheel", "shell"]

static func daily_pool(wx_kind: int, hour: float) -> Array:
	if wx_kind == Weather.Kind.RAIN:
		return DAILY_RAIN_POOL
	if wx_kind == Weather.Kind.SNOW:
		return DAILY_SNOW_POOL
	var night: bool = hour >= 20.0 or hour < 5.0
	return DAILY_NIGHT_POOL if night else DAILY_DAY_POOL


static func daily_kind(wx_kind: int, hour: float, day: int) -> String:
	var pool: Array = daily_pool(wx_kind, hour)
	if pool.is_empty():
		return "stranger"
	var h: int = absi(DeterministicRNG.hash_text("daily_%d" % day))
	return str(pool[h % pool.size()])


static func stranger_line(day: int) -> String:
	var i: int = absi(DeterministicRNG.hash_text("stranger_%d" % day)) % STRANGER_LINES.size()
	return str(STRANGER_LINES[i])


static func daily_hint(kind: String, got: bool) -> String:
	if got:
		return str(DAILY_GONE_TEXT.get(kind, "今天的小事已经收下了 —— 明天再来看看"))
	match kind:
		"mushroom":
			return "雨停的湖边冒出一朵小蘑菇 —— 点它收下"
		"snowprints":
			return "路灯下多了一串小脚印 —— 点它收下"
		"meteor":
			return "天上划过一颗流星 —— 趁它落下之前点它"
		"kite":
			return "一只断线的风筝落在纸边上 —— 点它收下"
		"stranger":
			return "路边多了一张陌生人的纸条 —— 点它收下"
		"puddle":
			return "路边积了一汪小水洼 —— 点它收下"
		"paperboat":
			return "湖边漂着一只纸船 —— 点它收下"
		"snowman":
			return "雪地里站着个小雪人 —— 点它收下"
		"firefly":
			return "草丛里飞着一点萤火 —— 点它收下"
		"lantern":
			return "路灯边挂着一盏小灯笼 —— 点它收下"
		"dandelion":
			return "路边开了一朵蒲公英 —— 点它收下"
		"cat":
			return "一只橘猫在晒太阳 —— 点它收下"
		"book":
			return "长椅上摊着一本旧书 —— 点它收下"
		"pinwheel":
			return "路边插着一架小风车 —— 点它收下"
		"shell":
			return "纸边上躺着一枚小贝壳 —— 点它收下"
	return "今天的小事"


# ==========================================================================
# 3. 装饰套装 / 收藏图鉴
# ==========================================================================
const SETS := [
	{"id": "tea", "name": "湖畔茶会", "reward": 15,
		"desc": "有树荫、有长椅，还有听得到水声的喷泉",
		"items": ["garden", "park", "fountain"]},
	{"id": "lantern", "name": "灯火节", "reward": 20,
		"desc": "圣诞树、小月球和蘑菇小屋的窗灯一起亮",
		"items": ["xmas", "moon", "fairy"]},
	{"id": "fair", "name": "游乐场", "reward": 25,
		"desc": "风车转着，热气球飘着，摩天轮慢慢升上去",
		"items": ["ferris", "balloon", "windmill"]},
	{"id": "visitors", "name": "远方来客", "reward": 25,
		"desc": "巨人、长颈鹿和飞艇都来这座镇子做客",
		"items": ["giant", "giraffe", "airship"]},
	{"id": "roads", "name": "铺路三件", "reward": 10,
		"desc": "小山路、人行道、柏油路 —— 一座镇的骨架",
		"items": ["path_dirt", "path_walk", "path_road"]},
]


static func set_def(id: String) -> Dictionary:
	for s in SETS:
		if str(s["id"]) == id:
			return s
	return {}


## 这一套已经摆了几件
static func set_owned(s: Dictionary, owned: Array) -> int:
	var n := 0
	for id in s["items"]:
		if str(id) in owned:
			n += 1
	return n


static func sets_done(owned: Array) -> Array:
	var out: Array = []
	for s in SETS:
		if set_owned(s, owned) >= (s["items"] as Array).size():
			out.append(str(s["id"]))
	return out


# ==========================================================================
# 4. 共建大地标
# ==========================================================================
const LANDMARKS := [
	{"id": "lighthouse", "name": "共建灯塔", "decor": "lighthouse",
		"need_notes": 6, "need_people": 2,
		"desc": "港湾里的人一起写下 6 条心事、至少 2 人参与，灯塔就会在岸边亮起来"},
]


static func landmark_def(id: String) -> Dictionary:
	for lm in LANDMARKS:
		if str(lm["id"]) == id:
			return lm
	return {}


## 数一数这座港湾里现在有多少条心事、几个人在写。
## 本地港湾里没有署名的心事算"我"；共建港湾里的每条都有 `by`。
static func coop_progress(lm: Dictionary, notes: Array) -> Dictionary:
	var n := 0
	var people := {}
	for nt in notes:
		if typeof(nt) != TYPE_DICTIONARY:
			continue
		if str((nt as Dictionary).get("text", "")).strip_edges().is_empty():
			continue
		n += 1
		var by := str((nt as Dictionary).get("by", "")).strip_edges()
		people[by if by != "" else "我"] = true
	var pn := people.size()
	return {
		"notes": n, "people": pn,
		"ok": n >= int(lm["need_notes"]) and pn >= int(lm["need_people"]),
	}


# ==========================================================================
# 5. 居民好感
# ==========================================================================
const RESIDENT_NAMES := ["阿禾", "小满", "老周", "豆豆", "春生", "阿福", "秋姨",
	"阿树", "小禾", "阿月", "石头", "阿麦", "阿木", "小舟", "阿檐", "阿灯"]
## 每位居民每天最多涨 3 次好感（互动的加分仍是每点一次 +2，不受这个限制）
const AFFINITY_TAPS_PER_DAY := 3
## 累计互动次数 → 等级：0 陌生 / 1 点头之交(3) / 2 熟人(10) / 3 朋友(24)
const AFFINITY_LEVELS := [0, 3, 10, 24]
const AFFINITY_TITLES := ["陌生", "点头之交", "熟人", "朋友"]
## 升到这一级时一次给的点数（0 级没有）
const AFFINITY_LEVEL_REWARD := [0, 2, 5, 10]
## 成了朋友（3 级）之后，居民时不时会说的"记得你"的话
const FRIEND_LINES := [
	"上次你帮我寄的信到了 —— 谢谢你呀。",
	"你路过的时候，我总想跟你打个招呼。",
	"住在这儿的日子，一天比一天有意思了。",
	"我还记得你第一次来镇上的样子。",
	"下次赶集，我给你留个位置。",
]


static func aff_level(n: int) -> int:
	var lv := 0
	for i in AFFINITY_LEVELS.size():
		if n >= int(AFFINITY_LEVELS[i]):
			lv = i
	return lv


# ==========================================================================
# 6. 时刻模式
# ==========================================================================
const TIME_MODES := [
	{"id": 0, "name": "跟随时间", "short": "跟随"},
	{"id": 1, "name": "黄昏", "short": "黄昏"},
	{"id": 2, "name": "深夜", "short": "深夜"},
]


static func time_hour(mode: int) -> float:
	if mode == 1:
		return 18.4      # 落日
	if mode == 2:
		return 22.4      # 深夜
	return -1.0


static func time_name(mode: int) -> String:
	for t in TIME_MODES:
		if int(t["id"]) == mode:
			return str(t["name"])
	return "跟随时间"


# ==========================================================================
# 状态与存档
# ==========================================================================

var chains := {}                 # 故事线 id → 已完成步数
var bases := {}                  # "线id:步" → 走进这一步时的计数值
var hosted_seen: Array = []      # 办过活动的楼种（"在这一栋办过活动"的判定依据）
var sets_claimed: Array = []     # 已经领过奖励的套装 id
var daily := {"day": 0, "kind": "", "got": false, "line": ""}
var affinity := {}               # 居民 id → {n, day, taps, name}
var coop_claimed: Array = []     # 已经领过的共建大地标 id
var collected_lines: Array = []  # 收进"手账"的话（陌生人的纸条 / 朋友的话）
var time_mode := 0               # 0 跟随时间 / 1 黄昏 / 2 深夜
var no_save := false             # 自检 / 出图时不要写盘


func load() -> void:
	var f := FileAccess.open(save_path(), FileAccess.READ)
	if f == null:
		return
	var raw := f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return
	chains = {}
	var ch: Variant = data.get("chains", {})
	if typeof(ch) == TYPE_DICTIONARY:
		for k in ch:
			chains[str(k)] = int(ch[k])
	bases = {}
	var bs: Variant = data.get("bases", {})
	if typeof(bs) == TYPE_DICTIONARY:
		for k in bs:
			bases[str(k)] = int(bs[k])
	hosted_seen = []
	var hs: Variant = data.get("hosted_seen", [])
	if typeof(hs) == TYPE_ARRAY:
		for it in hs:
			hosted_seen.append(str(it))
	sets_claimed = []
	var sc: Variant = data.get("sets_claimed", [])
	if typeof(sc) == TYPE_ARRAY:
		for it in sc:
			sets_claimed.append(str(it))
	daily = {"day": 0, "kind": "", "got": false, "line": ""}
	var dv: Variant = data.get("daily", {})
	if typeof(dv) == TYPE_DICTIONARY:
		daily = {
			"day": int(dv.get("day", 0)),
			"kind": str(dv.get("kind", "")),
			"got": bool(dv.get("got", false)),
			"line": str(dv.get("line", "")),
		}
	affinity = {}
	var av: Variant = data.get("affinity", {})
	if typeof(av) == TYPE_DICTIONARY:
		for k in av:
			var rec: Variant = av[k]
			if typeof(rec) != TYPE_DICTIONARY:
				continue
			affinity[str(k)] = {
				"n": int(rec.get("n", 0)),
				"day": int(rec.get("day", 0)),
				"taps": int(rec.get("taps", 0)),
				"name": str(rec.get("name", "")),
			}
	coop_claimed = []
	var cc: Variant = data.get("coop_claimed", [])
	if typeof(cc) == TYPE_ARRAY:
		for it in cc:
			coop_claimed.append(str(it))
	collected_lines = []
	var cl: Variant = data.get("collected_lines", [])
	if typeof(cl) == TYPE_ARRAY:
		for it in cl:
			collected_lines.append(str(it))
	time_mode = clampi(int(data.get("time_mode", 0)), 0, 2)


func save() -> void:
	if no_save:
		return
	DirAccess.make_dir_recursive_absolute(ACC.fsp(save_path().get_base_dir()))
	var dst := save_path()
	ACC.backup_prev(dst)
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"version": VERSION,
		"chains": chains,
		"bases": bases,
		"hosted_seen": hosted_seen,
		"sets_claimed": sets_claimed,
		"daily": daily,
		"affinity": affinity,
		"coop_claimed": coop_claimed,
		"collected_lines": collected_lines,
		"time_mode": time_mode,
	}, "  "))
	f.close()


# --------------------------------------------------------------------------
# 故事线检查
# --------------------------------------------------------------------------

## 把 ctx 里的事实对到每一条故事线上。走到下一步会记下当时的计数值，
## 所以"再完成 2 个心愿"只认这之后的心愿。返回这一轮发生的事（给庆祝弹窗用）：
##   [{chain, name, step_text, step_index, stage, total, finished, reward_decor, reward_points, done_line}]
func check_chains(ctx: Dictionary) -> Array:
	var out: Array = []
	var dirty := false
	for ch in CHAINS:
		var id := str(ch["id"])
		var steps: Array = ch["steps"]
		var total := steps.size()
		var stage := clampi(int(chains.get(id, 0)), 0, total)
		while stage < total:
			var st: Dictionary = steps[stage]
			var bkey := "%s:%d" % [id, stage]
			if not bases.has(bkey):
				bases[bkey] = int(ctx.get(str(st.get("counter", "")), 0))
				dirty = true
			var ok := false
			match str(st["type"]):
				"built":
					ok = str(st["kind"]) in (ctx.get("built", []) as Array)
				"host":
					var hk := str(st["kind"])
					ok = hk in hosted_seen or hk in (ctx.get("hosted", []) as Array)
				"counter":
					var cur := int(ctx.get(str(st["counter"]), 0))
					ok = cur - int(bases[bkey]) >= int(st["need"])
			if not ok:
				break
			stage += 1
			chains[id] = stage
			dirty = true
			var finished := stage >= total
			out.append({
				"chain": id, "name": str(ch["name"]), "stage": stage, "total": total,
				"step_index": stage - 1, "step_text": str(st["text"]),
				"finished": finished,
				"reward_decor": str(ch.get("reward_decor", "")) if finished else "",
				"reward_points": int(ch.get("reward_points", 0)) if finished else 0,
				"done_line": str(ch.get("done_line", "")),
			})
	if dirty:
		save()
	return out


## 故事线当前该做的一步（给社区面板用）：{done:bool, stage:int, total:int, text, hint}
func chain_view(id: String) -> Dictionary:
	var ch := chain_def(id)
	if ch.is_empty():
		return {}
	var steps: Array = ch["steps"]
	var total := steps.size()
	var stage := clampi(int(chains.get(id, 0)), 0, total)
	if stage >= total:
		return {"done": true, "stage": stage, "total": total,
			"text": "已完成", "hint": str(ch.get("done_line", ""))}
	var st: Dictionary = steps[stage]
	return {"done": false, "stage": stage, "total": total,
		"text": "下一步：" + str(st["text"]), "hint": str(st.get("hint", ""))}


## 这条故事线此刻的小故事：一位相关居民站在那儿说了一句话，心里还想着什么。
## 点故事线卡片时弹出来（用来把"下一步要做什么"讲成一件有人的事）。
func chain_story(id: String) -> Dictionary:
	var ch := chain_def(id)
	if ch.is_empty():
		return {}
	var steps: Array = ch["steps"]
	var total := steps.size()
	var stage := clampi(int(chains.get(id, 0)), 0, total)
	var done := stage >= total
	var beats: Array = ch.get("story", [])
	var beat: Dictionary = {}
	if done:
		beat = ch.get("done_story", {})
		if beat.is_empty():
			beat = {"who": "镇上的居民", "quote": str(ch.get("done_line", "")),
				"think": "这件事总算有了个结果。"}
	elif stage < beats.size():
		beat = beats[stage]
	else:
		beat = {"who": "镇上的居民", "quote": str(steps[stage]["text"]),
			"think": str(steps[stage].get("hint", ""))}
	var cv := chain_view(id)
	return {
		"id": id, "title": str(ch.get("name", "")),
		"who": str(beat.get("who", "")), "quote": str(beat.get("quote", "")),
		"think": str(beat.get("think", "")),
		"done": done, "stage": stage, "total": total,
		"text": str(cv.get("text", "")), "hint": str(cv.get("hint", "")),
		"next_text": "" if done else str(steps[stage].get("text", "")),
		"next_hint": "" if done else str(steps[stage].get("hint", "")),
		"reward": str(ch.get("reward_decor", "")),
	}


func note_hosted(kind: String) -> void:
	if kind == "" or kind in hosted_seen:
		return
	hosted_seen.append(kind)
	save()


# --------------------------------------------------------------------------
# 每日小事
# --------------------------------------------------------------------------

## 更新今天的小事：换了天就重置；天气 / 时刻变了就换种类（一天仍只收一次）。
## 返回 {day, kind, got, line}。
func roll_daily(now: int, wx_kind: int, hour: float) -> Dictionary:
	var dk := day_key(now)
	var dirty := false
	if int(daily.get("day", 0)) != dk:
		daily = {"day": dk, "kind": "", "got": false, "line": ""}
		dirty = true
	var kind := daily_kind(wx_kind, hour, dk)
	if str(daily.get("kind", "")) != kind:
		daily["kind"] = kind
		daily["line"] = stranger_line(dk) if kind == "stranger" \
			else str(DAILY_EVENTS[kind]["line"])
		# 天气/时刻变了，小事换了地方：旧的那张照片不能再挂在卡片上
		daily.erase("shot")
		dirty = true
	if dirty:
		save()
	return daily


func daily_got() -> bool:
	return bool(daily.get("got", false))


## 收下今天的小事。已经收过了返回 {}。
func daily_collect() -> Dictionary:
	if bool(daily.get("got", false)):
		return {}
	var kind := str(daily.get("kind", ""))
	var info: Dictionary = DAILY_EVENTS.get(kind, {})
	if info.is_empty():
		return {}
	daily["got"] = true
	var line := str(daily.get("line", info.get("line", "")))
	if not collected_lines.has(line):
		collected_lines.append(line)
	save()
	return {
		"kind": kind, "name": str(info.get("name", "")),
		"reward": int(info.get("reward", 1)), "line": line,
	}


static func day_key(now: int) -> int:
	var d := Time.get_datetime_dict_from_unix_time(now)
	return int(d["year"]) * 10000 + int(d["month"]) * 100 + int(d["day"])


# --------------------------------------------------------------------------
# 套装 / 图鉴
# --------------------------------------------------------------------------

## 已摆下的装饰种类（去重 id 数组）
static func owned_ids(decor_dict: Dictionary) -> Array:
	var seen := {}
	for k in decor_dict:
		var id := str(decor_dict[k])
		if id != "":
			seen[id] = true
	var out: Array = []
	for id in seen:
		out.append(id)
	return out


## 新凑齐的套装：返回 [{id, name, desc, reward}] 并记下已领。
func check_sets(owned: Array) -> Array:
	var out: Array = []
	for s in SETS:
		var id := str(s["id"])
		if id in sets_claimed:
			continue
		if set_owned(s, owned) >= (s["items"] as Array).size():
			sets_claimed.append(id)
			out.append({"id": id, "name": str(s["name"]), "desc": str(s["desc"]),
				"reward": int(s["reward"])})
	if not out.is_empty():
		save()
	return out


func sets_claimed_map() -> Dictionary:
	var m := {}
	for id in sets_claimed:
		m[str(id)] = true
	return m


# --------------------------------------------------------------------------
# 共建大地标
# --------------------------------------------------------------------------

func claim_coop(id: String) -> bool:
	if id in coop_claimed:
		return false
	var lm := landmark_def(id)
	if lm.is_empty():
		return false
	coop_claimed.append(id)
	save()
	return true


# --------------------------------------------------------------------------
# 居民好感
# --------------------------------------------------------------------------

## 点一次居民：总是 +1 好感（每天最多涨 AFFINITY_TAPS_PER_DAY 次）。
## 返回 {n, gain, level, before, level_up, title, reward, name}。
func affinity_tap(rid: String, nm: String, now: int) -> Dictionary:
	if rid == "":
		rid = "res_0"
	var dk := day_key(now)
	var raw: Variant = affinity.get(rid)
	var rec: Dictionary
	if typeof(raw) == TYPE_DICTIONARY:
		rec = raw
	else:
		rec = {"n": 0, "day": dk, "taps": 0, "name": nm}
	if str(rec.get("name", "")) == "" and nm != "":
		rec["name"] = nm
	var before := aff_level(int(rec.get("n", 0)))
	var gain := 0
	if int(rec.get("day", 0)) != dk:
		rec["day"] = dk
		rec["taps"] = 0
	if int(rec.get("taps", 0)) < AFFINITY_TAPS_PER_DAY:
		rec["taps"] = int(rec.get("taps", 0)) + 1
		rec["n"] = int(rec.get("n", 0)) + 1
		gain = 1
	affinity[rid] = rec
	var after := aff_level(int(rec["n"]))
	var up := after > before
	if gain > 0:
		save()
	return {
		"n": int(rec["n"]), "gain": gain, "level": after, "before": before,
		"level_up": up, "title": str(AFFINITY_TITLES[after]),
		"reward": int(AFFINITY_LEVEL_REWARD[after]) if up else 0,
		"name": str(rec.get("name", nm)),
	}


## 朋友数（3 级及以上）
func friends_count() -> int:
	var n := 0
	for rid in affinity:
		var rec: Variant = affinity[rid]
		if typeof(rec) == TYPE_DICTIONARY and aff_level(int(rec.get("n", 0))) >= 3:
			n += 1
	return n


## 认识的人数（1 级及以上）
func known_count() -> int:
	var n := 0
	for rid in affinity:
		var rec: Variant = affinity[rid]
		if typeof(rec) == TYPE_DICTIONARY and aff_level(int(rec.get("n", 0))) >= 1:
			n += 1
	return n


## 一位居民的好感等级（0 没互动过）
func affinity_level(rid: String) -> int:
	var raw: Variant = affinity.get(rid)
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	return aff_level(int((raw as Dictionary).get("n", 0)))


func affinity_title(rid: String) -> String:
	return str(AFFINITY_TITLES[affinity_level(rid)])
