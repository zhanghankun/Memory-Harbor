# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name MoodAnalyzer
extends RefCounted

## 心情提取（离线 · 确定性）：中文情感关键词词典打分 + 程度副词 / 否定词修正。
## 流程对齐 game-concept.md §3.1.1。

# 强烈程度副词：×1.5
const STRONG_ADVERBS: Array[String] = [
	"非常", "特别", "超级", "极其", "十分", "格外", "尤其", "无比",
	"太", "很", "好", "真",
]

# 弱化程度副词：×0.6
const WEAK_ADVERBS: Array[String] = [
	"有点", "有些", "稍微", "略微", "还算", "挺", "不太", "稍", "略",
]

# 否定词：×-1（在关键词前 ≤3 字窗口内命中即取反一次）
const NEGATIONS: Array[String] = [
	"没有", "并非", "毫不", "从不", "不", "没", "别", "无", "未",
]

# 心情关键词词典（每档 15 个左右常用词）
const KEYWORDS := {
	MoodPalette.Mood.CALM: [
		"平静", "安静", "安宁", "平淡", "日常", "放松", "舒服", "惬意",
		"安稳", "平和", "宁静", "淡然", "安心", "踏实", "悠闲", "从容", "岁月静好",
	],
	MoodPalette.Mood.JOY: [
		"开心", "高兴", "快乐", "幸福", "欢喜", "兴奋", "喜悦", "惊喜",
		"满足", "欣慰", "愉快", "甜蜜", "美好", "得意", "美滋滋", "乐呵呵", "开心极了",
	],
	MoodPalette.Mood.ANTICIPATION: [
		"期待", "希望", "盼望", "憧憬", "向往", "加油", "明天", "未来",
		"即将", "快要", "计划", "出发", "开始", "努力", "新的", "展望", "等不及",
	],
	MoodPalette.Mood.SADNESS: [
		"难过", "伤心", "悲伤", "忧伤", "失落", "沮丧", "遗憾", "委屈",
		"心酸", "低落", "痛苦", "难受", "心碎", "惆怅", "哀伤", "想哭", "泪",
		"累", "好累", "疲惫", "无奈", "没劲", "提不起", "压抑", "烦闷",
		"熬", "撑不", "麻木", "空落",
	],
	MoodPalette.Mood.ANGER: [
		"生气", "愤怒", "恼火", "讨厌", "气死", "崩溃", "受不了", "可恶",
		"凭什么", "暴躁", "火大", "气人", "冒火", "愤慨", "窝火", "烦",
		"无语", "离谱", "受够", "服了", "搞什么",
	],
	MoodPalette.Mood.LONELINESS: [
		"孤独", "孤单", "寂寞", "一个人", "没人", "无人", "冷清", "空荡",
		"独处", "没人懂", "落单", "空落落", "孤零零", "落寞", "形单影只",
	],
	MoodPalette.Mood.LONGING: [
		"想念", "思念", "怀念", "惦记", "牵挂", "想你", "想家", "回忆",
		"过去", "曾经", "从前", "那年", "还记得", "故乡", "家人", "好久不见", "妈妈", "爸爸",
	],
}

# 短句 / 口语句式表：这些表达几乎不带标准情绪词，但情绪指向很确定。
# 例：「又要写作业」没有情绪词，但「又要」是抱怨句式 → 归「忧伤」。
# 形式为 短语 -> [心情, 权重]，在关键词打分之后叠加。
static var PHRASE_HINTS := {
	# 抱怨 / 无奈（最容易被判成"平静"的一类）
	"又要": [MoodPalette.Mood.SADNESS, 1.3],
	"还得": [MoodPalette.Mood.SADNESS, 1.2],
	"又得": [MoodPalette.Mood.SADNESS, 1.2],
	"算了": [MoodPalette.Mood.SADNESS, 1.1],
	"唉": [MoodPalette.Mood.SADNESS, 1.1],
	"不想": [MoodPalette.Mood.SADNESS, 1.0],
	"好难": [MoodPalette.Mood.SADNESS, 1.1],
	"好累": [MoodPalette.Mood.SADNESS, 1.6],
	"累死": [MoodPalette.Mood.SADNESS, 1.7],
	"撑不住": [MoodPalette.Mood.SADNESS, 1.6],
	"没意思": [MoodPalette.Mood.SADNESS, 1.1],
	"无所谓": [MoodPalette.Mood.SADNESS, 0.9],
	"麻木": [MoodPalette.Mood.SADNESS, 1.3],
	# 愤怒的现代口语
	"受不了": [MoodPalette.Mood.ANGER, 1.5],
	"凭什么": [MoodPalette.Mood.ANGER, 1.6],
	"无语": [MoodPalette.Mood.ANGER, 1.2],
	"服了": [MoodPalette.Mood.ANGER, 1.1],
	"受够": [MoodPalette.Mood.ANGER, 1.7],
	# 思念
	"想你了": [MoodPalette.Mood.LONGING, 1.9],
	"想你": [MoodPalette.Mood.LONGING, 1.5],
	"想家": [MoodPalette.Mood.LONGING, 1.8],
	"好久不见": [MoodPalette.Mood.LONGING, 1.6],
	"back home": [MoodPalette.Mood.LONGING, 1.2],
	# 孤独
	"一个人": [MoodPalette.Mood.LONELINESS, 1.3],
	"没人": [MoodPalette.Mood.LONELINESS, 1.4],
	"空荡荡": [MoodPalette.Mood.LONELINESS, 1.4],
	# 期待
	"等不及": [MoodPalette.Mood.ANTICIPATION, 1.5],
	"好期待": [MoodPalette.Mood.ANTICIPATION, 1.7],
	"终于": [MoodPalette.Mood.ANTICIPATION, 0.9],
	# 喜悦
	"太好了": [MoodPalette.Mood.JOY, 1.5],
	"好开心": [MoodPalette.Mood.JOY, 1.7],
	"幸福": [MoodPalette.Mood.JOY, 1.3],
}


# 说明：概念文档伪代码写作「max(score) < 1 回落平静」，但 §7 示例
# 「有点想家了 → 思念」要求弱化副词（×0.6）的单次命中仍归入其情绪档，
# 故此处取弱化最低正分 0.6 作为阈值（等价于「无任何正向命中才回落」）。
# 如需回到严格「<1」语义，改为 1.0 即可。
const SIGNIFICANCE_THRESHOLD := 0.6


static func analyze(text: String) -> Dictionary:
	## 返回 { mood, secondary, scores }。
	## mood / secondary 为 MoodPalette.Mood 枚举值；scores 为各档得分。
	var scores := {}
	var first_idx := {}
	for m in MoodPalette.Mood.values():
		if m == MoodPalette.Mood.NEUTRAL:
			continue
		scores[m] = 0.0
		first_idx[m] = text.length() + 1

	# 扫描关键词
	for mood in KEYWORDS:
		for kw in KEYWORDS[mood]:
			var start := 0
			while true:
				var idx := text.find(kw, start)
				if idx == -1:
					break
				# 程度副词窗口（关键词前 ≤2 字）
				var win_deg := text.substr(maxi(0, idx - 2), mini(2, idx))
				# 否定词窗口（关键词前 ≤3 字）
				var win_neg := text.substr(maxi(0, idx - 3), mini(3, idx))

				var base := 1.0
				if _contains_any(win_deg, STRONG_ADVERBS):
					base *= 1.5
				elif _contains_any(win_deg, WEAK_ADVERBS):
					base *= 0.6
				if _contains_any(win_neg, NEGATIONS):
					base *= -1.0

				scores[mood] += base
				if idx < first_idx[mood]:
					first_idx[mood] = idx
				start = idx + kw.length()

	# 短语/口语句式加成（补关键词词典覆盖不到的短句情绪）
	for phrase in PHRASE_HINTS:
		var idx := text.find(phrase)
		if idx == -1:
			continue
		var hint: Array = PHRASE_HINTS[phrase]
		var hm: int = int(hint[0])
		var hw: float = float(hint[1])
		# 否定前缀会翻转短语的指向（「不想你」不是思念）
		var pre := text.substr(maxi(0, idx - 2), mini(2, idx))
		if _contains_any(pre, NEGATIONS):
			hw *= -0.8
		scores[hm] += hw
		if idx < first_idx[hm]:
			first_idx[hm] = idx

	# 负分收敛到 0（否定只做「向对立倾斜」的弱表达，此处按文档夹到 0）
	for m in scores:
		scores[m] = maxf(0.0, scores[m])

	# 取最高分档；平局取更早出现者
	var top: int = MoodPalette.Mood.CALM
	var top_score := -1.0
	for m in scores:
		if scores[m] > top_score or (scores[m] == top_score and first_idx[m] < first_idx[top]):
			top = m
			top_score = scores[m]

	# 无显著情绪回落「平静」
	if top_score < SIGNIFICANCE_THRESHOLD:
		top = MoodPalette.Mood.CALM
		top_score = 0.0

	# 辅助情绪：次高 ≥ 50% 记辅助
	var secondary: int = MoodPalette.Mood.NEUTRAL
	var second_score := -1.0
	for m in scores:
		if m != top and scores[m] > second_score:
			second_score = scores[m]
			secondary = m
	if top_score <= 0.0 or second_score < 0.5 * top_score:
		secondary = MoodPalette.Mood.NEUTRAL

	return {"mood": top, "secondary": secondary, "scores": scores}


static func _contains_any(s: String, words: Array) -> bool:
	for w in words:
		if s.contains(w):
			return true
	return false
