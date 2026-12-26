# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name DayNight
extends RefCounted

## 按**玩家本机时间**决定这座小镇现在是什么颜色。
##
## 以前这里只有一个 0~1 的"夜色浓度"：白天 / 黄昏 / 深夜三档。
## 但一天不是三档 —— 早上六点的纸是粉橘色的、正午惨白、四点半偏金、
## 落日在墙上留一层橙、入夜转成紫再转成蓝。所以现在改成一张
## **一天十段的色板**，每段给出这一刻的光色、光强、天光、背景、纸色、
## 后处理染色与太阳角度，段与段之间平滑过渡。
##
## 用法：`palette_at(hour)` 拿一个字典，调用方把值分别喂给
## DirectionalLight3D / Environment / 纸面 shader / 后处理 shader。
## 夜色浓度 `night` 仍然保留 —— 窗灯、路灯、水面的亮度全靠它。

## 每一段：h 小时 / name 此刻的名字 / sun 主光色 / sun_e 主光强 /
## fill 补光色 / fill_e 补光强 / amb 天光色 / amb_e 天光强 /
## bg 背景色 / paper 纸面乘色 / grade 后处理染色 / grade_m 染色强度 /
## exp 曝光 / night 夜色浓度 / yaw,pitch 太阳方位与高度
const KEYS := [
	{
		"h": 0.0, "name": "深夜",
		"sun": Color("8fa8d8"), "sun_e": 0.17,
		"fill": Color("5d7099"), "fill_e": 0.34,
		"amb": Color("7688ae"), "amb_e": 0.44,
		"bg": Color("1d2634"), "paper": Color("c9d4ec"),
		"grade": Color("6a80c0"), "grade_m": 0.14,
		"exp": 0.86, "night": 1.0, "yaw": -62.0, "pitch": -54.0, "paper_l": 0.64,
	},
	{
		"h": 4.6, "name": "黎明",
		"sun": Color("9fb0d0"), "sun_e": 0.22,
		"fill": Color("6c7fa6"), "fill_e": 0.34,
		"amb": Color("8b98b4"), "amb_e": 0.42,
		"bg": Color("35405a"), "paper": Color("d6dcee"),
		"grade": Color("7788bc"), "grade_m": 0.10,
		"exp": 0.87, "night": 0.92, "yaw": -96.0, "pitch": -66.0, "paper_l": 0.66,
	},
	{
		"h": 6.2, "name": "日出",
		"sun": Color("ffd6b2"), "sun_e": 0.56,
		"fill": Color("a9b6cf"), "fill_e": 0.26,
		"amb": Color("f0ded2"), "amb_e": 0.31,
		"bg": Color("f4ddca"), "paper": Color("fffaf4"),
		"grade": Color("ffc79a"), "grade_m": 0.09,
		"exp": 0.94, "night": 0.38, "yaw": -104.0, "pitch": -63.0, "paper_l": 0.75,
	},
	{
		"h": 7.6, "name": "清晨",
		"sun": Color("ffe2ba"), "sun_e": 0.63,
		"fill": Color("b6c9dc"), "fill_e": 0.22,
		"amb": Color("e8e8e4"), "amb_e": 0.30,
		"bg": Color("dfe8e2"), "paper": Color("fffaf2"),
		"grade": Color("ffdcbc"), "grade_m": 0.05,
		"exp": 0.92, "night": 0.08, "yaw": -78.0, "pitch": -52.0, "paper_l": 0.72,
	},
	{
		"h": 10.0, "name": "上午",
		"sun": Color("fff3da"), "sun_e": 0.68,
		"fill": Color("b7d0e6"), "fill_e": 0.20,
		"amb": Color("d9e6f0"), "amb_e": 0.26,
		"bg": Color("cfe0e2"), "paper": Color("fdfbf4"),
		"grade": Color("ffffff"), "grade_m": 0.02,
		"exp": 0.92, "night": 0.0, "yaw": -49.0, "pitch": -44.0, "paper_l": 0.68,
	},
	{
		"h": 12.6, "name": "正午",
		"sun": Color("fff8e8"), "sun_e": 0.74,
		"fill": Color("b9d2e8"), "fill_e": 0.18,
		"amb": Color("dce9f2"), "amb_e": 0.27,
		"bg": Color("c9dde2"), "paper": Color("fefcf6"),
		"grade": Color("fff6e2"), "grade_m": 0.03,
		"exp": 0.91, "night": 0.0, "yaw": -30.0, "pitch": -38.0, "paper_l": 0.66,
	},
	{
		"h": 16.2, "name": "午后",
		"sun": Color("ffe8bd"), "sun_e": 0.70,
		"fill": Color("b3c9de"), "fill_e": 0.20,
		"amb": Color("e6e2d6"), "amb_e": 0.26,
		"bg": Color("d8ded6"), "paper": Color("fefaf0"),
		"grade": Color("ffdfb4"), "grade_m": 0.05,
		"exp": 0.92, "night": 0.0, "yaw": -6.0, "pitch": -47.0, "paper_l": 0.70,
	},
	{
		"h": 18.4, "name": "落日",
		"sun": Color("ffcda4"), "sun_e": 0.60,
		"fill": Color("c0b0c8"), "fill_e": 0.26,
		"amb": Color("eed6c2"), "amb_e": 0.31,
		"bg": Color("efc8aa"), "paper": Color("fff8f0"),
		"grade": Color("ffb07a"), "grade_m": 0.10,
		"exp": 0.93, "night": 0.16, "yaw": 22.0, "pitch": -60.0, "paper_l": 0.76,
	},
	{
		"h": 19.8, "name": "暮色",
		"sun": Color("d0aeb8"), "sun_e": 0.38,
		"fill": Color("8391b8"), "fill_e": 0.30,
		"amb": Color("b0a4b8"), "amb_e": 0.36,
		"bg": Color("8a7e96"), "paper": Color("f3e8f0"),
		"grade": Color("b08ec0"), "grade_m": 0.11,
		"exp": 0.89, "night": 0.62, "yaw": 34.0, "pitch": -64.0, "paper_l": 0.70,
	},
	{
		"h": 21.4, "name": "入夜",
		"sun": Color("93a7d0"), "sun_e": 0.20,
		"fill": Color("62759e"), "fill_e": 0.34,
		"amb": Color("7d8db4"), "amb_e": 0.42,
		"bg": Color("2b3548"), "paper": Color("d3dbee"),
		"grade": Color("6f88c2"), "grade_m": 0.12,
		"exp": 0.87, "night": 0.95, "yaw": -20.0, "pitch": -56.0, "paper_l": 0.64,
	},
	{
		"h": 24.0, "name": "深夜",
		"sun": Color("8fa8d8"), "sun_e": 0.17,
		"fill": Color("5d7099"), "fill_e": 0.34,
		"amb": Color("7688ae"), "amb_e": 0.44,
		"bg": Color("1d2634"), "paper": Color("c9d4ec"),
		"grade": Color("6a80c0"), "grade_m": 0.14,
		"exp": 0.86, "night": 1.0, "yaw": -62.0, "pitch": -54.0, "paper_l": 0.64,
	},
]

const COLOR_KEYS := ["sun", "fill", "amb", "bg", "paper", "grade"]
const FLOAT_KEYS := ["sun_e", "fill_e", "amb_e", "exp", "night", "grade_m",
	"yaw", "pitch", "paper_l"]


static func now_hour() -> float:
	var t := Time.get_time_dict_from_system()
	return float(t["hour"]) + float(t["minute"]) / 60.0


## 一天里这一刻的整套光色。`hour` 可以是任意实数（会绕回 0~24）。
static func palette_at(hour: float) -> Dictionary:
	var hh := fposmod(hour, 24.0)
	var a: Dictionary = KEYS[0]
	var b: Dictionary = KEYS[KEYS.size() - 1]
	for i in range(KEYS.size() - 1):
		var k0: Dictionary = KEYS[i]
		var k1: Dictionary = KEYS[i + 1]
		if hh >= float(k0["h"]) and hh <= float(k1["h"]):
			a = k0
			b = k1
			break
	var span := maxf(0.001, float(b["h"]) - float(a["h"]))
	var t := clampf((hh - float(a["h"])) / span, 0.0, 1.0)
	# 平滑过渡：线性的色带在段落交接处会有一道折痕（尤其黄昏转夜）
	t = t * t * (3.0 - 2.0 * t)

	var out := {"hour": hh}
	for k in COLOR_KEYS:
		out[k] = (a[k] as Color).lerp(b[k] as Color, t)
	for k in FLOAT_KEYS:
		out[k] = lerpf(float(a[k]), float(b[k]), t)
	out["phase"] = str(a["name"]) if t < 0.5 else str(b["name"])
	return out


static func palette_now() -> Dictionary:
	return palette_at(now_hour())


## 夜色浓度单独一个入口：窗灯、路灯、水面只要这一个数
static func factor_at(h: float) -> float:
	return float(palette_at(h)["night"])


static func factor() -> float:
	return factor_at(now_hour())


## 给界面用的时刻文字："06:40"
static func clock_text(h: float) -> String:
	var hh := fposmod(h, 24.0)
	var m := int(floor((hh - floor(hh)) * 60.0))
	return "%02d:%02d" % [int(floor(hh)), clampi(m, 0, 59)]


## 给界面用的说明（"现在是黄昏"）
static func label(n: float) -> String:
	if n >= 0.85:
		return "深夜"
	if n >= 0.35:
		return "黄昏"
	return "白天"
