# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name MoodPalette
extends RefCounted

## 心情 7 档 + 中性，三调色板（主 / 浅 / 深），渲染权威。
## 色值已对齐 design/art-bible/art-bible.md §2.3 与 game-concept.md §3.2。

enum Mood {
	CALM,          # 平静
	JOY,           # 喜悦
	ANTICIPATION,  # 期待
	SADNESS,       # 忧伤
	ANGER,         # 愤怒
	LONELINESS,    # 孤独
	LONGING,       # 思念
	NEUTRAL,       # 中性默认
}

const MOOD_NAMES := {
	Mood.CALM: "平静",
	Mood.JOY: "喜悦",
	Mood.ANTICIPATION: "期待",
	Mood.SADNESS: "忧伤",
	Mood.ANGER: "愤怒",
	Mood.LONELINESS: "孤独",
	Mood.LONGING: "思念",
	Mood.NEUTRAL: "中性",
}

const MOOD_DESCRIPTIONS := {
	Mood.CALM: "舒缓安静的青绿",
	Mood.JOY: "明亮温暖的暖黄",
	Mood.ANTICIPATION: "透亮晴朗的天蓝",
	Mood.SADNESS: "沉静的蓝灰",
	Mood.ANGER: "陶土般的暖红",
	Mood.LONELINESS: "接近无色的雾灰",
	Mood.LONGING: "暮色薰衣草紫",
	Mood.NEUTRAL: "米黄中性",
}


static func get_colors(mood: int) -> Dictionary:
	## 返回 { main, light, dark }，均为 Color。
	match mood:
		Mood.CALM:
			return {"main": Color.html("a8cfc2"), "light": Color.html("c8e2d9"), "dark": Color.html("7fae9f")}
		Mood.JOY:
			return {"main": Color.html("f7c96b"), "light": Color.html("fbe3a8"), "dark": Color.html("d9a63d")}
		Mood.ANTICIPATION:
			return {"main": Color.html("93c7ec"), "light": Color.html("c2e2f6"), "dark": Color.html("5f9bc6")}
		Mood.SADNESS:
			return {"main": Color.html("8b9bc0"), "light": Color.html("b6c2d8"), "dark": Color.html("5e6c8e")}
		Mood.ANGER:
			return {"main": Color.html("d98b78"), "light": Color.html("e8b3a6"), "dark": Color.html("a85f4c")}
		Mood.LONELINESS:
			return {"main": Color.html("aeb3ba"), "light": Color.html("cdd1d6"), "dark": Color.html("858a91")}
		Mood.LONGING:
			return {"main": Color.html("c0a3d0"), "light": Color.html("d8c2e2"), "dark": Color.html("967ba8")}
		_:
			return {"main": Color.html("e3d5b8"), "light": Color.html("f0e7d2"), "dark": Color.html("c4b390")}
