# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name Community
extends RefCounted

## 小镇的"社区事务"：居民请求、港湾货币、水质与田地质量。
##
## 为什么要有这一层：
##   单纯的"写笔记 → 长房子"很快就会腻，因为没有任何人在等你。
##   加一层"有人在等"的机制，记录就从"装饰"变成了"回应"：
##   有人说想寄信，镇上就会缺一间邮局；你把邮局写出来，他就高兴了。
##
## 三条规则：
##   1. 社区面板同时最多挂 3 条请求，每 4 小时最多冒出一条，7 天没理就自己作废。
##   2. 写一条心事 +5（不管是不是新格子），首次建成一种功能建筑 +10，
##      完成一条请求拿到它的奖励分；生活水平掉到最低时每 3 天扣 1 分。
##   3. 港湾货币只用来换装饰：风车、喷泉、摩天轮、热气球……它们不产任何数值，
##      纯粹是"我把这里变好看了一点"。
##
## 水质 / 田地质量：每 2 天掉 1 点，最低 40；写一条心事回 5 点。
## 掉得慢是刻意的 —— 它是一个温柔的提醒，不是一个会惩罚你的体力系统。

## 水质 / 田地质量：每 2 天掉 1 点，最低 40；写一条心事回 5 点（不回满）。
## 从"按最后一条笔记的天数推算"改成"存一个真数"之后，才可能有"回 5 点"这种
## 中间状态 —— 旧模型里只要今天写过就一定是 100，写一条就回满。
const QUALITY_PER_DAY := 0.5
const QUALITY_FLOOR := 40.0
const QUALITY_PER_NOTE := 5.0

## 存档位置跟着"当前是谁在写"走（见 account.gd）：
## 私人港湾一人一份，共建港湾大家同一份，没登录就用老家的那一份。
const ACC := preload("res://scripts/core/account.gd")
const VERSION := 4

## 圣诞树的十字光芒：每次亮起的最短 / 最长间隔（秒）。完全随机，最长两天。
const XMAS_WAIT_MIN := 60.0
const XMAS_WAIT_MAX := 2.0 * 86400.0
## 一棵树已经开出过非积分礼物（常驻在树边）以后：闪光变稀，两天到三天不定刷一次，
## 而且以后只出积分（想再抽装饰就换一棵新的圣诞树）。
const XMAS_WAIT_LOCKED_MIN := 2.0 * 86400.0
const XMAS_WAIT_LOCKED_MAX := 3.0 * 86400.0
## 四样"装饰在树上"的非积分奖励（每棵树各拿一次；积分奖励可重复）
const XMAS_KINDS := ["roses", "letters", "balloons", "piano"]

const MAX_REQUESTS := 3
const SPAWN_GAP := 4 * 3600          # 每 4 小时最多新增一条
const EXPIRE_DAYS := 7.0

## 一轮反馈：一篇心事给 10 点港湾货币，小游戏赢一局 5 点。
## 扣分那一侧不动 —— 它盯的是"很久不回来"，本来就不是速度问题。
const NOTE_POINTS := 10
const STACK_POINTS := 10
const FIRST_BUILD_POINTS := 10

var points := 24
var requests: Array = []              # {want, kind, reward, born}
var last_spawn := 0
var decor := {}                       # "页号|gx,gz" -> decor id（老存档是 "gx,gz"，算第 1 页）
## 第一座免费花园的键（"页号|gx,gz"）：它不算「装点门面」「造一座乐园」的装饰个数。
var free_garden_keys: Array = []
## 圣诞树的小惊喜，一棵树一份（键同 decor_key："页号|gx,gz"）：
##   next_at  下次亮起十字光芒的绝对时间戳（秒）
##   kind     正在闪的待领奖励种类（"" = 没在闪）；玩家点树才领走并清空
##   got      这棵树已经拿到的非积分奖励（roses/letters/balloons/piano），会一直装饰着
## 新兑换一棵圣诞树 = 新的一份状态（四样又能重新拿）；拆掉/换树即删。
var xmas_trees := {}
var last_write_ts := 0
var last_penalty_ts := 0
var celebrated: Array = []            # 已经给过"首次建成"奖励的 kind
var quality := 100.0                  # 当前这一页的水质（持久值，两天掉 1 点）
var quality_ts := 0                   # 上次结算水质的时间；0 = 还没结算过
## 水质是「地面」的属性，不是玩家的属性：另一张纸上另有一片湖。
## 港湾货币和已解锁的小游戏是通用的，但水质 / 土质 / 生活水平 / 人气各算各的 ——
## 所以这里按页存，翻页时整体换一套。
var page := 0
var _q_by_page := {}                  # 页号 -> 水质
var _qts_by_page := {}                # 页号 -> 上次结算时间
var events: Array = []                # 正在办的活动 {kind, until}
var ach := {}                         # 成就计数器：notes / wishes / games / best / decor
var unlocked: Array = []              # 已经拿到的成就 id
var last_event_day := -1              # 上一次办活动是哪一天（一天只许办一场）
var game_wins := {}                    # kind -> {"day": 20261202, "n": 2}  每个游戏今天赢了几次
var no_save := false                  # --demo 出图时不要污染真实存档
var fresh := false                     # 第一次打开（没有存档）：启动时先把教程推到眼前
## 城名：玩家自己起，**所有纸张共用**（不按页存）。空 = 还没起过名，启动时问一次。
var city_name := ""
## 鸡窝：一天里有 5 次点击机会，第 5 次放出骑鸡的小人（抓到 +5 分）。
## 只记"今天点了几下"和"今天已经放出来过了没有"，不记别的。
var coop_day := 0
var coop_taps := 0
var coop_got_day := 0
## 新手教程：第一次开小游戏时先讲一页规则，之后不再打扰
var tutorial_seen := false
## 每周小报告：上一次给"哪一周"出过报告（周序号，见 main.gd 的 _week_index）。
## 存住它，同一周就不会反复弹；隔一周没开，下次打开补上上一周那份。
var last_report_week := -1
## 全知但不全能的花园：第一次点它时那四句话说过没有
var garden_spoken := false
## 新手四步：-1 = 还没判断过（老存档按"写没写过东西"自动判），
## 0 = 新手引导该显示，1 = 引导进行中（细则还没弹），2 = 走完 / 自己关掉了，
## 3 = 细则 + 欢迎页都看过了 —— 以后不再自动弹任何东西
var guide := -1
## 欢迎页（"是怀念，是期盼，是记忆港湾"）看过没有。
## 单独记一个字段：细则可以重复打开，欢迎页只该出现一次。
var welcome_seen := false
## v14：教程的后半段（共建港湾参观）走到哪一步；0 = 没在走。
##   1 私人港湾里点右上角纸条回选港湾页 → 2 选港湾页点「共建港湾」→
##   3 共建页点「＋ 新建一座」→ 4 填名点「建好，给我代号」→ 5 结果页点「现在进去」→
##   6 进共建城点右边「聊天」→ 7 看花束/礼物盒 → 8 点右下角「书」→
##   9 看书里那张示例笔记 → 10 示例里试试点赞/留言 → 11 回到私人港湾弹细则/欢迎页
var tut_shared := 0
## v14：最近一次弹过的节日祝福卡片（"2026-12-25:christmas"）；同一天同一节日只自动弹一次
var festival_seen := ""
## 有没有跟街上的东西（装饰）互动过 / 有没有开过小游戏 —— 新手四步要用
var poked := false
var played := false
## 两条小故事线（猫与五猪）。
##
##   statue_paid  敬供过一次：猫从此常驻在雕塑头顶（不再每次点都扣 100）
##   sword_drawn  石中剑已经用牛奶"润滑"过，剑被拔了出来（剑刃变木色）
##   quest_cat    0 = 还没有猫 / 1 = 猫说了要剑和龙 / 2 = 剑拔出来了
##                3 = 猫已经骑上恐龙（故事收尾）
##   quest_pig    五头猪回没回来
##   quest_turtle 0 = 还没开始 / 1 = 乌龟拜托了，正在凑三样东西
##                2 = 三样齐了，法师说"做法开始"（等玩家点掉那句话）
##                3 = 做完了，棺材里坐着一个人
##   turtle_potion / turtle_eye / turtle_recipe  三条支线各做完没有
##   giant_eyes   巨人还剩几只眼睛（2 → 被拿走一只后是 1）
##
## 全部写进档案 —— 这几条线要跨会话继续，不能一关游戏就忘。
var statue_paid := false
var sword_drawn := false
var quest_cat := 0
var quest_pig := false
var quest_turtle := 0
var turtle_potion := false
var turtle_eye := false
var turtle_recipe := false
var giant_eyes := 2

## 剧情是**一张纸一份**的：另起一页就是另一座小镇，雕塑还立在原地、
## 猫还没被请出来、圆桌还缺着那头猪、乌龟还驮着那口棺材。
## 港湾货币是人的，跟着人走；故事是地的，跟着纸走。
## 所以这些字段在翻页时整体换一套（做法同上面的水质）。
var _story_by_page := {}              # 页号 -> 一份剧情状态


func _stash_story() -> void:
	_story_by_page[page] = {
		"paid": statue_paid, "drawn": sword_drawn,
		"cat": quest_cat, "pig": quest_pig,
		"turtle": quest_turtle, "potion": turtle_potion,
		"eye": turtle_eye, "recipe": turtle_recipe,
		"geyes": giant_eyes,
	}


func _restore_story() -> void:
	var d: Variant = _story_by_page.get(page, {})
	if typeof(d) != TYPE_DICTIONARY:
		d = {}
	statue_paid = bool(d.get("paid", false))
	sword_drawn = bool(d.get("drawn", false))
	quest_cat = int(d.get("cat", 0))
	quest_pig = bool(d.get("pig", false))
	quest_turtle = int(d.get("turtle", 0))
	turtle_potion = bool(d.get("potion", false))
	turtle_eye = bool(d.get("eye", false))
	turtle_recipe = bool(d.get("recipe", false))
	giant_eyes = int(d.get("geyes", 2))

## 功能建筑"办一场"的规则：
## 花 5 分、持续 3 天、全镇人气 ×1.18；同一天只能办一场（可以换一栋办）。
## 为什么用"办活动"而不是"常驻加成"：常驻加成最后会变成一张你看不见的表，
## 办活动才有"今晚有电影"这种可以讲出来的事，而且它会结束 —— 结束了才会想再办。
## 成就：一件件"你做到过"的事。达成即入账，不需要领取。
## metric 是计数器的名字（notes/wishes/games/best/decor 存在本档案里，
## homes/civic/pages 是当场从城镇里数出来的），need 是门槛。
const ACHIEVEMENTS := [
	{"id": "note_1", "name": "第一笔", "desc": "写下第 1 条心事", "metric": "notes", "need": 1, "reward": 3},
	{"id": "note_10", "name": "笔耕不辍", "desc": "写下 10 条心事", "metric": "notes", "need": 10, "reward": 8},
	{"id": "note_30", "name": "写满一页", "desc": "写下 30 条心事", "metric": "notes", "need": 30, "reward": 15},
	{"id": "note_60", "name": "心事成书", "desc": "写下 60 条心事", "metric": "notes", "need": 60, "reward": 25},
	{"id": "wish_3", "name": "邻里和睦", "desc": "完成 3 个居民心愿", "metric": "wishes", "need": 3, "reward": 8},
	{"id": "wish_10", "name": "有求必应", "desc": "完成 10 个居民心愿", "metric": "wishes", "need": 10, "reward": 18},
	{"id": "home_8", "name": "十户人家", "desc": "镇上住进 8 户人家", "metric": "homes", "need": 8, "reward": 10},
	{"id": "home_15", "name": "小镇成形", "desc": "镇上住进 15 户人家", "metric": "homes", "need": 15, "reward": 15},
	{"id": "civic_4", "name": "街市初开", "desc": "建成 4 种功能建筑", "metric": "civic", "need": 4, "reward": 10},
	{"id": "civic_8", "name": "一应俱全", "desc": "建成 8 种功能建筑", "metric": "civic", "need": 8, "reward": 20},
	{"id": "decor_8", "name": "装点门面", "desc": "摆下 8 件装饰", "metric": "decor", "need": 8, "reward": 10},
	{"id": "decor_20", "name": "造一座乐园", "desc": "摆下 20 件装饰", "metric": "decor", "need": 20, "reward": 20},
	{"id": "game_1", "name": "初次上桌", "desc": "玩 1 局小游戏", "metric": "games", "need": 1, "reward": 3},
	{"id": "game_10", "name": "街机常客", "desc": "玩 10 局小游戏", "metric": "games", "need": 10, "reward": 10},
	{"id": "score_300", "name": "手气不错", "desc": "小游戏单局拿到 200 分", "metric": "best", "need": 200, "reward": 12},
	{"id": "page_3", "name": "另起一页", "desc": "写到第 3 张纸", "metric": "pages", "need": 3, "reward": 10},
]

## 小游戏：内部分（本局得分）达标 = 赢，赢一次给 5 点外部港湾货币；
## 每个游戏每天最多赢 3 次 —— "外部港湾货币加满不再加"就落在这两个数上。
const GAME_WIN_POINTS := 5
const GAME_WINS_PER_DAY := 3

const EVENT_COST := 5
const EVENT_DAYS := 3.0
const EVENT_BOOST := 0.18
const EVENT_BOOST_CAP := 0.45

# 居民也会想要"地标"而不仅是房子
const DECOR_WISH := {
	"garden": "花园",
	"park": "公园",
	"fountain": "喷泉",
	"windmill": "风车",
	"ferris": "摩天轮",
	"balloon": "热气球",
	"banyan": "大榕树",
	"xmas": "圣诞树",
	"dwarf": "矮人小屋",
	"moon": "小月球",
	"egg": "复活节彩蛋",
}

const DECOR_REASON := {
	"garden": "午后想有片树荫，坐下来慢慢说话。",
	"park": "孩子们放学后想有个能跑能跳的地方。",
	"fountain": "夏天快到了，想听听水声。",
	"windmill": "风大的时候想看它转起来。",
	"ferris": "孩子们念叨了好几回，想坐一次。",
	"balloon": "想从天上看看这座镇子。",
	"banyan": "树底下好乘凉，老人们盼着呢。",
	"xmas": "快过节了，街上该亮起来。",
	"dwarf": "矮人邻居搬来之后，大家都好奇。",
	"moon": "晚上抬头，总觉得还差一点什么。",
	"egg": "孩子们说春天该有个惊喜。",
}

const BUILD_REASON := {
	"flower": "路口拐角还缺一束花。",
	"bookstore": "下雨天没地方看书，居民盼着呢。",
	"grocery": "买东西要跑太远，大家有点烦。",
	"bakery": "早上想闻到面包的香味。",
	"school": "孩子们上学要走很远。",
	"post": "寄封信要走半天，太不方便了。",
	"fruit": "天热了，想吃口清爽的。",
	"farm": "新鲜蔬菜，大家都想要。",
	"fishing": "湖边空着，钓鱼的人多了起来。",
	"coffee": "早起的人想有杯热咖啡。",
	"restaurant": "街坊想有间聚餐的地方。",
}

const REASONS := [
	"有人念叨很久了。",
	"这条街上的人都这么说。",
	"孩子们问了好几次。",
	"下雨天绕远路太难受了。",
	"总觉得还差这么一间，才算个镇子。",
	"搬来的人越来越多，忙不过来了。",
]


# --------------------------------------------------------------------------
# 存取
# --------------------------------------------------------------------------

static func save_path() -> String:
	return ACC.store_dir() + "memory_harbor_profile.json"


## 新手教程进度（guide / tut_shared / welcome_seen）存哪儿：**跟"人"走，不跟港湾存档槽走**。
##
## 为什么不放进 save_path()：私人港湾一人一份、共建港湾全城共用一份 —— 教程却要跨
## 私人港湾 → 选港湾页 → 共建港湾 → 回私人港湾 连着重载好几次。v14~v18b 把这三项写在
## 槽里：走进共建城一读（那座城的新档案）tut_shared 变回 0、guide 变回 -1，
## 教程在共建城里又从「1/10 写一条心事」重头开始；参观完回私人港湾时读到的还是旧的
## tut_shared（5），`tut_shared == 11` 的"最后细则 → 欢迎页"永远等不到。
## 现在另存一份账号级文件：进共建城、回私人港湾都能接着走。
static func tut_state_path() -> String:
	if ACC.current.is_empty():
		return "user://tutorial_state.json"
	return ACC.ROOT + "/" + ACC.uid_of(ACC.current) + "/tutorial_state.json"


func _save_tut_state() -> void:
	if no_save:
		return
	var p := tut_state_path()
	DirAccess.make_dir_recursive_absolute(ACC.fsp(p.get_base_dir()))
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"guide": guide,
		"tut_shared": tut_shared,
		"welcome_seen": welcome_seen,
	}, "  "))
	f.close()


## 读账号级教程进度并盖到 guide / tut_shared / welcome_seen 上；文件不存在返回 false
func _load_tut_state() -> bool:
	var p := tut_state_path()
	if not FileAccess.file_exists(p):
		return false
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return false
	var raw := f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return false
	guide = int(data.get("guide", guide))
	tut_shared = int(data.get("tut_shared", tut_shared))
	welcome_seen = bool(data.get("welcome_seen", welcome_seen))
	return true


## 共建城的存档是全城共用的一份：里面的教程字段可能是别的成员留下的。
## 当前登录的人还没有自己的教程进度文件时，绝不能拿它当自己的 ——
## 否则进别人的城会突然弹出别人的"最后细则 / 欢迎页"，或把教程从第 1 步重开。
func _drop_slot_tut_state() -> void:
	guide = -1
	tut_shared = 0
	welcome_seen = false


func load() -> void:
	var has_tut: bool = _load_tut_state()
	if not FileAccess.file_exists(save_path()):
		fresh = true
		if not has_tut and ACC.mode == "shared":
			_drop_slot_tut_state()
		return
	var f := FileAccess.open(save_path(), FileAccess.READ)
	if f == null:
		return
	var raw := f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return
	points = int(data.get("points", points))
	city_name = str(data.get("city_name", ""))
	last_spawn = int(data.get("last_spawn", 0))
	last_write_ts = int(data.get("last_write_ts", 0))
	last_penalty_ts = int(data.get("last_penalty_ts", 0))
	quality = float(data.get("quality", 100.0))
	quality_ts = int(data.get("quality_ts", 0))
	# v4：水质按页存。老存档只有一份 → 归给第 1 页，其余页从 100 开始。
	_q_by_page = {}
	_qts_by_page = {}
	var qp: Variant = data.get("quality_pages", {})
	if typeof(qp) == TYPE_DICTIONARY:
		for k in qp:
			_q_by_page[int(k)] = float(qp[k])
	var qt: Variant = data.get("quality_ts_pages", {})
	if typeof(qt) == TYPE_DICTIONARY:
		for k in qt:
			_qts_by_page[int(k)] = int(qt[k])
	if _q_by_page.is_empty():
		_q_by_page[0] = quality
		_qts_by_page[0] = quality_ts
	quality = float(_q_by_page.get(page, 100.0))
	quality_ts = int(_qts_by_page.get(page, 0))
	ach = {}
	var av: Variant = data.get("ach", {})
	if typeof(av) == TYPE_DICTIONARY:
		for k in av:
			ach[str(k)] = int(av[k])
	unlocked = []
	var uv: Variant = data.get("unlocked", [])
	if typeof(uv) == TYPE_ARRAY:
		for item in uv:
			unlocked.append(str(item))
	events = []
	var ev: Variant = data.get("events", [])
	if typeof(ev) == TYPE_ARRAY:
		for item in ev:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			events.append({
				"kind": str(item.get("kind", "")),
				"until": int(item.get("until", 0)),
			})
	last_event_day = int(data.get("last_event_day", -1))
	coop_day = int(data.get("coop_day", 0))
	coop_taps = int(data.get("coop_taps", 0))
	coop_got_day = int(data.get("coop_got_day", 0))
	tutorial_seen = bool(data.get("tutorial_seen", false))
	last_report_week = int(data.get("last_report_week", -1))
	garden_spoken = bool(data.get("garden_spoken", false))
	guide = int(data.get("guide", -1))
	welcome_seen = bool(data.get("welcome_seen", false))
	tut_shared = int(data.get("tut_shared", 0))
	festival_seen = str(data.get("festival_seen", ""))
	poked = bool(data.get("poked", false))
	played = bool(data.get("played", false))
	statue_paid = bool(data.get("statue_paid", false))
	sword_drawn = bool(data.get("sword_drawn", false))
	quest_cat = int(data.get("quest_cat", 0))
	quest_pig = bool(data.get("quest_pig", false))
	quest_turtle = int(data.get("quest_turtle", 0))
	turtle_potion = bool(data.get("turtle_potion", false))
	turtle_eye = bool(data.get("turtle_eye", false))
	turtle_recipe = bool(data.get("turtle_recipe", false))
	giant_eyes = int(data.get("giant_eyes", 2))
	# v5：剧情按页存。没有 story_pages 的老存档，把顶层这些字段归给第 1 页。
	_story_by_page = {}
	var sp: Variant = data.get("story_pages", {})
	if typeof(sp) == TYPE_DICTIONARY:
		for k in sp:
			var v: Variant = sp[k]
			if typeof(v) != TYPE_DICTIONARY:
				continue
			_story_by_page[int(k)] = {
				"paid": bool(v.get("paid", false)),
				"drawn": bool(v.get("drawn", false)),
				"cat": int(v.get("cat", 0)),
				"pig": bool(v.get("pig", false)),
				"turtle": int(v.get("turtle", 0)),
				"potion": bool(v.get("potion", false)),
				"eye": bool(v.get("eye", false)),
				"recipe": bool(v.get("recipe", false)),
				"geyes": int(v.get("geyes", 2)),
			}
	if _story_by_page.is_empty():
		_story_by_page[0] = {
			"paid": statue_paid, "drawn": sword_drawn,
			"cat": quest_cat, "pig": quest_pig,
			"turtle": quest_turtle, "potion": turtle_potion,
			"eye": turtle_eye, "recipe": turtle_recipe,
			"geyes": giant_eyes,
		}
	_restore_story()
	game_wins = {}
	var gv: Variant = data.get("game_wins", {})
	if typeof(gv) == TYPE_DICTIONARY:
		for k in gv:
			var item: Variant = gv[k]
			if typeof(item) != TYPE_DICTIONARY:
				continue
			game_wins[str(k)] = {"day": int(item.get("day", 0)), "n": int(item.get("n", 0))}
	decor = {}
	var d: Variant = data.get("decor", {})
	if typeof(d) == TYPE_DICTIONARY:
		for k in d:
			decor[str(k)] = str(d[k])
	free_garden_keys = []
	if data.has("free_garden_keys") and typeof(data.get("free_garden_keys")) == TYPE_ARRAY:
		for fk in data.get("free_garden_keys"):
			free_garden_keys.append(str(fk))
	else:
		# 老存档迁移：当时的第一座花园就是免费的 —— 把最早的那一座记成"免费花园"，
		# 以后重算成就装饰数时把它排除（不影响已经拿到手的成就）。
		for k in decor:
			if str(decor[k]) == "garden":
				free_garden_keys.append(str(k))
				break
	xmas_trees = {}
	var xt: Variant = data.get("xmas_trees", {})
	if typeof(xt) == TYPE_DICTIONARY:
		for k in xt:
			var it: Variant = xt[k]
			if typeof(it) != TYPE_DICTIONARY:
				continue
			var got_arr: Array = []
			var gg: Variant = it.get("got", [])
			if typeof(gg) == TYPE_ARRAY:
				for item in gg:
					got_arr.append(str(item))
			xmas_trees[str(k)] = {
				"next_at": float(it.get("next_at", 0.0)),
				"kind": str(it.get("kind", "")),
				"got": got_arr,
			}
	requests = []
	var r: Variant = data.get("requests", [])
	if typeof(r) == TYPE_ARRAY:
		for item in r:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			requests.append({
				"want": str(item.get("want", "build")),
				"kind": str(item.get("kind", "post")),
				"reward": int(item.get("reward", 24)),
				"born": int(item.get("born", 0)),
			})
	celebrated = []
	var c: Variant = data.get("celebrated", [])
	if typeof(c) == TYPE_ARRAY:
		for item in c:
			celebrated.append(str(item))
	# 教程进度：账号级文件优先。上面读档案时把 guide/tut_shared/welcome_seen 覆盖成了
	# 槽里的旧值，这里必须**再盖一次**，不能只靠开头那次（重载进私人港湾时私人槽里存的
	# 还是进共建城那一刻的旧 tut_shared —— v18c 第一次改就是这么漏的）。
	# 还没有这份文件的老存档：
	#   · 私人槽里的 guide/tut_shared 就是"自己的"，马上落一份账号级文件，之后进共建城只认它；
	#   · 共建槽里的教程字段可能是别的成员留下的，当前人没有自己的进度 → 一律不认。
	if has_tut:
		_load_tut_state()
	elif ACC.mode == "shared":
		_drop_slot_tut_state()
	else:
		_save_tut_state()


func save() -> void:
	if no_save:
		return
	# 落盘前把"当前这一页"的水质同步进按页表，两份不要打架
	_q_by_page[page] = quality
	_qts_by_page[page] = quality_ts
	_stash_story()
	DirAccess.make_dir_recursive_absolute(
		ACC.fsp(save_path().get_base_dir()))
	var dst_path := save_path()
	ACC.backup_prev(dst_path)
	var f := FileAccess.open(dst_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"version": VERSION,
		"points": points,
		"city_name": city_name,
		"requests": requests,
		"last_spawn": last_spawn,
		"decor": decor,
		"free_garden_keys": free_garden_keys,
		"xmas_trees": xmas_trees,
		"last_write_ts": last_write_ts,
		"last_penalty_ts": last_penalty_ts,
		"quality": quality,
		"quality_ts": quality_ts,
		"quality_pages": _q_by_page,
		"quality_ts_pages": _qts_by_page,
		"events": events,
		"last_event_day": last_event_day,
		"game_wins": game_wins,
		"coop_day": coop_day,
		"coop_taps": coop_taps,
		"coop_got_day": coop_got_day,
		"tutorial_seen": tutorial_seen,
		"last_report_week": last_report_week,
		"garden_spoken": garden_spoken,
		"guide": guide,
		"welcome_seen": welcome_seen,
		"tut_shared": tut_shared,
		"festival_seen": festival_seen,
		"poked": poked,
		"played": played,
		"statue_paid": statue_paid,
		"sword_drawn": sword_drawn,
		"quest_cat": quest_cat,
		"quest_pig": quest_pig,
		"quest_turtle": quest_turtle,
		"turtle_potion": turtle_potion,
		"turtle_eye": turtle_eye,
		"turtle_recipe": turtle_recipe,
		"giant_eyes": giant_eyes,
		"story_pages": _story_by_page,
		"celebrated": celebrated,
		"ach": ach,
		"unlocked": unlocked,
	}, "  "))
	f.close()
	# 教程进度另存账号级一份（见 tut_state_path）：跨私人 / 共建的重载都靠它接上
	_save_tut_state()


# --------------------------------------------------------------------------
# 请求
# --------------------------------------------------------------------------

## 每帧都可以调，但真正会做事的只有"该刷新了"那一次
func tick(city: GridCity, now: int) -> void:
	_purge(now)
	if requests.is_empty() and last_spawn == 0:
		# 第一次打开：直接给两条，不要让人对着空面板发呆
		_spawn(city, now)
		_spawn(city, now)
	elif requests.size() < MAX_REQUESTS and now - last_spawn > SPAWN_GAP:
		_spawn(city, now)


func _purge(now: int) -> void:
	var keep: Array = []
	for r in requests:
		if float(now - int(r["born"])) / 86400.0 < EXPIRE_DAYS:
			keep.append(r)
	if keep.size() != requests.size():
		requests = keep
		save()


func _wanted(kind: String) -> bool:
	for r in requests:
		if str(r["kind"]) == kind:
			return true
	return false


func _spawn(city: GridCity, now: int) -> void:
	var pool: Array = []
	var homes := city.homes()
	for id in BuildingCatalog.civic_ids():
		if city_has_kind(city, id) or _wanted(id):
			continue
		# 人口不够的店不开口 —— 别让人许一个现在根本办不到的愿。
		# 门槛是累加的：这家镇上的第 n 家要 n 倍户数。
		if BuildingCatalog.cost_for(id, city.count_kind(id)) > homes:
			continue
		pool.append({"want": "build", "kind": id})
	for id in DECOR_WISH:
		if has_decor(id) or _wanted(id):
			continue
		pool.append({"want": "decor", "kind": id})
	if pool.is_empty():
		return
	var pick: Dictionary = pool[randi() % pool.size()]
	var kind := str(pick["kind"])
	var want := str(pick["want"])
	var reward := 26
	if want == "decor":
		reward = 18 + int(Decor.price(kind) / 6.0)
	requests.append({
		"want": want,
		"kind": kind,
		"reward": reward,
		"born": now,
	})
	last_spawn = now
	save()


func request_title(r: Dictionary) -> String:
	var kind := str(r["kind"])
	if str(r["want"]) == "decor":
		return "想要一座%s" % str(DECOR_WISH.get(kind, kind))
	return "希望镇上有一间%s" % BuildingCatalog.name_of(kind)


func request_reason(r: Dictionary) -> String:
	var kind := str(r.get("kind", ""))
	# 小字要贴着这条心愿本身写：以前所有心愿共用几句随机话，
	# "想要热气球"底下也写"孩子们问了好几次"，读着完全不搭。
	if str(r.get("want", "")) == "decor":
		var d := str(DECOR_REASON.get(kind, ""))
		if not d.is_empty():
			return d
	var b := str(BUILD_REASON.get(kind, ""))
	if not b.is_empty():
		return b
	return str(REASONS[absi(int(DeterministicRNG.hash_text(kind))) % REASONS.size()])


## 已经建成的请求 → 结算港湾货币并移出列表。返回本次完成的条目。
func check_done(city: GridCity) -> Array:
	var done: Array = []
	var keep: Array = []
	for r in requests:
		var ok := false
		if str(r["want"]) == "decor":
			ok = has_decor(str(r["kind"]))
		else:
			ok = city_has_kind(city, str(r["kind"]))
		if ok:
			points += int(r["reward"])
			done.append(r)
		else:
			keep.append(r)
	if not done.is_empty():
		requests = keep
		bump_wishes(done.size())
		save()
	return done


# --------------------------------------------------------------------------
# 建成情况
# --------------------------------------------------------------------------

func city_has_kind(city: GridCity, kind: String) -> bool:
	for g in city.cells:
		if city.kind_at(g) == kind:
			return true
	return false


## 这种功能建筑"建过没有"—— 建在哪一页都算。玩法是跟着人走的：
## 第一页盖过花店，翻到第二页也能直接玩消消乐，不用再盖一间。
func is_celebrated(kind: String) -> bool:
	return kind in celebrated


func kind_count(city: GridCity, kind: String) -> int:
	var n := 0
	for g in city.cells:
		if city.kind_at(g) == kind:
			n += 1
	return n


func has_decor(id: String) -> bool:
	for k in decor:
		if str(decor[k]) == id:
			return true
	return false


func decor_count(id: String) -> int:
	var n := 0
	for k in decor:
		if str(decor[k]) == id:
			n += 1
	return n


# --------------------------------------------------------------------------
# 港湾货币
# --------------------------------------------------------------------------

func award_note(is_new_cell: bool) -> int:
	var add := NOTE_POINTS if is_new_cell else STACK_POINTS
	points += add
	last_write_ts = int(Time.get_unix_time_from_system())
	restore_quality(last_write_ts)
	bump_notes()
	save()
	return add


## 第一次建成某种功能建筑，额外给一笔
func award_first_build(kind: String) -> int:
	if BuildingCatalog.is_home(kind) or kind in celebrated:
		return 0
	celebrated.append(kind)
	points += FIRST_BUILD_POINTS
	save()
	return FIRST_BUILD_POINTS


## 生活水平见底时，每 3 天扣 1 分（最多扣到 0）
func penalize(low_living: bool, days_idle: float, now: int) -> int:
	if not low_living or days_idle < 3.0:
		return 0
	if now - last_penalty_ts < int(3.0 * 86400.0):
		return 0
	last_penalty_ts = now
	points = maxi(0, points - 1)
	save()
	return 1


func spend(n: int) -> bool:
	if points < n:
		return false
	points -= n
	save()
	return true


# --------------------------------------------------------------------------
# 小游戏：内部分赢了才给外部港湾货币，每天有份数
# --------------------------------------------------------------------------

static func day_key(now: int) -> int:
	var d := Time.get_datetime_dict_from_unix_time(now)
	return int(d["year"]) * 10000 + int(d["month"]) * 100 + int(d["day"])


## 今天这个游戏还能赢几次
func wins_left(kind: String, now: int) -> int:
	var rec: Dictionary = game_wins.get(kind, {})
	if int(rec.get("day", 0)) != day_key(now):
		return GAME_WINS_PER_DAY
	return maxi(0, GAME_WINS_PER_DAY - int(rec.get("n", 0)))


## 赢了一局：返回真的加了几点外部港湾货币（今天拿满了就是 0）
func record_win(kind: String, now: int, points_give: int = GAME_WIN_POINTS) -> int:
	if wins_left(kind, now) <= 0:
		return 0
	var dk := day_key(now)
	var rec: Dictionary = game_wins.get(kind, {})
	var n := 0
	if int(rec.get("day", 0)) == dk:
		n = int(rec.get("n", 0))
	game_wins[kind] = {"day": dk, "n": n + 1}
	points += points_give
	save()
	return points_give


# --------------------------------------------------------------------------
# 成就
# --------------------------------------------------------------------------

## 写一条心事：记一笔。成就的门槛全靠这些计数器，不另存一份"进度"。
func bump_notes() -> void:
	ach["notes"] = int(ach.get("notes", 0)) + 1


func bump_wishes(n: int) -> void:
	ach["wishes"] = int(ach.get("wishes", 0)) + maxi(0, n)


## 这些是地面（免费铺的路），不算「装点门面 / 造一座乐园」里的"装饰"。
const DECOR_ACH_SKIP := ["path_road", "path_dirt", "path_walk"]


## 「装点门面 / 造一座乐园」实际算的装饰个数：排掉免费道路和第一座免费花园。
func decor_ach_count() -> int:
	var n := 0
	for k in decor:
		var id := str(decor[k])
		if id in DECOR_ACH_SKIP:
			continue
		if str(k) in free_garden_keys:
			continue
		n += 1
	return n


func bump_decor() -> void:
	# 计数器跟着"真正算数的装饰"走（道路 / 第一座免费花园不计）
	ach["decor"] = decor_ach_count()


## 一局小游戏结束：局数 +1，最高分取大
func record_game(score: int) -> void:
	ach["games"] = int(ach.get("games", 0)) + 1
	ach["best"] = maxi(int(ach.get("best", 0)), score)
	save()


## 建成过几种功能建筑（按种类算，不看数量）
func civic_kinds(city: GridCity) -> int:
	if city == null:
		return 0
	var seen := {}
	for g in city.cells:
		var k := city.kind_at(g)
		if not BuildingCatalog.is_home(k):
			seen[k] = true
	return seen.size()


func metric_value(metric: String, city: GridCity, pages: int) -> int:
	match metric:
		"notes":
			return int(ach.get("notes", 0))
		"wishes":
			return int(ach.get("wishes", 0))
		"games":
			return int(ach.get("games", 0))
		"best":
			return int(ach.get("best", 0))
		"decor":
			return decor_ach_count()
		"homes":
			return city.homes() if city != null else 0
		"civic":
			return civic_kinds(city)
		"pages":
			return pages
	return 0


## 查一遍成就：新达成的直接入账。返回这一轮新拿到的（给 toast 用）。
func check_achievements(city: GridCity, pages: int) -> Array:
	var got: Array = []
	for a in ACHIEVEMENTS:
		var id := str(a["id"])
		if id in unlocked:
			continue
		if metric_value(str(a["metric"]), city, pages) >= int(a["need"]):
			unlocked.append(id)
			points += int(a["reward"])
			got.append(a)
	if not got.is_empty():
		save()
	return got


func is_unlocked(id: String) -> bool:
	return id in unlocked


# --------------------------------------------------------------------------
# 水质 / 田地质量
# --------------------------------------------------------------------------

## 100 = 清澈；每 2 天掉 1 点，最低 40。
##
## 结算方式是"到账"而不是"每秒累加"：一次算清从上次结算到现在欠了多少个
## 两天的份额，把 quality_ts 往前推同样的份额，余下的零头留着下次继续。
## 掉到底以后直接把时间戳拨到此刻 —— 否则会攒下一大笔"欠账"，
## 写一条心事回 5 点，下一秒就又被扣回去，看起来像回血没生效。
func settle_quality(now: int) -> float:
	if quality_ts <= 0:
		quality_ts = now
		return quality
	var days := float(now - quality_ts) / 86400.0
	if days < 2.0:
		return quality
	var drops: float = floor(days / 2.0)
	quality = clampf(quality - drops, QUALITY_FLOOR, 100.0)
	quality_ts += int(drops * 2.0 * 86400.0)
	if quality <= QUALITY_FLOOR:
		quality_ts = now
	return quality


## 翻页：这一页的水质收进档案，另一页的取出来。
## 港湾货币 / 成就 / 已解锁的小游戏**不**在这里换 —— 它们跟着人走，不跟着地走。
func set_page(p: int) -> void:
	_q_by_page[page] = quality
	_qts_by_page[page] = quality_ts
	_stash_story()
	page = p
	quality = float(_q_by_page.get(p, 100.0))
	quality_ts = int(_qts_by_page.get(p, 0))
	_restore_story()


## 读给 UI 用。顺便把欠的账结掉（只改内存，不写档）
func quality_at(now: int) -> float:
	return settle_quality(now)


## 写一条心事：回 5 点，并重新开始计时
func restore_quality(now: int) -> float:
	settle_quality(now)
	quality = clampf(quality + QUALITY_PER_NOTE, QUALITY_FLOOR, 100.0)
	quality_ts = now
	return quality


func quality_label(q: float) -> String:
	if q >= 95.0:
		return "水很清"
	if q >= 85.0:
		return "水还清"
	if q >= 70.0:
		return "水有点浑"
	return "水浊了，田里也发黄"


# --------------------------------------------------------------------------
# 功能建筑的活动（电影院放映、天文台观星、餐厅流水席……）
# --------------------------------------------------------------------------

func _purge_events(now: int) -> void:
	var keep: Array = []
	for e in events:
		if int(e["until"]) > now:
			keep.append(e)
	if keep.size() != events.size():
		events = keep
		save()


## 正在办的活动：{count, kinds, till}
func hosting(now: int) -> Dictionary:
	_purge_events(now)
	var kinds: Array = []
	var till := 0
	for e in events:
		kinds.append(str(e["kind"]))
		till = maxi(till, int(e["until"]))
	return {"count": events.size(), "kinds": kinds, "till": till}


## 人气倍率 1.0 ~ 1.45：一场 +18%，最多叠到 +45%
func event_boost(now: int) -> float:
	var n: int = int(hosting(now)["count"])
	return 1.0 + minf(EVENT_BOOST_CAP, EVENT_BOOST * float(n))


func is_hosting(kind: String, now: int) -> bool:
	return kind in (hosting(now)["kinds"] as Array)


## 办一场。返回 {ok, msg}：失败时 msg 直接拿去 toast。
func start_event(kind: String, now: int) -> Dictionary:
	_purge_events(now)
	for e in events:
		if str(e["kind"]) == kind:
			return {"ok": false,
				"msg": "%s的活动还没散场" % BuildingCatalog.name_of(kind)}
	var day := int(float(now) / 86400.0)
	if day == last_event_day:
		return {"ok": false, "msg": "今天已经热闹过了，明天再办"}
	if points < EVENT_COST:
		return {"ok": false, "msg": "港湾货币不够，办一场要 %d 分" % EVENT_COST}
	points -= EVENT_COST
	last_event_day = day
	events.append({"kind": kind, "until": now + int(EVENT_DAYS * 86400.0)})
	save()
	return {"ok": true, "msg": ""}


## 一场活动的一句话（toast 用）。写死文案是为了让每栋楼都有"自己的事"，
## 通用模板（"这里热闹起来了"）放在最后兜底。
static func event_words(kind: String) -> String:
	match kind:
		"cinema":
			return "银幕亮起来了，散场的人把街站满"
		"observatory":
			return "圆顶开了，今晚能看到猎户座"
		"restaurant":
			return "长桌摆到街上，谁路过都能坐下"
		"cafe":
			return "门口加了四张桌子，咖啡续到半夜"
		"bakery":
			return "第一炉面包出炉，半条街都是黄油味"
		"school":
			return "操场开了家长会，孩子们在追跑"
		"post":
			return "邮局加开夜班，今天的信今天就发"
		"hospital":
			return "义诊日，队伍一直排到树下"
		"police":
			return "夜间巡逻队上街，路灯下有人打招呼"
		"bookstore":
			return "书店办读书会，椅子不够，有人坐地上"
		"flower":
			return "门口摆满卖剩的花，谁都能拿一支"
		"grocery":
			return "杂货店把货摊摆到了人行道上"
		"fruit":
			return "西瓜切开分着吃，籽吐了一地"
		"veggie":
			return "菜市场收摊前大甩卖，人挤人"
		"barber":
			return "免费修胡子，排到第三个就天黑了"
		"farm":
			return "牧场开放日，小孩第一次摸到小羊"
		_:
			return "这里热闹起来了"


# --------------------------------------------------------------------------
# 装饰
# --------------------------------------------------------------------------

func place_decor(g: Vector2i, city: GridCity, id: String, page: int = 0) -> void:
	var key := decor_key(g, page)
	# 第一次换花园是免费的：这一座就是"免费花园"，记下来不算成就装饰个数
	if id == "garden" and free_garden_keys.is_empty() and not decor.values().has("garden"):
		if not key in free_garden_keys:
			free_garden_keys.append(key)
	decor[key] = id
	city.add_decor(g, id)
	# 新兑换的圣诞树：发一份全新的惊喜状态（四样非积分奖励又能重新拿）
	if id == "xmas":
		var now := Time.get_unix_time_from_system()
		xmas_trees[decor_key(g, page)] = {
			"next_at": now + randf_range(XMAS_WAIT_MIN, XMAS_WAIT_MAX),
			"kind": "",
			"got": [],
		}
	bump_decor()
	save()


func clear_decor(g: Vector2i, city: GridCity, page: int = 0) -> void:
	decor.erase(decor_key(g, page))
	xmas_trees.erase(decor_key(g, page))
	city.remove_decor(g)
	save()


## 圣诞树状态（没有就补一份，next_at 还没排就随机排到 1 分钟 ~ 2 天后）。
## 改的是字典本体，调用方改完记得 save()。
func xmas_tree(g: Vector2i, page: int = 0, now: float = 0.0) -> Dictionary:
	var key := decor_key(g, page)
	if now <= 0.0:
		now = Time.get_unix_time_from_system()
	var raw: Variant = xmas_trees.get(key)
	var st: Dictionary
	if typeof(raw) != TYPE_DICTIONARY:
		st = {"next_at": 0.0, "kind": "", "got": []}
		xmas_trees[key] = st
	else:
		st = raw
	if typeof(st.get("got")) != TYPE_ARRAY:
		st["got"] = []
	if float(st.get("next_at", 0.0)) <= 0.0:
		st["next_at"] = now + randf_range(XMAS_WAIT_MIN, XMAS_WAIT_MAX)
	if typeof(st.get("kind")) != TYPE_STRING:
		st["kind"] = ""
	return st


## 装饰占位按「页」分开存：键是 "页号|x,z"。
## 老存档的键只有 "x,z"（那时候只有一张纸），读进来自然落在第 1 页（page 0）。
static func decor_key(g: Vector2i, page: int = 0) -> String:
	return "%d|%d,%d" % [page, g.x, g.y]


## 翻页前把纸面上现有的装饰记回档案（按当前页）。
## 场景里的装饰不一定都走过 place_decor —— 演示/出图用的城镇是直接
## add_decor 摆上去的。不先收一遍，翻走再翻回来它们就凭空消失了。
func capture_page(city: GridCity, page: int = 0) -> void:
	for g in city.decors:
		decor[decor_key(g as Vector2i, page)] = str(city.decors[g])


## 启动 / 翻页时把某一页的装饰灌回格子模型
func apply_to(city: GridCity, page: int = 0) -> void:
	var dirty := false
	for k in decor.keys():
		var key := str(k)
		var pg := 0
		var body := key
		if key.contains("|"):
			var kv := key.split("|")
			pg = int(kv[0])
			body = kv[kv.size() - 1]
		if pg != page:
			continue
		var parts := body.split(",")
		if parts.size() != 2:
			decor.erase(k)
			dirty = true
			continue
		var id := str(decor[k])
		# 存档里坏掉的 id（空着 / 拼错）不往纸面上摆，也不留在档案里 ——
		# 否则它会变成一颗灰球，占着格子又拆不掉
		if not Decor.known(id):
			decor.erase(k)
			dirty = true
			continue
		var g := Vector2i(int(parts[0]), int(parts[1]))
		# 早先的版本允许把路铺到湖面上（格心还在岸上、格身已经泡进水里）。
		# 载入时清掉：留着它，玩家会一直看见一条浮在水上的柏油路。
		if city.touched_by_lake(g, 0.40):
			decor.erase(k)
			dirty = true
			continue
		if city.in_bounds(g) and not city.is_built(g):
			city.add_decor(g, id)
	if dirty:
		save()
