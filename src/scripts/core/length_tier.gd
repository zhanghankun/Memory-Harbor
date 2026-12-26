# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name LengthClassifier
extends RefCounted

## 文本长度分档（4 档），确定房屋规模 / 层数 / 是否含庭院侧屋。
## 规则对齐 game-concept.md §4。

enum Tier {
	SHORT,   # ≤20 短 · 小屋
	MEDIUM,  # 21–60 中 · 小楼
	LONG,    # 61–150 长 · 庭院小楼
	TALL,    # >150 超长 · 塔楼
}

const TIER_NAMES := {
	Tier.SHORT: "短 · 小屋",
	Tier.MEDIUM: "中 · 小楼",
	Tier.LONG: "长 · 庭院小楼",
	Tier.TALL: "超长 · 塔楼",
}

# 常见中英文标点（不含引号；引号在 _is_punctuation 里用码点判断，避免转义歧义）
const PUNCTUATION := "，。！？、；：（）【】《》…—·,.!?;:()[]{}<>@#$%^&*+=~`|\\/"


static func count_chars(text: String) -> int:
	## 去空白标点后的字符数（CJK 每字 = 1，ASCII 每字符 = 1，emoji 按码点 = 1）。
	var n := 0
	for ch in text:
		if ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
			continue
		if _is_punctuation(ch):
			continue
		n += 1
	return n


static func classify(text: String) -> Dictionary:
	## 返回 { tier, n, has_courtyard, has_annex }。
	var n := count_chars(text)
	var tier: int
	if n <= 20:
		tier = Tier.SHORT
	elif n <= 60:
		tier = Tier.MEDIUM
	elif n <= 150:
		tier = Tier.LONG
	else:
		tier = Tier.TALL

	var has_courtyard := tier == Tier.LONG or tier == Tier.TALL
	var has_annex := tier == Tier.TALL
	return {"tier": tier, "n": n, "has_courtyard": has_courtyard, "has_annex": has_annex}


static func _is_punctuation(ch: String) -> bool:
	if PUNCTUATION.contains(ch):
		return true
	# 引号类：ASCII 双/单引号 + 中文全角双/单引号
	var cp := ch.unicode_at(0)
	return cp == 0x22 or cp == 0x27 or cp == 0x201C or cp == 0x201D or cp == 0x2018 or cp == 0x2019
