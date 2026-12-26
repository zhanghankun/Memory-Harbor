# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name Weather
extends RefCounted

## 天气：晴天 / 雨天 / 雪天，以及"跟着当地天气走"。
##
## 三层，互不越界：
##   1. **状态**（这个文件的上半）：用户选了哪一档（mode）、现在真正在下什么
##      （resolved）。`AUTO` 是个"解析器"，它本身不是一种天气 —— 取不到当地
##      天气时就退回上一次取到的那一档，再取不到就晴。
##   2. **表现**（下半）：雨丝 / 雪花的粒子，屋檐和地面的积雪（那些白片是
##      TownMesher / Scenery 建房子时顺手埋进去的，名字都以 `SNOW_` 开头，
##      这里只负责整片开关），以及调光（把 DayNight 的色板按天气压一压）。
##   3. **存档**：`ACC.data_dir()/weather.json` —— 跟人走，不跟设备走。
##      共建港湾里所有人共用一份（天气是"这座城的天"，不是"我的天"）。
##
## 为什么天气要调光而不是只加粒子：雨里太阳还是正午的白，读起来像"晴天里
## 有人在楼上泼水"。所以雨天把主光压到 55%、色温往冷灰推；雪天反过来，
## 天光提亮、整体偏蓝白 —— 雪天是"亮得发闷"，不是"暗"。
##
## 联网：拿"当地天气"要两步，都不需要 key：
##   ① https://ipwho.is/                    → 经纬度 + 城市名（按出口 IP 定位）
##   ② https://api.open-meteo.com/v1/forecast?latitude=..&longitude=..&current=weather_code
## 两个都开 CORS，浏览器里也能直连；桌面 / 安卓同理。任何一步失败都不报错、
## 不挡玩法，只是安静地退回上一档（离线时玩家看到的还是上次那个天）。
##
## 手机 / 浏览器 / 桌面走的是**同一份代码**，没有平台分支 —— 这也是
## "同步到每个端"最省事的做法：只有一份逻辑，就没有"某个端忘了改"。

const ACC := preload("res://scripts/core/account.gd")

enum Kind { AUTO, CLEAR, RAIN, SNOW, OFF }

const NAMES := {
	Kind.AUTO: "跟随当地",
	Kind.CLEAR: "晴天",
	Kind.RAIN: "雨天",
	Kind.SNOW: "雪天",
	Kind.OFF: "关掉天气",
}
## 顶栏那颗小胶囊上只放一个字：地方小，别塞整句
const SHORT := {
	Kind.AUTO: "跟随",
	Kind.CLEAR: "晴",
	Kind.RAIN: "雨",
	Kind.SNOW: "雪",
	Kind.OFF: "关",
}

const STATE_FILE := "weather.json"
## 当地天气多久重取一次：半小时。天气不会半小时一变，但换了城市要能跟上。
const REFRESH_SECS := 1800

static var mode: int = Kind.AUTO
## 现在真正在下的那一档（AUTO 已经从当地天气解析出来了）
static var resolved: int = Kind.CLEAR
## 取到的城市名，只用来在面板上写一句"深圳 · 雨"
static var place := ""
## 上一次自动取到的天气：离线兜底 + 启动第一帧就有天可显示
static var last_auto: int = Kind.CLEAR
static var last_fetch: int = 0

static var _http: HTTPRequest
static var _fetching := false
static var _stage := 0            # 0 闲 / 1 取坐标 / 2 取天气
static var _lat := 0.0
static var _lon := 0.0


# --------------------------------------------------------------------------
# 状态与存档
# --------------------------------------------------------------------------

static func state_path() -> String:
	return ACC.store_dir() + STATE_FILE


static func load_state() -> void:
	mode = Kind.AUTO
	last_auto = Kind.CLEAR
	last_fetch = 0
	place = ""
	var f := FileAccess.open(state_path(), FileAccess.READ)
	if f == null:
		resolved = Kind.CLEAR
		return
	var raw := f.get_as_text()
	f.close()
	var d = JSON.parse_string(raw)
	if typeof(d) != TYPE_DICTIONARY:
		resolved = Kind.CLEAR
		return
	mode = clampi(int(d.get("mode", Kind.AUTO)), 0, Kind.OFF)
	last_auto = clampi(int(d.get("last_auto", Kind.CLEAR)), 0, Kind.OFF)
	last_fetch = int(d.get("last_fetch", 0))
	place = str(d.get("place", ""))
	if last_auto == Kind.AUTO or last_auto == Kind.OFF:
		last_auto = Kind.CLEAR
	resolved = last_auto if mode == Kind.AUTO else mode


## 自检时把它关掉：跑测试不该改玩家的天气存档
static var no_save := false


static func save_state() -> void:
	if no_save:
		return
	var dir := state_path().get_base_dir()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var f := FileAccess.open(state_path(), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"mode": mode, "last_auto": last_auto,
		"last_fetch": last_fetch, "place": place,
	}))
	f.close()


## 用户点了某一档。AUTO 之外的四档都是立刻生效的（不用等联网）。
static func set_mode(m: int) -> void:
	mode = clampi(m, 0, Kind.OFF)
	resolved = (last_auto if mode == Kind.AUTO else mode)
	if resolved == Kind.AUTO or resolved == Kind.OFF:
		resolved = Kind.CLEAR
	# "关掉天气"和"晴天"对画面是同一件事，但对存档不是：
	# 选了关掉，以后 AUTO 取到的雨也不许自己冒出来。
	if mode == Kind.OFF:
		resolved = Kind.OFF
	save_state()


static func label() -> String:
	return str(NAMES.get(mode, "跟随当地"))


## 面板上那行小结："跟随当地 · 深圳 · 雨"
static func summary() -> String:
	if mode != Kind.AUTO:
		return str(NAMES.get(mode, "晴天"))
	var k := str(SHORT.get(last_auto, "晴"))
	if place.is_empty():
		return "跟随当地 · %s" % k
	return "跟随当地 · %s · %s" % [place, k]


## 现在要不要下雨 / 下雪（AUTO 已经解析过）
static func raining() -> bool:
	return resolved == Kind.RAIN


static func snowing() -> bool:
	return resolved == Kind.SNOW


static func show_any() -> bool:
	return resolved == Kind.RAIN or resolved == Kind.SNOW


## 当地 WMO 天气码 → 我们这三档。
## 云、雾、毛毛雨都归到"晴"：这一版只有三种天，云天一多就会有一半时间
## 停在"灰"，反而看不出"我选了晴"和"今天阴"的差别。
static func kind_from_wmo(code: int) -> int:
	if code in [71, 73, 75, 77, 85, 86]:
		return Kind.SNOW
	if code >= 51 and code <= 67:
		return Kind.RAIN
	if code >= 80 and code <= 82:
		return Kind.RAIN
	if code >= 95:
		return Kind.RAIN
	return Kind.CLEAR


# --------------------------------------------------------------------------
# 联网取当地天气（两步，都失败也不崩）
# --------------------------------------------------------------------------

## 要不要现在去取：AUTO 档 + 距上次超过 REFRESH_SECS，或者从没取过。
static func want_refresh() -> bool:
	if mode != Kind.AUTO:
		return false
	var now := int(Time.get_unix_time_from_system())
	if last_fetch > 0 and now - last_fetch < REFRESH_SECS:
		return false
	return true


static func refresh_auto(host: Node) -> void:
	if _fetching or host == null:
		return
	if _http == null or not is_instance_valid(_http):
		_http = HTTPRequest.new()
		_http.timeout = 9.0
		_http.name = "WeatherHTTP"
		host.add_child(_http)
		_http.request_completed.connect(_on_http)
	_fetching = true
	_stage = 1
	# 按出口 IP 定位：不用问用户要定位权限（安卓要弹窗、浏览器要授权弹窗，
	# 而"你在哪座城"这件事对天气库来说粗到城市级就够用了）
	if _http.request("https://ipwho.is/") != OK:
		_finish(false)


static func _on_http(_result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var txt := body.get_string_from_utf8()
	if _stage == 1:
		if code != 200:
			_finish(false)
			return
		var d = JSON.parse_string(txt)
		if typeof(d) != TYPE_DICTIONARY or not bool(d.get("success", false)):
			_finish(false)
			return
		_lat = float(d.get("latitude", 0.0))
		_lon = float(d.get("longitude", 0.0))
		place = str(d.get("city", ""))
		if _lat == 0.0 and _lon == 0.0:
			_finish(false)
			return
		_stage = 2
		var url := ("https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f"
			+ "&current=weather_code") % [_lat, _lon]
		if _http.request(url) != OK:
			_finish(false)
		return
	# 第二步：天气码
	if code != 200:
		_finish(false)
		return
	var w = JSON.parse_string(txt)
	if typeof(w) != TYPE_DICTIONARY:
		_finish(false)
		return
	var cur = w.get("current", {})
	if typeof(cur) != TYPE_DICTIONARY:
		_finish(false)
		return
	last_auto = kind_from_wmo(int(cur.get("weather_code", 0)))
	last_fetch = int(Time.get_unix_time_from_system())
	if mode == Kind.AUTO:
		resolved = last_auto
	save_state()
	_finish(true)


static func _finish(ok: bool) -> void:
	_fetching = false
	_stage = 0
	if not ok:
		# 取不到就保持原样（包括"从没取到过"时停在晴）。
		# 不弹提示：天气是氛围，不该因为它没连上就打断玩家。
		last_fetch = int(Time.get_unix_time_from_system()) - REFRESH_SECS + 300
	if _on_change.is_valid():
		_on_change.call()


## 天气变了（用户选的 / 自动取到的）要通知界面重画那颗胶囊
static var _on_change: Callable


static func set_listener(cb: Callable) -> void:
	_on_change = cb


# --------------------------------------------------------------------------
# 调光：把 DayNight 的色板按天气压一压 / 提一亮
# --------------------------------------------------------------------------

## 返回一份**改过**的色板（不改传进来的那份：它是缓存里的常驻对象）。
## 只动四个键：主光色与强度、天光色与强度、背景、后处理染色。
static func adjust_palette(p: Dictionary) -> Dictionary:
	if not show_any():
		return p
	var out := p.duplicate()
	var sun: Color = p["sun"]
	var amb: Color = p["amb"]
	var bg: Color = p["bg"]
	var grade: Color = p["grade"]
	if resolved == Kind.RAIN:
		# 雨：天光进不来，主光也散掉 —— 压到 55%，色温往冷灰推，
		# 背景压成一张"湿纸"（不是全黑：这个世界的雨是纸上的雨）
		out["sun"] = sun.lerp(Color("9fb0bf"), 0.55)
		out["sun_e"] = float(p["sun_e"]) * 0.55
		out["amb"] = amb.lerp(Color("a9b7c4"), 0.45)
		out["amb_e"] = float(p["amb_e"]) * 0.92
		out["bg"] = bg.lerp(Color("8f9aa6"), 0.35)
		out["grade"] = grade.lerp(Color("7f93a8"), 0.5)
		out["grade_m"] = minf(float(p["grade_m"]) + 0.10, 0.42)
	elif resolved == Kind.SNOW:
		# 雪：亮得发闷。主光不弱，但颜色被雪面反射成蓝白，天光反而更亮
		out["sun"] = sun.lerp(Color("e8f2ff"), 0.55)
		out["sun_e"] = float(p["sun_e"]) * 0.80
		out["amb"] = amb.lerp(Color("dbe6f5"), 0.55)
		out["amb_e"] = float(p["amb_e"]) * 1.18
		out["bg"] = bg.lerp(Color("e3ebf4"), 0.40)
		out["grade"] = grade.lerp(Color("cfdff0"), 0.45)
		out["grade_m"] = minf(float(p["grade_m"]) + 0.04, 0.40)
	return out


# --------------------------------------------------------------------------
# 粒子：雨丝 / 雪花
# --------------------------------------------------------------------------

## 一圈柔边圆点。雨丝是把它竖着拉长，雪花是压小 —— 一张纹理两用。
static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## 一粒雨 / 一片雪用的材质。
##
## 颜色直接烤进 albedo，**不用**顶点色（CPUParticles 的 `color`）：那条路在
## 少数帧上会算出 (0,0,0) 的粒子，白茫茫的雪里突然冒出一颗黑点（探针截图里
## 抓到过）。雨和雪各自一份材质，反而更省事。
static func _spray_mat(tex: Texture2D, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = tint
	m.disable_receive_shadows = true
	m.no_depth_test = false
	return m


## 在 host 底下建两套粒子（雨 / 雪），先都藏着。
## 返回 {"rain": CPUParticles3D, "snow": CPUParticles3D}，main.gd 每帧把它们
## 挪到镜头中心 —— 只在镜头附近下，屏幕外的粒子一个都不算。
static func build_fx(host: Node3D) -> Dictionary:
	var dot := _soft_dot()

	var rain := CPUParticles3D.new()
	rain.name = "WeatherRain"
	rain.emitting = false
	rain.visible = false
	rain.amount = 1600
	rain.lifetime = 1.0
	rain.preprocess = 0.6
	rain.local_coords = false
	# 可见包围盒必须自己放大：默认只有 8×8×8，而雨丝从 4 米高处一路落到地面，
	# 出了这个盒子整团粒子就"凭空消失"（第一版的雪就是这么一片都看不见的）。
	rain.visibility_aabb = AABB(Vector3(-16, -16, -16), Vector3(32, 32, 32))
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(8.0, 3.0, 8.0)
	rain.direction = Vector3(0.06, -1, 0)
	rain.spread = 2.0
	rain.gravity = Vector3(0, -6.0, 0)
	rain.initial_velocity_min = 7.0
	rain.initial_velocity_max = 10.0
	rain.scale_amount_min = 0.8
	rain.scale_amount_max = 1.3
	var rq := QuadMesh.new()
	rq.size = Vector2(0.020, 0.42)
	rq.material = _spray_mat(dot, Color(0.86, 0.93, 1.0, 0.55))
	rain.mesh = rq
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(rain)

	var snow := CPUParticles3D.new()
	snow.name = "WeatherSnow"
	snow.emitting = false
	snow.visible = false
	snow.amount = 2400
	snow.lifetime = 5.5
	snow.preprocess = 2.0
	snow.local_coords = false
	snow.visibility_aabb = AABB(Vector3(-16, -16, -16), Vector3(32, 32, 32))
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(9.0, 3.2, 9.0)
	snow.direction = Vector3(0.10, -1, 0.05)
	snow.spread = 12.0
	snow.gravity = Vector3(0.16, -0.30, 0.05)
	snow.initial_velocity_min = 0.42
	snow.initial_velocity_max = 0.95
	snow.angular_velocity_min = -40.0
	snow.angular_velocity_max = 40.0
	snow.scale_amount_min = 0.55
	snow.scale_amount_max = 1.25
	var sq := QuadMesh.new()
	sq.size = Vector2(0.115, 0.115)
	sq.material = _spray_mat(dot, Color(0.97, 0.99, 1.0, 0.90))
	snow.mesh = sq
	snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(snow)

	return {"rain": rain, "snow": snow}


## 每帧：把粒子云挪到镜头看的地方。
##
## 抬的高度是**按画面**定的，不是按"天上"：这台镜头是正交俯视（size 5~17），
## 焦点在镇上，画面里的垂直跨度只有几米。第一版把粒子云抬到 4.2 米 ——
## 粒子全在画面上沿之外，截图里"一片都没有"。现在抬 2.2 米、盒子给 ±2.2，
## 粒子正好铺满镜头看得见的那一层空气。
static func follow(fx: Dictionary, at: Vector3) -> void:
	for k in fx.keys():
		var p = fx[k]
		if p == null or not is_instance_valid(p):
			continue
		var n: Node3D = p
		n.global_position = at + Vector3(0.0, 2.2, 0.0)


static func apply_fx(fx: Dictionary) -> void:
	var r = fx.get("rain")
	var sn = fx.get("snow")
	if r != null and is_instance_valid(r):
		var on: bool = raining()
		r.visible = on
		r.emitting = on
	if sn != null and is_instance_valid(sn):
		var on2: bool = snowing()
		sn.visible = on2
		sn.emitting = on2


## 积雪：TownMesher / Scenery 建房子时把白片埋进了场景，名字统一 `SNOW_` 开头。
## 这里递归找一遍开关 —— 天气变化很稀疏（点一下才变），没必要维护额外索引。
## 白片是挂在每栋房子（Block_*）底下的，所以不能只看一层。
static func apply_snow(root: Node, on: bool) -> void:
	if root == null:
		return
	for c in root.get_children():
		if str(c.name).begins_with("SNOW_"):
			var g := c as Node3D
			if g != null:
				g.visible = on
		if c.get_child_count() > 0:
			apply_snow(c, on)
