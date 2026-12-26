# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Logger
## TraceLog 的引擎日志钩子（Godot 4.5+ 才有的 Logger 类）。
##
## **为什么单独一个文件**：`extends Logger` 是解析期就要求这个类存在。
## 如果直接写在 trace_log.gd（autoload）里，在更老的引擎上整个 autoload 解析失败，
## 连带把启动搞坏。放这里由 trace_log.gd 用 `load()` 动态取，老引擎 load 返回 null，
## 主流程安静降级（只剩 TraceLog.mark() 可用）。
##
## 回调里**绝对不许** print / push_error / push_warning：日志回调里再打日志
## 会触发引擎的“While attempting to print an error, another error was printed”
## 递归保护，消息会被吞掉甚至打乱格式（实测：在回调里 print 连 stdout 都不出）。
## 所以这里只做字符串拼接 + 调 sink（Callable）把整条消息交给 TraceLog 去落盘。
##
## 实测 4.7.2 的行为（见 docs/architecture/crash-triage.md §3）：
##   · `_log_error(function, file, line, code, rationale, editor_notify, error_type, script_backtraces)`
##     会被 `push_error`(0) / `push_warning`(1) / 脚本运行时错误(2) / shader 错误(3) 触发，
##     并且带 `script_backtraces`（可用 `format()` 得到跟控制台一样的栈文本）。
##   · `_log_message(message, error)` 会收到 GDScript 的 `print()` / `printt()` / `prints()` /
##     `print_rich()`（error=false）以及引擎的消息级输出 —— 这条是被真机需求最看重的一半：
##     print 的进度打点也能落盘。
##   · 消息文本自带末尾换行，落盘前 strip 掉，保证“一条消息一行 + 栈另起行”的格式稳定。

## 由 trace_log.gd 在 add_logger 前塞进来：func(level: String, text: String) -> void
var sink: Callable


func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	if not sink.is_valid():
		return
	var level := "ERROR"
	if error_type == 1:
		level = "WARN"
	elif error_type == 2:
		level = "SCRIPT"
	elif error_type == 3:
		level = "SHADER"
	var sb := ""
	if code != null and not code.is_empty():
		sb += code
	else:
		sb += "(no message)"
	# 位置：function 可能是 "push_error"（引擎函数）也可能是脚本函数名
	sb += "  @ " + str(function)
	var where := ""
	if file != null and not file.is_empty():
		where = str(file)
		if line > 0:
			where += ":" + str(line)
	if not where.is_empty():
		sb += " (" + where + ")"
	if rationale != null and not rationale.is_empty():
		sb += " | " + rationale
	# 栈：format() 输出与编辑器/控制台里看到的一致（多行）
	if script_backtraces != null:
		for bt in script_backtraces:
			if bt == null:
				continue
			var txt := ""
			txt = bt.format()
			if txt != null and not txt.is_empty():
				sb += "\n" + txt
	sink.call(level, sb)


func _log_message(message: String, error: bool) -> void:
	if not sink.is_valid():
		return
	if message == null or message.is_empty():
		return
	sink.call("WARN" if error else "INFO", message)
