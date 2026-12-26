# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name BuildingCatalog
extends RefCounted

## 建筑类型目录。
##
## 一条规则贯穿整个游戏：**所有房子都是写笔记写出来的**。
## 区别只在于你写的时候顺手选了我们是什么：
##   - 住宅（默认）：按心情上色，同心情相邻会连成一座大房子
##   - 功能建筑：有自己的墙色/屋顶色，门楣上挂一块招牌，不与住宅合体
##
## 为什么功能建筑不参与融合？因为一家餐厅和一间住家连成一体很奇怪；
## 更重要的是招牌必须只属于这一栋，一旦合体，长屋中间会冒出三块招牌。

const HOME := "home"

## 每一条：id / name / wall(浅墙色) / roof(屋顶主色) / dark(深色)
##        sign(招牌图案) / words(用来从笔记里猜，玩家不想选也行)
static var KINDS: Array = [
	{
		"id": "home", "name": "住宅", "sign": "",
		"wall": "ded1b6", "roof": "c8a06a", "dark": "8a6a48",
		"words": [],
		"blurb": "按心情上色，相邻同色会连成一整栋",
	},
	{
		"id": "restaurant", "name": "餐厅", "sign": "bowl",
		"wall": "efdcc4", "roof": "c05a3c", "dark": "8c3a26",
		"words": ["吃", "饭", "面", "汤", "餐厅", "好吃", "饿", "煮", "锅",
			"早餐", "午饭", "晚饭", "宵夜", "火锅", "饺子", "面条"],
		"blurb": "热汤和油烟味，居民最爱",
	},
	{
		"id": "grocery", "name": "杂货店", "sign": "jar",
		"wall": "e6ddc2", "roof": "7d8a52", "dark": "4e5a31",
		"words": ["杂货", "买", "商店", "小店", "超市", "洗发水", "酱油", "盐",
			"日用品", "便利"],
		"blurb": "什么都有一点，什么都找得到",
	},
	{
		"id": "fruit", "name": "水果店", "sign": "fruit",
		"wall": "f3e2c6", "roof": "e08b3a", "dark": "a85f22",
		"words": ["水果", "苹果", "橘子", "西瓜", "草莓", "桃", "葡萄", "梨",
			"香蕉", "橙"],
		"blurb": "门口摆着当季最甜的那一筐",
	},
	{
		"id": "veggie", "name": "蔬菜店", "sign": "leaf",
		"wall": "e9e6c8", "roof": "6f9a4e", "dark": "43652f",
		"words": ["蔬菜", "菜市场", "青菜", "萝卜", "番茄", "土豆", "白菜",
			"黄瓜", "买菜"],
		"blurb": "叶子上还带着早上的露水",
	},
	{
		"id": "barber", "name": "理发店", "sign": "barber",
		"wall": "eef0ef", "roof": "8aa6bd", "dark": "4a6b86",
		"words": ["理发", "剪头", "头发", "刘海", "发型", "洗头", "剃"],
		"blurb": "转啊转的彩柱，小孩看半天",
	},
	{
		"id": "farm", "name": "养殖场", "sign": "fence",
		"wall": "e8d9b8", "roof": "a8724a", "dark": "6d4529",
		"words": ["鸡", "鸭", "羊", "牛", "猪", "养殖", "喂", "牧场", "蛋",
			"牛奶", "兔子"],
		"blurb": "天没亮就开始热闹",
	},
	{
		"id": "post", "name": "邮局", "sign": "envelope",
		"wall": "e4e8dc", "roof": "3f7a55", "dark": "265039",
		"words": ["寄", "信", "邮", "明信片", "包裹", "快递", "邮票"],
		"blurb": "红绿邮筒，和一整个抽屉的旧信",
	},
	{
		"id": "police", "name": "警察局", "sign": "shield",
		"wall": "dfe2e8", "roof": "3c4a6b", "dark": "232d45",
		"words": ["警察", "报警", "丢", "被偷", "安全", "巡逻"],
		"blurb": "门口那盏灯晚上一直亮着",
	},
	{
		"id": "hospital", "name": "医院", "sign": "cross",
		"wall": "f2f1ec", "roof": "cf6a63", "dark": "8e3f3a",
		"words": ["医院", "看病", "发烧", "感冒", "疼", "吃药", "打针", "体检",
			"医生", "牙"],
		"blurb": "白墙红字，走廊里有消毒水味",
	},
	{
		"id": "school", "name": "学校", "sign": "book",
		"wall": "eedcbc", "roof": "b98a4e", "dark": "7d5a2e",
		"words": ["学校", "上课", "老师", "作业", "考试", "同学", "教室",
			"课本", "放学"],
		"blurb": "钟楼上的钟总慢两分钟",
	},
	{
		"id": "bakery", "name": "面包房", "sign": "bread",
		"wall": "f3e3c8", "roof": "c98a4b", "dark": "8a5626",
		"words": ["面包", "蛋糕", "烤", "甜", "黄油", "饼干", "面点"],
		"blurb": "整条街最先醒的房子",
	},
	{
		"id": "flower", "name": "花店", "sign": "flower",
		"wall": "f5e4e2", "roof": "d2879a", "dark": "96545f",
		"words": ["花", "玫瑰", "百合", "郁金香", "花店", "送花", "开花"],
		"blurb": "门口永远有一桶卖剩的雏菊",
	},
	{
		"id": "cafe", "name": "咖啡馆", "sign": "cup",
		"wall": "e9e2d6", "roof": "8a6a4c", "dark": "55402c",
		"words": ["咖啡", "拿铁", "美式", "奶茶", "下午茶", "坐一会", "喝"],
		"blurb": "两块方糖，和一个靠窗的座位",
	},
	{
		"id": "bookstore", "name": "书店", "sign": "shelf",
		"wall": "e2e7e4", "roof": "4f7f78", "dark": "2b5450",
		"words": ["书", "读", "小说", "书店", "图书馆", "翻", "看完"],
		"blurb": "靠墙的书架一直顶到天花板",
	},
	{
		"id": "cinema", "name": "电影院", "sign": "film",
		"wall": "ebe0cd", "roof": "a8455a", "dark": "6d2739",
		"words": ["电影", "影院", "银幕", "爆米花", "首映", "看片", "片子", "放映"],
		"blurb": "今晚七点一场，散场的人把街站满",
	},
	{
		# 唯一一个"有地方才能盖"的：得挨着水。
		# 约束写在资料里（water: true），放置时由 GridCity.lake_sides 判定。
		"id": "fishing", "name": "捕鱼小屋", "sign": "fish", "water": true,
		"wall": "e7e9dc", "roof": "5c8fa3", "dark": "315a68",
		"words": ["钓鱼", "鱼", "钓", "渔", "网", "湖", "岸边", "小船", "鱼竿",
			"捕鱼", "河里"],
		"blurb": "只能建在湖边 —— 门口永远晾着一根鱼竿",
	},
	{
		"id": "music", "name": "音乐厅", "sign": "note",
		"wall": "e8e4f0", "roof": "6a5a9a", "dark": "3f3570",
		"words": ["音乐", "歌", "唱", "钢琴", "演出", "音乐会", "旋律", "音乐厅",
			"节奏", "演奏", "吉他", "小提琴"],
		"blurb": "墙上贴着今晚的节目单 —— 记忆回响只在共建港湾里开演",
	},
	{
		"id": "observatory", "name": "天文台", "sign": "dome",
		"wall": "dfe4ec", "roof": "3d4a6e", "dark": "232c46",
		"words": ["星星", "天文", "望远镜", "夜空", "银河", "观星", "星座"],
		"blurb": "圆顶一开，整条街的灯都该关掉",
	},
	{
		# 12-23 新增（用户："再增加一个消防局"）。放表尾：词表里"演习"和学校同分时
		# 让先出现的学校赢；词表不用单字"火"/"烟"（火锅、抽烟会误判）。
		"id": "fire", "name": "消防局", "sign": "helmet",
		"wall": "efe2d0", "roof": "b5432f", "dark": "7a2a1f",
		"words": ["消防", "着火", "火灾", "灭火", "救火", "火警", "119",
			"消防车", "消防员", "冒烟", "浓烟", "演习", "警报"],
		"blurb": "卷帘门一响，整条街的心都提了一下",
	},
]

static var _by_id := {}

## 人口门槛：镇上先得住得下这么多人，才养得起这家店。
## 医院要 8 户人家才排得上班 —— 一条街两户人就开医院，反而假。
## 数字不是用来卡人的，是让"人多起来"这件事有回报：
## 每多写几栋房子的心事，镇上就解锁一种新店。
const POP_REQ := {
	"cafe": 2, "bakery": 3, "grocery": 3, "fruit": 3, "veggie": 3,
	"flower": 3, "restaurant": 4, "barber": 4, "bookstore": 4,
	"farm": 5, "post": 5, "police": 6, "school": 7, "hospital": 8,
	# 电影院要坐得满一半才开得下去；天文台是"镇子够大了才养得起"的那种
	"cinema": 6, "observatory": 9, "music": 5,
	# 捕鱼小屋不挑人口，挑地方（挨着湖）
	"fishing": 3,
	# 消防局：镇子有一定规模才养得起（比警察局晚、比医院早）
	"fire": 7,
}


static func pop_req(id: String) -> int:
	return int(POP_REQ.get(id, 0))


# --------------------------------------------------------------------------
# 三格 L 形公共建筑（12-23）：主楼两格（锚点 a 与 a+r）+ 车位一格（a+facing）
#
# 用户："警察局，邮局，医院，消防站……怎么不是三格的，其中一格放汽车。"
# 单一时点：占格（grid_city）、校验（main）、渲染（town_mesher）都问这里。
# 其余功能建筑仍是"一格本体 + 一格棚子"的老样子，不受影响。
# --------------------------------------------------------------------------
const CIVIC_L := ["post", "police", "hospital", "fire"]

static func is_civic_l(id: String) -> bool:
	return CIVIC_L.has(id)


## 累加型限额：同一种店，第 n 家要 n × 基础户数。
## 第一家餐厅 4 户，第二家 8 户，第三家 12 户 —— "人多起来"不是一道门，
## 是一条越往后走越宽的台阶：店越开越多，镇子也得跟着长大。
## already = 这里已经有几家（算上这一格改成的这一家之前）。
static func cost_for(id: String, already: int) -> int:
	return pop_req(id) * (maxi(0, already) + 1)


static func all() -> Array:
	return KINDS


static func get_kind(id: String) -> Dictionary:
	if _by_id.is_empty():
		for k in KINDS:
			_by_id[str(k["id"])] = k
		# 兼容老存档里的空类型
		_by_id[""] = _by_id[HOME]
	return _by_id.get(id, _by_id[HOME])


static func name_of(id: String) -> String:
	return str(get_kind(id)["name"])


static func is_home(id: String) -> bool:
	return id == HOME or id == ""


## 这种建筑是不是必须挨着水（现在只有捕鱼小屋）
static func needs_lake(id: String) -> bool:
	return bool(get_kind(id).get("water", false))


## 给 Mesher 用的三色板，结构与 MoodPalette.get_colors 完全一致，
## 所以屋顶/墙面/木构那一整套生成管线可以原样复用。
static func palette(id: String) -> Dictionary:
	var k := get_kind(id)
	return {
		"main": Color.html(str(k["roof"])),
		"light": Color.html(str(k["wall"])),
		"dark": Color.html(str(k["dark"])),
	}


## 从笔记文字里猜一个类型（玩家不选的时候用）。
## 命中越多关键词越优先；住宅不参与竞争。
static func guess(text: String) -> String:
	var best := HOME
	var best_n := 0
	for k in KINDS:
		var id := str(k["id"])
		if id == HOME:
			continue
		var n := 0
		for w in k["words"]:
			if text.find(str(w)) >= 0:
				n += 1
		# 长词更可信：单字命中不给满分
		if n > best_n:
			best_n = n
			best = id
	return best


## 只给社区用的：所有"可以被居民点名"的功能建筑
static func civic_ids() -> Array:
	var out: Array = []
	for k in KINDS:
		if str(k["id"]) != HOME:
			out.append(str(k["id"]))
	return out
