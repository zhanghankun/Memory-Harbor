# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Node
## 运行轨迹日志（autoload：`TraceLog`）。
##
## **为什么要有它**：真机日志里 Java 的 `crash.log` 是空的（没抓到未捕获异常），
## `heartbeat.log` 显示进程在没有任何征兆的情况下就没了 —— 也就是说：
## 要么原生层崩了（SIGSEGV/SIGABRT/驱动/引擎），要么引擎自己被要求退出。
## 这两类都会在 Godot 的 stdout/stderr 上留下最后几行（`SCRIPT ERROR`、`ERROR:`、
## `WARNING:`、以及 C++ 侧打到 logcat 的 `Fatal signal`），但手机上没人看得到。
## 这个 autoload 把引擎/脚本这边能拿到的一切**持续**写进 `user://trace.log`，
## 下次随诊断包一起导出（HarborDiag 会去 app 私有目录里找 `trace.log`）。
##
## 抓什么（Godot 4.7.2 实测）：
##   · `print()` / `printt()` / `prints()` / `print_rich()` → `Logger._log_message(error=false)`，
##     连同 `push_error` / `push_warning` / 脚本运行时错误 / shader 错误
##     → `Logger._log_error`（带 `script_backtraces.format()` 的完整栈）
##   · 引擎自己的 `ERROR:` / `WARNING:` 输出（加载失败、资源错误等）→ 同样走 `_log_error`
##   · 手动打点：`TraceLog.mark("进港湾")`（给 main.gd 以后用，可加可不加）
##
## 抓不到什么（诚实说明）：
##   · 原生崩溃本身（SIGSEGV/SIGABRT 的信号、C++ 侧 abort 信息）—— 那是 libc 往
##     logcat 打的 `Fatal signal 11`，要靠 HarborDiag 抓的 logcat.txt；
##     但进程死之前 **Godot 侧最后一条 print/报错会留在 trace.log 里**，这就是它的价值。
##   · 进程被 SIGKILL / LMK 杀掉（没有机会写任何东西）—— 靠 heartbeat.log 的最后一行。
##
## 落盘约定：
##   · 路径 `user://trace.log`（Android 上就是 app 私有目录，HarborDiag 递归找）
##   · 每行带时间戳 `YYYY-MM-DD HH:MM:SS.mmm LEVEL 内容`，**每行都 flush**
##     （进程被硬杀/崩掉时，缓冲区里的东西就没了 —— 所以不能靠缓冲区）
##   · 超过 512KB 轮转：`trace.log` → `trace.old.log`（只留上一份）
##   · 只有一个文件句柄，进程内复用
##   · 任何失败都**吞掉**：写不进去就什么都不做，绝不 print/push_error（会递归）
##
## 副作用保证：
##   · 不依赖 main.gd；桌面 headless（`--selftest` 等）照常可用，只是多写一个文件
##   · 引擎没有 `OS.add_logger`（< 4.5）时安静降级：`mark()` 仍然写文件
##   · 4.5+ 才有 `Logger` 类，钩子在单独的 trace_logger.gd 里动态 load，取不到就跳过

const FILE := "user://trace.log"
const OLD_FILE := "user://trace.old.log"
const LOGGER_SCRIPT := "res://scripts/core/trace_logger.gd"

## 单个文件上限；超了轮转成 trace.old.log
const MAX_BYTES := 512 * 1024
## 单条消息上限（超长栈会被截断，免得一条消息把整个文件顶爆）
const MAX_TEXT := 8000
## 重入时最多排队多少条
const DEFERRED_MAX := 64

var _file: FileAccess = null
var _busy := false
var _deferred: Array = []
var _dropped := 0
var _logger = null
var _ready_done := false
## 连 user:// 都打不开（存储异常）时直接放弃：不然"打开失败 → 引擎报错 → 又回来写 → 又打开失败"
## 会转圈。放弃之后本进程内不再尝试（mark() 也变成空操作），但不影响游戏。
var _dead := false


func _init() -> void:
	# 在 **autoload 被实例化的那一刻** 就开写，不等 _ready()：
	# main 场景是在 autoload 之后才加载的，"场景 / 脚本加载失败"这类真正要命的报错
	# 发生在 _ready 之前，等 _ready 装钩子就漏掉了（实测确认过）。
	_install()
	_write("INFO", _banner())


func _ready() -> void:
	# 钩子和文件在 _init 里已经装好；这里只留一个入口注释，避免以后误以为没初始化。
	pass


func _exit_tree() -> void:
	# 正常退出：把钩子摘掉、句柄关掉（被硬杀时不会走到这里，但每行已 flush）
	if _logger != null:
		if OS.has_method("remove_logger"):
			OS.remove_logger(_logger)
		_logger = null
	if _file != null:
		_file.close()
		_file = null


## 手动打点：`TraceLog.mark("进港湾")`。
## （写成普通方法而不是 static：autoload 的 `TraceLog` 就是本节点的实例，直接 `TraceLog.mark(...)` 即可；
##  如果是 static，GDScript 会报 "static function called on instance" 的警告。）
func mark(text: String) -> void:
	_write("MARK", str(text))


## 现在日志开着没有（文件打不开时会一直为 false，方便排查）
func is_active() -> bool:
	return _file != null


## 把已经排队但还没落盘的内容立刻刷一下（一般用不到——每行本来就 flush）
func flush() -> void:
	if _file != null:
		_file.flush()


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

func _install() -> void:
	if _ready_done:
		return
	_ready_done = true
	if not OS.has_method("add_logger"):
		return                                   # 老引擎：只留 mark()
	var script: Script = load(LOGGER_SCRIPT)
	if script == null:
		return
	var lg = script.new()
	if lg == null:
		return
	# 回调里只做字符串拼接，落盘统一回到本节点（_write 有重入保护）
	lg.set("sink", Callable(self, "_on_engine_log"))
	OS.add_logger(lg)
	_logger = lg                                  # 保住引用：别让 GC 把钩子收走


func _on_engine_log(level: String, text: String) -> void:
	_write(level, text)


func _banner() -> String:
	var v := Engine.get_version_info()
	return "trace start | godot=%s | os=%s | model=%s | screen=%s" % [
		str(v.get("string", "?")),
		OS.get_name(),
		OS.get_model_name(),
		str(DisplayServer.screen_get_size()),
	]


## 写一条。带重入保护：写日志的过程中又冒出来的错误先排队，绝不在回调里递归写。
func _write(level: String, text: String) -> void:
	if _dead:
		return
	var msg := text
	if msg.length() > MAX_TEXT:
		msg = msg.substr(0, MAX_TEXT) + " …(截断)"
	if _busy:
		if _deferred.size() < DEFERRED_MAX:
			_deferred.append([level, msg])
		else:
			_dropped += 1
		return
	_busy = true
	_emit(level, msg)
	while not _deferred.is_empty():
		var item = _deferred.pop_front()
		if item is Array and item.size() == 2:
			_emit(str(item[0]), str(item[1]))
	if _dropped > 0:
		var n := _dropped
		_dropped = 0
		_emit("WARN", "（递归期间有 %d 条日志被丢弃）" % n)
	_busy = false


## 真正落到文件。任何一步失败都安静返回（这里绝不能报错/打印）。
## 真正落到文件。任何一步失败都安静返回（这里绝不能报错/打印）。
func _emit(level: String, text: String) -> void:
	if _dead:
		return
	if _file == null:
		_open()
		if _file == null:
			return
	var body := text.replace("\r\n", "\n").replace("\r", "\n").strip_edges(false, true)
	if body.is_empty():
		body = "(空)"
	var payload := "%s %s %s\n" % [_stamp(), level, body]
	if _file.get_length() + payload.to_utf8_buffer().size() > MAX_BYTES:
		_rotate()
		if _file == null:
			return
	_file.store_string(payload)
	_file.flush()


func _open() -> void:
	_file = null
	if FileAccess.file_exists(FILE):
		# 追加：READ_WRITE 打开已经存在的文件，游标挪到末尾
		_file = FileAccess.open(FILE, FileAccess.READ_WRITE)
		if _file != null:
			_file.seek_end()
	if _file == null:
		# 第一次写：WRITE 会新建（文件不存在时 READ_WRITE 打不开）
		_file = FileAccess.open(FILE, FileAccess.WRITE)
	if _file == null:
		# 连新建都不行：放弃（见 _dead 的注释）。FileAccess.open 失败时引擎自己会往
		# stderr 打一行 ERROR，那一行会回到本类的回调里 —— 靠 _dead 一次性掐断。
		_dead = true


func _rotate() -> void:
	if _file != null:
		_file.close()
		_file = null
	if FileAccess.file_exists(OLD_FILE):
		DirAccess.remove_absolute(OLD_FILE)
	if FileAccess.file_exists(FILE):
		DirAccess.rename_absolute(FILE, OLD_FILE)
	_open()


func _stamp() -> String:
	# "2026-12-20 10:15:00" + 毫秒（get_ticks_msec 的毫秒位与墙上时钟毫秒位不一定同相，
	# 但只用来排先后顺序，够用；心跳日志里 Java 那边有真正的 System.currentTimeMillis）
	var t := Time.get_datetime_string_from_system(false, true)
	return "%s.%03d" % [t, Time.get_ticks_msec() % 1000]
