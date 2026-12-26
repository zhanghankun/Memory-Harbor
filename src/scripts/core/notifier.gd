# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name Notifier
extends RefCounted

## 本地通知的调度层（GDScript 侧）。
##
## 想做的是"一天没回来，就提醒一句"：
##   · 手机 —— 原生 local notification / AlarmManager，GDScript 碰不到，只能过桥；
##   · 电脑（Windows）—— 没有内建通知 API，这里用系统 Toast（PowerShell 起一条），
##     到点由游戏自己判断（桌面没有"App 没开也能响"的闹钟，见 can_notify()）。
##
## 用户反馈"手机端、电脑端都没收到通知"之后补的就是后半截：
## 电脑端以前只 print 一行日志，等于根本没有通知。
##
## 所以这一层只做三件事，Java 那侧怎么实现都不影响它：
##   1. 记住"上一次提醒是什么时候"（存档，跟账号/港湾一起走）
##   2. 算出"下一次该提醒的时刻"（按 INTERVAL_DAYS 天一轮）
##   3. 把请求交给桥
##
## 桥：**不需要 Android 插件（.gdap），走 Godot 4 内建的 JavaClassWrapper**，
## 直接反射一个静态方法集合类：
##   com.pengchengai.memoryharbor.HarborNotify
##     static boolean available()                    // 桥就位（Context 拿到没）
##     static boolean permitted()                    // 通知权限（Android 13+ 要用户点头）
##     static boolean scheduleAfterDays(double)      // 主用：从现在起 N 天排一次
##     static boolean scheduleAt(long ms)            // 绝对毫秒时间戳
##     static boolean scheduleWeeklyAt(long ms, String title, String body)
##                                                   // 每周小报告（独立的 requestCode）
##     static long    nextAt()                       // 下次提醒的毫秒；没排过是 0
##     static long    nextWeeklyAtStored()           // 下次周报的毫秒；没排过是 0
##     static void    cancel()                       // 撤回全部提醒
##     static void    showNow(String title, String body)
##     static boolean setWatch(String url, String city, String name)
##                    // 共建港湾的"离线更新"后台轮询（15 分钟一次，退到后台也查）
##
## 排程是**链式**的：闹钟到点后由原生 HarborAlarmReceiver 自己发通知并排下一次，
## 不依赖 App 启动；手机重启由 HarborBootReceiver 补排。所以 GDScript 这边只需要
## 在"用户打开过 App / 写过笔记"的时候调一次 schedule_after_interval() 重新起算。
##
## **例外：周报那条不链式。** 用户要求"只发一次，没看就一直挂着，下次打开 App 直接弹"，
## 所以 receiver 响过之后不再续排，下一次"周日 20:00" 只在报告真的被看过之后
## 由 main.gd 的 `_maybe_weekly()` 调 {@link schedule_weekly()} 排上。
## 于是调用 schedule_weekly() 之前要先确认"没有未读周报"（`_weekly_unread()`）。
##
## **桥不在时不能崩，也不能静默**：
##   · 桌面端 —— 系统 Toast 发不出去时只打一行日志（不挡任何玩法）
##   · 移动端但 Java 类没编进来 —— push_warning 一行，功能降级为"没有通知"，
##     不影响任何已有玩法（通知本来就是锦上添花）。
##
## 为什么全部用**动态**调用（Engine.get_singleton / wrapper.wrap）而不是
## 直接写 `JavaClassWrapper.wrap(...)`、`var c: JavaClass`：
## 这两个标识符只在 Android 构建里注册，桌面版直接写会在**解析期**就报"标识符
## 未定义"，整个工程连桌面都跑不起来。动态取单例 + 无类型变量则只有移动端会走。
##
## 存档口径跟 account.gd 一致：`ACC.data_dir()`，共建港湾里所有人共用一份，
## 私人港湾一人一份，没登录就落回 user:// —— 提醒跟着"这个人"走，不跟着设备走。

const ACC := preload("res://scripts/core/account.gd")

## 每天提醒一次（用户："应用外的通知做成一天一发"，提醒回来记笔记 / 完成任务 /
## 看看居民的对话）。正文每次轮换，语气换着来。
const INTERVAL_DAYS := 1
const INTERVAL_SECS := INTERVAL_DAYS * 86400

## Java 侧的静态方法集合类（全限定名）
const BRIDGE_CLASS := "com.pengchengai.memoryharbor.HarborNotify"

## 桥对象（JavaClass）缓存：只 wrap 一次
static var _bridge_cls = null
static var _bridge_tried := false

const STATE_FILE := "notifier.json"

const TITLE := "记忆港湾"

## 正文轮换：每次随机取一句，不然连着几周同一句话会被当成系统广告。
## 三类提醒都要占一席（用户原话："提醒用户回来记笔记，完成任务，看看居民的对话"）：
##   · 回来记笔记 —— "今天想写点什么吗 / 回来写两句 / 上一条还差个结尾"
##   · 完成任务   —— "还有件小事没做完 / 花园的小任务"
##   · 居民对话   —— "居民们今天聊了几句 / 听听他们在说什么 / 有居民在等你"
## **Java 侧 HarborNotify.BODIES 必须与这里逐字一致、顺序一致**（链式排程的
## 每一次文案由原生自己轮换），改一边记得同步另一边。
const BODIES := [
	"一天了。今天想写点什么吗？",
	"港湾里空着一座城，回来写两句？",
	"今天还有件小事没做完，回来收个尾？",
	"居民们今天聊了几句，回来听听？",
	"上一条心事还差个结尾 —— 回来补一句？",
	"花园守在门口，说还有小任务没做完。",
	"你写的那条心事，房子还在那儿站着。",
	"镇上的灯还亮着，回来坐一会儿，听听他们在说什么。",
	"有居民在等你回去看一眼。",
]


static func state_path() -> String:
	return ACC.store_dir() + STATE_FILE


## 存档内容只有两个字段：
##   last_notify_unix —— 上一次真的发出提醒的时刻（unix 秒）
##   confirmed        —— 已经给用户发过那条"提醒开着"的确认通知没有
## 以前只存一个数，加第二个字段时顺手改成整份读 / 整份写（覆盖写会把另一个键抹掉）。
static func _state() -> Dictionary:
	if not FileAccess.file_exists(state_path()):
		return {}
	var f := FileAccess.open(state_path(), FileAccess.READ)
	if f == null:
		return {}
	var raw := f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data as Dictionary


static func _state_write(d: Dictionary) -> void:
	var dir := ACC.store_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(state_path(), FileAccess.WRITE)
	if f == null:
		push_warning("Notifier: 写不进 %s，提醒状态没记住" % state_path())
		return
	f.store_string(JSON.stringify(d, "\t"))
	f.close()


## 上一次真的发出提醒的时刻（unix 秒）。没记录过 = 0。
static func last_notify_unix() -> int:
	return int(_state().get("last_notify_unix", 0))


static func set_last_notify_unix(ts: int) -> void:
	var d := _state()
	d["last_notify_unix"] = int(ts)
	_state_write(d)


## 已经确认过"这台设备能收到提醒"了吗（发过一条让用户当场看见的通知）
static func confirmed() -> bool:
	return bool(_state().get("confirmed", false))


static func set_confirmed(v: bool) -> void:
	var d := _state()
	d["confirmed"] = bool(v)
	_state_write(d)


static func is_mobile() -> bool:
	return OS.has_feature("mobile")


## 现在该不该发下一条：没发过、或者已经超过 INTERVAL_SECS 了
static func is_due(now_unix: int) -> bool:
	var last := last_notify_unix()
	if last <= 0:
		return true
	return now_unix - last >= INTERVAL_SECS


static func pick_body() -> String:
	return str(BODIES[randi() % BODIES.size()])


## 排一条定在 at_unix（unix 秒）的通知。桌面端只打日志。
##
## 原生那边的主入口是 scheduleAfterDays(double)（天数），所以这里把绝对时刻
## 换算成"还剩几天"再交过去 —— 对外仍然保留"定一个时刻"的语义，
## 内部只走一条 Java 代码路径。
##
## 注意：正文**不从这里传**（scheduleAfterDays 只收天数），链式排程的每一次
## 文案由原生 HarborAlarmReceiver 自己轮换。所以 BODIES 这边只用于桌面日志和
## notify_now；两边文案要保持一致，改一边记得同步另一边（见 android-adaptation.md）。
static func schedule_next(at_unix: int) -> void:
	if is_mobile():
		var now := int(Time.get_unix_time_from_system())
		var days := float(at_unix - now) / 86400.0
		# 至少留一点点：<= 0 的话"过 0 天"没有意义，直接当"马上"处理没好处
		_bridge_schedule(maxf(days, 0.01))
	else:
		# 桌面没有"App 没开也能响"的闹钟：这里只记账，下次启动时
		# `is_due()` 为真就当场弹一条系统通知（见 main.gd 的 _notify_boot）。
		print("NOTIFIER 桌面端记下下次提醒（本该在 %s）· %s / %s" % [
			Time.get_datetime_string_from_unix_time(at_unix), TITLE, pick_body()])


## 省事版：从现在起 INTERVAL_DAYS 天后再提醒
## （每次打开 App / 写笔记调用它一次，链式排程就从"此刻"重新起算）
static func schedule_after_interval(now_unix: int = -1) -> void:
	var now := now_unix
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	schedule_next(now + INTERVAL_SECS)


# --------------------------------------------------------------------------
# 每周小报告（周日 20:00）
#
# 与"每天回来"是**两条独立的闹钟**：Java 侧用不同的 requestCode / action，
# 互不覆盖。周报发出去之后，receiver 会把每日提醒从那一刻重新起算一天，
# 免得同一晚收到两条。
#
# 周报的"周日 20:00"必须按**本地时间**算 —— 通知是给人看的钟点，
# 用 UTC 算出来的 20:00 在 UTC+8 是凌晨 4 点。
# --------------------------------------------------------------------------

## 周报通知文案（docs/design/onboarding-and-weekly-copy.md C 节，逐字取用）
const WEEKLY_TITLE := "记忆港湾"
const WEEKLY_BODY := "这周的小报告整理好了，往下滑看看你写下的。"
const WEEKLY_HOUR := 20


## 下一个"周日 20:00"的 unix 秒（本地时间）。今天就是周日且还没到 20:00 → 就是今天。
static func next_weekly_unix(now_unix: int = -1) -> int:
	var now := now_unix
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(now + bias)   # 本地时间
	var wd := int(d["weekday"])                                  # 0 = 周日
	var day0: int = now - int(d["hour"]) * 3600 - int(d["minute"]) * 60 - int(d["second"])
	# 本周日（本地）的 00:00
	var sunday: int = day0 + ((7 - wd) % 7) * 86400
	var at: int = sunday + WEEKLY_HOUR * 3600
	if at <= now:
		at += 7 * 86400
	return at


## 排下一次周报。桌面/网页只打日志（没有本地通知，启动时由 main.gd 自己判断要不要弹）。
##
## 调用口径：**只在"周报已经被看过"之后调**，而且调之前要确认当前没有未读周报
## （main.gd 的 `_weekly_unread()`）。否则没看过的报告会每周再来一条。
static func schedule_weekly(now_unix: int = -1) -> void:
	var at := next_weekly_unix(now_unix)
	if is_mobile():
		_bridge_schedule_weekly(at * 1000, WEEKLY_TITLE, WEEKLY_BODY)
	else:
		print("NOTIFIER 桌面端不下周报通知（本来该在 %s 提醒）· %s / %s" % [
			Time.get_datetime_string_from_unix_time(at), WEEKLY_TITLE, WEEKLY_BODY])


## 周报桥：交给 Java 的 scheduleWeeklyAt(ms, title, body)。
## 失败只警告 —— 没有通知不影响玩法，用户下次打开 App 照样会看到报告。
static func _bridge_schedule_weekly(at_ms: int, title: String, body: String) -> bool:
	var c = _bridge()
	if c == null:
		push_warning("Notifier: 桥不可用，周报通知排不上（功能降级）")
		return false
	if not bool(c.available()):
		push_warning("Notifier: HarborNotify 还没拿到 Context，周报排不上")
		return false
	var ok := bool(c.scheduleWeeklyAt(at_ms, title, body))
	if not ok:
		push_warning("Notifier: scheduleWeeklyAt(%d) 返回 false" % at_ms)
	return ok


## 立刻推一条（调试 / 首次引导 / "试一条提醒" 都用它）。
## 返回"真的发出去了没有" —— 调用方据此决定要不要在游戏里补一句提示。
static func notify_now(title: String, body: String) -> bool:
	var ok := false
	if is_mobile():
		ok = _bridge_notify(title, body)
	else:
		ok = _desktop_toast(title, body)
		if not ok:
			print("NOTIFIER 桌面端没能弹出系统通知 · %s / %s" % [title, body])
	if ok:
		# 真的发出去了才记时间；没发出去就没发出去，不改存档
		set_last_notify_unix(int(Time.get_unix_time_from_system()))
	return ok


## 现在这台设备上"提醒"这件事到底能不能用：
##   · Windows —— 能（游戏开着时弹系统 Toast；关了不会响，见 schedule_next）
##   · Android —— 桥就位 **且** 通知权限已授予
##   · 网页 / 其他 —— 不能
## 留给「试一条提醒」按钮和诊断输出用。
static func can_notify() -> bool:
	if is_mobile():
		var c = _bridge()
		if c == null:
			return false
		return bool(c.available()) and bool(c.permitted())
	return OS.get_name() == "Windows"


## 给界面用的一句话：这台设备到底靠什么提醒
static func channel_text() -> String:
	if is_mobile():
		return "手机通知（一天没回来弹一条）"
	if OS.get_name() == "Windows":
		return "电脑右下角通知（游戏开着时弹）"
	return "这台设备不支持通知"


# ---------------------------------------------------------------------------
# 桌面端（Windows）系统通知
#
# Windows 没有给普通 exe 的内建通知 API（WinRT 的 Toast 要 AppUserModelID，
# 而 exe 没注册快捷方式就拿不到）。PowerShell 自带这条通路，所以这里：
#   1. 拼一段 PowerShell（ToastText02：标题 + 正文）；
#   2. 用 -EncodedCommand 传进去 —— 中文标题、引号、换行全都不用转义，
#      也不用往磁盘写临时 .ps1（user:// 路径里有中文，-File 反而容易翻车）；
#   3. create_process 起一个隐藏窗口的进程，立刻返回，不阻塞游戏。
#
# 失败（没有 PowerShell / 策略不允许）只返回 false，由调用方说一句，
# 绝不影响游戏本身 —— 通知本来就是锦上添花。
# ---------------------------------------------------------------------------

## Windows Toast 的 AppUserModelID：用系统自带 PowerShell 的那一个，
## 这样不用给我们的 exe 注册快捷方式也能弹出来（Windows 10/11 实测可弹）。
const TOAST_APP_ID := "{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\\WindowsPowerShell\\v1.0\\powershell.exe"


static func _desktop_toast(title: String, body: String) -> bool:
	if not can_notify():
		return false
	var script := _toast_script(title, body)
	var encoded := Marshalls.raw_to_base64(script.to_utf16_buffer())
	var args := PackedStringArray([
		"-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden",
		"-EncodedCommand", encoded,
	])
	var pid := OS.create_process("powershell.exe", args)
	if pid <= 0:
		push_warning("Notifier: 起不了 powershell.exe，系统通知发不出去")
		return false
	return true


## 拼那段 PowerShell。单引号字符串里把 `'` 写成 `''` 就安全了，
## 用户的正文是中文引号，不会碰到这个问题，但改名成英文缩写时可能碰。
static func _toast_script(title: String, body: String) -> String:
	var t := title.replace("'", "''")
	var b := body.replace("'", "''")
	var lines := PackedStringArray([
		"$ErrorActionPreference = 'Stop'",
		"[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null",
		"$t = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)",
		"$x = $t.GetElementsByTagName('text')",
		"$null = $x.Item(0).AppendChild($t.CreateTextNode('%s'))" % t,
		"$null = $x.Item(1).AppendChild($t.CreateTextNode('%s'))" % b,
		"$n = [Windows.UI.Notifications.ToastNotification]::new($t)",
		"[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('%s').Show($n)" % TOAST_APP_ID,
	])
	return "\n".join(lines)


## 应用图标角标（手机端；像微信左上角红标 + 未读数）。
## 电脑端的任务栏图标由 main.gd 直接改窗口图标（DisplayServer.set_icon），不走这里。
static func set_app_badge(n: int) -> void:
	if not is_mobile():
		return
	var c = _bridge()
	if c == null or not bool(c.available()):
		return
	c.setBadge(clampi(n, 0, 999))


## 共建港湾：告诉手机原生"我在哪座城、服务器地址是什么"。
## 退到后台以后，原生每 15 分钟自己去问一次 /updates；有新心事就弹通知。
## 传空串（url == ""）= 取消轮询（退出 / 删掉港湾时调）。
## 电脑端没有后台进程，什么也不做（电脑端靠应用开着时每 30 秒查一次，见 main.gd）。
static func harbor_watch(url: String, city: String, name: String) -> void:
	if not is_mobile():
		return
	var c = _bridge()
	if c == null:
		return
	if not bool(c.available()):
		return
	# 服务器开了访问口令的话，后台轮询也得带上（HarborSync 把口令记在 user://sync_token.txt）
	var tok := HarborSync.load_token()
	# 云托管分享链接带 sharecode（?sharecode=...）：网关要求每个请求都带，从地址里拆出来
	var share := HarborSync.share_code_of(url)
	if share.is_empty():
		share = HarborSync.share_code_of(_stored_sync_url())
	c.setWatch(url, city, name, tok, share)


## 本机记住的服务器地址（user://sync_url.txt），只给后台轮询找 sharecode 用
static func _stored_sync_url() -> String:
	if not FileAccess.file_exists("user://sync_url.txt"):
		return ""
	var f := FileAccess.open("user://sync_url.txt", FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text().strip_edges()
	f.close()
	return s


## 撤回全部提醒（以后做「关掉提醒」开关时调它）
static func cancel_all() -> void:
	var c = _bridge()
	if c == null:
		return
	c.cancel()


## 请求通知权限（Android 13+ 必须，否则通知会被系统静默丢掉）。
##
## **只该在用户真的写了东西之后调**，冷启动就弹系统框会打断新手引导。
## 返回值是"调完之后此刻授予了吗"：false 不代表用户拒绝 —— 系统弹框是异步的，
## 用户点完 `permitted()` 立刻变 true，下次启动再看 can_notify() 就知道结果。
## 用一个内存标记保证一个进程里只弹一次，免得每次存盘都弹。
static var _perm_asked := false

static func ensure_permission() -> bool:
	if not is_mobile():
		return false
	if _perm_asked:
		return can_notify()
	_perm_asked = true
	var c = _bridge()
	if c == null:
		return false
	if bool(c.available()) and bool(c.permitted()):
		return true
	c.requestPermission()
	return false


## 拿 Java 侧的 HarborNotify。桌面端 / 类没编进 APK 时返回 null（只警告一次）。
## 注意全部是动态调用：`JavaClassWrapper` / `JavaClass` 这两个名字只在 Android
## 构建里注册，写死会让桌面版在解析期就报错（见文件头）。
static func _bridge():
	if _bridge_tried:
		return _bridge_cls
	_bridge_tried = true
	if not is_mobile():
		return null
	if not Engine.has_singleton("JavaClassWrapper"):
		push_warning("Notifier: 这个平台没有 JavaClassWrapper，本地通知不可用")
		return null
	var wrapper = Engine.get_singleton("JavaClassWrapper")
	if wrapper == null:
		return null
	_bridge_cls = wrapper.wrap(BRIDGE_CLASS)
	if _bridge_cls == null:
		push_warning("Notifier: 找不到 %s（Java 类没编进 APK？通知功能降级）" % BRIDGE_CLASS)
	return _bridge_cls


## 排程：交给原生排下一次（链式的，原生到点自己发通知并排再下一次）
static func _bridge_schedule(days: float) -> bool:
	var c = _bridge()
	if c == null:
		push_warning("Notifier: 桥不可用，%.1f 天后的提醒排不上（功能降级，不影响游戏）" % days)
		return false
	if not bool(c.available()):
		push_warning("Notifier: HarborNotify 还没拿到 Context，提醒排不上")
		return false
	var ok := bool(c.scheduleAfterDays(days))
	if not ok:
		push_warning("Notifier: scheduleAfterDays(%.1f) 返回 false" % days)
	return ok


## 立刻发一条。返回"真的发出去了没有"（调用方据此决定要不要记时间）。
static func _bridge_notify(title: String, body: String) -> bool:
	var c = _bridge()
	if c == null:
		push_warning("Notifier: 桥不可用，这条通知发不出去")
		return false
	if not bool(c.available()):
		push_warning("Notifier: HarborNotify 还没拿到 Context，通知发不出去")
		return false
	if not bool(c.permitted()):
		# 没权限时系统会**静默丢掉**：这里先认出来，别让调用方以为发出去了
		push_warning("Notifier: 还没有通知权限，这条发不出去")
		return false
	c.showNow(title, body)
	return true

