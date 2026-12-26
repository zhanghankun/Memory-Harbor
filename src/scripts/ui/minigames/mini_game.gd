# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name MiniGame
extends Control

## 小游戏的共同底座：一张 520×600 的纸卡，上面是标题、规则、本局进度、
## 中间一块画板（子类自己 `_draw`）、下面一行按钮。
##
## **内部分和外部港湾货币是两笔账**：
##   · 内部分 —— 本局自己攒的分，只在游戏里，达到 `game_win_score()` 就算"这一局赢了"；
##   · 外部港湾货币 —— 赢了才进你的港湾货币，一次 5 点；每个游戏每天最多赢 3 次，
##     拿满了就写"今天这份已经拿满了"，再怎么玩也不再加。
## 五子棋没有内部分：赢就是赢（+2），和棋 +1，输了 0。
##
## 每局还有一个"步数预算"（`game_budget()`），走完了这一局自然结束 ——
## 不再是"扣不起分就结束"，所以玩得差不会把港湾货币玩没。

signal closed

const INK := Color(0.28, 0.24, 0.19)
const INK_SOFT := Color(0.47, 0.42, 0.34)
const PAPER := Color(0.984, 0.975, 0.949)
const LINE := Color(0.80, 0.77, 0.69)
const ACCENT := Color(0.616, 0.729, 0.588)
const GOLD := Color(0.62, 0.47, 0.22)

## 画板：子类都在这块矩形里画，坐标是控件局部坐标
const BOARD := Rect2(30.0, 96.0, 460.0, 400.0)

## 用户给的两张素材：方格纸（打底）+ 蓝便签（选项 / 按钮）。
## 小游戏以前是一张纯白卡 + 米色圆角键 —— 和整本笔记本不是一个东西。
const GRID_TEX := preload("res://assets/notebook/20.10.08.png")
const NOTE_TEX := preload("res://assets/notebook/20.13.48.png")

var host: Node
var kind := ""
var score := 0            # 内部分（本局）
var won := false          # 这一局达标了没有
var won_points := 0       # 这一局真的拿到几点外部港湾货币（拿满时是 0）
var over := true
var budget := 0           # 本局还剩几步

var _title_lbl: Label
var _rule_lbl: Label
var _score_lbl: Label
var _wallet_lbl: Label
var _status_lbl: Label
var _btn_row: HBoxContainer
var _lv_btn: Button            # 「第 N / M 关」那一颗（切关之后要跟着改字）

## 多关卡：子类覆盖 level_count() 与 load_level(i)，基类负责按钮/切换。
## 默认只有一关（老游戏不用改）。
var level_index := 0

## 达标线。无限局可以"继续挑战"，继续一次就把线往上抬一档。
var _target := 0
var _win_panel: Control
var _win_title: Label
var _win_sub: Label
var _win_go: Button
var _win_stop: Button
var _win_hint: Label
var _win_confetti: Control

## 联机小游戏（共建港湾里用 mg 消息互通）：对手是谁、有没有等到
var _net_peer := ""
var _net_hello_t := 0.0

const CELEBRATE := preload("res://scripts/ui/celebrate.gd")


## 无限局：贪吃蛇、邮车夜路、切水果这类玩多久都行的。
## 达标之后不直接结束，先停下来问一句"继续挑战还是收手"。
func is_endless() -> bool:
	return false


## 这个小游戏是不是联机玩法（共建港湾里才有人跟你一起玩）
func is_online() -> bool:
	return false


## 是不是"必须共建港湾里有人一起才能开始"（记忆回响就是这样）
func needs_shared() -> bool:
	return false


## ---- 联机小游戏的底座：手柄式 mg 消息（走港湾小聊天的通道，但不出现在聊天记录里）----

func _net_active() -> bool:
	return is_online() and host != null and host.has_method("game_is_shared") \
		and bool(host.game_is_shared())


func _net_self() -> String:
	if host != null and host.has_method("game_me_name"):
		return str(host.game_me_name())
	return "我"


func _net_send(d: Dictionary) -> void:
	if not _net_active():
		return
	d["from"] = _net_self()
	if host.has_method("game_net_send"):
		host.call("game_net_send", d)


## 每帧叫一遍：还没等到对手就每 0.7 秒喊一声"我在"
func _net_handshake_tick(delta: float) -> void:
	if not _net_active() or not _net_peer.is_empty():
		return
	_net_hello_t -= delta
	if _net_hello_t <= 0.0:
		_net_hello_t = 0.7
		_net_send({"t": "hi"})


## 主界面收到一条别人发的 mg 消息，转给正在玩的那一局
func net_deliver(d: Dictionary) -> void:
	var from := str(d.get("from", d.get("_from", "")))
	if from.is_empty() or from == _net_self():
		return
	if _net_peer.is_empty():
		_net_peer = from
		_on_net_peer()
	elif _net_peer != from:
		return
	_on_net_msg(d)


## 等到对手了（子类覆盖）
func _on_net_peer() -> void:
	pass


## 对手发来的消息（子类覆盖）
func _on_net_msg(_d: Dictionary) -> void:
	pass


## 对手名字（界面显示用）
func _peer_name() -> String:
	return _net_peer if not _net_peer.is_empty() else "（等对手…）"


func setup(main_node: Node, kind_id: String) -> void:
	host = main_node
	kind = kind_id


func _ready() -> void:
	custom_minimum_size = Vector2(520, 600)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_build_chrome()
	_new_game()
	grab_focus()


func _build_chrome() -> void:
	_title_lbl = Label.new()
	_title_lbl.text = game_title()
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.position = Vector2(26, 10)
	_title_lbl.size = Vector2(468, 30)
	add_child(_title_lbl)

	_rule_lbl = Label.new()
	_rule_lbl.text = game_rule()
	_rule_lbl.add_theme_font_size_override("font_size", 12)
	_rule_lbl.add_theme_color_override("font_color", INK_SOFT)
	_rule_lbl.position = Vector2(26, 40)
	_rule_lbl.size = Vector2(468, 18)
	_rule_lbl.clip_text = true
	add_child(_rule_lbl)

	_score_lbl = Label.new()
	_score_lbl.add_theme_font_size_override("font_size", 16)
	_score_lbl.add_theme_color_override("font_color", INK)
	_score_lbl.position = Vector2(26, 64)
	_score_lbl.size = Vector2(240, 24)
	add_child(_score_lbl)

	_wallet_lbl = Label.new()
	_wallet_lbl.add_theme_font_size_override("font_size", 13)
	_wallet_lbl.add_theme_color_override("font_color", GOLD)
	_wallet_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wallet_lbl.position = Vector2(214, 66)
	_wallet_lbl.size = Vector2(280, 22)
	add_child(_wallet_lbl)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", INK_SOFT)
	_status_lbl.position = Vector2(26, 496)
	_status_lbl.size = Vector2(468, 26)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status_lbl)

	_btn_row = HBoxContainer.new()
	_btn_row.add_theme_constant_override("separation", 5)
	_btn_row.position = Vector2(26, 522)
	_btn_row.size = Vector2(468, 60)
	_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_btn_row)

	# 底栏这一行要塞进 520 宽的卡片里（内宽 468）。
	# 以前每颗都写死 92 / 104，字号 16，还带着 ◀▶ 两个箭头 ——
	# 多关又带提示的那种（提示 / 上一关 / 第 N 关 / 下一关 / 重来 / 收手 / 关掉）
	# 七颗加起来 600+，整行溢出到卡片外面（用户截图："五个选项超出了小页面"）。
	# 现在：字号 13、间隔 6、宽度不写死（EXPAND_FILL 平分 468，字长的多占一点），
	# 箭头去掉（它自己就吃一格宽），说明改放到 tooltip 里。
	if has_hint():
		var hint := _row_btn("提示", "告诉我下一步该动哪一块")
		hint.pressed.connect(_on_hint)
		_btn_row.add_child(hint)

	# 关卡切换：两颗小按钮 + "第 N/M 关"。只有多关的游戏才显示。
	if level_count() > 1:
		var prev := _row_btn("上一关", "回到前面那一关（这一关重开）")
		prev.pressed.connect(func(): _goto_level(level_index - 1))
		_btn_row.add_child(prev)
		_lv_btn = _row_btn("第%d/%d关" % [level_index + 1, level_count()],
			"现在是第 %d 关，共 %d 关 · 点一下切到下一关"
				% [level_index + 1, level_count()])
		_lv_btn.pressed.connect(func(): _goto_level((level_index + 1) % level_count()))
		_btn_row.add_child(_lv_btn)
		var next := _row_btn("下一关", "去后面那一关（这一关重开）")
		next.pressed.connect(func(): _goto_level(level_index + 1))
		_btn_row.add_child(next)

	var again := _row_btn("重来", "这一局从头开始，分不带走")
	again.pressed.connect(_new_game)
	_btn_row.add_child(again)

	var quit := _row_btn("收手", "结束这一局，把成绩记下来")
	quit.pressed.connect(func():
		_end_game("收手了。本局 %d 分。" % score))
	_btn_row.add_child(quit)

	var close := _row_btn("关掉", "收起小游戏，回到小镇")
	close.pressed.connect(func():
		if not over:
			_end_game("关掉了。本局 %d 分。" % score)
		closed.emit())
	_btn_row.add_child(close)

	# 验收（--mgfit）：底栏这一行必须塞得进卡片内宽 468 —— 最挤的是"多关 + 带提示"
	# 那种七颗按钮的情况。以后谁再动底栏，先把这一条跑一遍。
	if "--mgfit" in OS.get_cmdline_user_args():
		_mgfit_report.call_deferred()


## 底栏的一颗按钮。宽度不再写死：`custom_minimum_size.x = 0` + EXPAND_FILL，
## 由 HBox 把 468 平分开来；便签的九宫格边也收窄一档，
## 22+10 的边加在一颗 60 宽的按钮上，字就没地方站了。
func _row_btn(txt: String, tip: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(0, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note_btn(b, 16)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := b.get_theme_stylebox(st)
		if sb is StyleBoxTexture:
			var t := sb as StyleBoxTexture
			t.texture_margin_left = 18
			t.texture_margin_right = 8
			t.texture_margin_top = 8
			t.texture_margin_bottom = 18
			t.content_margin_left = 4
			t.content_margin_right = 4
			t.content_margin_top = 0
			t.content_margin_bottom = 2
	return b


## --mgfit 的那一行证据：底栏整行最小宽度 vs 卡片内宽 468
func _mgfit_report() -> void:
	if _btn_row == null or not is_instance_valid(_btn_row):
		return
	var w: float = _btn_row.get_combined_minimum_size().x
	var bad: Array = []
	if w > 468.0:
		bad.append("btnrow_over_%d" % int(w))
	if _btn_row.get_child_count() > 7:
		bad.append("btn_count_%d" % _btn_row.get_child_count())
	print("MGFIT game=%s buttons=%d row_min=%.0f limit=468 bad=%s" % [
		kind, _btn_row.get_child_count(), w, str(bad)])


## 选项的底：用户给的那张蓝便签（描边、折角都在图上，不要再画圆角方块）
func _note_style() -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = NOTE_TEX
	# 整张素材是 418×161 的方格纸，蓝便签只占其中 (125..313, 49..118) 一小块。
	# 以前整张贴上去，按钮 44 高时蓝纸只剩中间 16 像素，看着"跟没有一样"。
	# 这里直接裁到便签本体，蓝纸就铺满整颗按钮（用户："蓝色纸条做大一点"）。
	sb.region_rect = Rect2(119, 43, 200, 82)
	sb.texture_margin_left = 22
	sb.texture_margin_right = 10
	sb.texture_margin_top = 10
	sb.texture_margin_bottom = 24
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


## 把一颗按钮改成"写在蓝便签上"的样子（含 hover / pressed / 禁用态）
func _note_btn(b: Button, font_size: int = 16) -> void:
	var sb := _note_style()
	b.add_theme_stylebox_override("normal", sb)
	var hi := sb.duplicate() as StyleBoxTexture
	hi.modulate_color = Color(1.05, 1.05, 1.03)
	var lo := sb.duplicate() as StyleBoxTexture
	lo.modulate_color = Color(0.90, 0.92, 0.93)
	var dis := sb.duplicate() as StyleBoxTexture
	dis.modulate_color = Color(0.70, 0.70, 0.72)
	b.add_theme_stylebox_override("hover", hi)
	b.add_theme_stylebox_override("pressed", lo)
	b.add_theme_stylebox_override("focus", sb)
	b.add_theme_stylebox_override("disabled", dis)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", Color(0.20, 0.17, 0.13))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.44, 0.42))


# --------------------------------------------------------------------------
# 子类要覆盖的
# --------------------------------------------------------------------------

func level_count() -> int:
	return 1


func load_level(_i: int) -> void:
	pass


func _goto_level(i: int) -> void:
	var n := level_count()
	if n <= 1:
		return
	level_index = wrapi(i, 0, n)
	load_level(level_index)
	# 那一颗按钮上写着"第 N/M 关"，切了关它得跟着改 —— 不然按了没反应
	if _lv_btn != null and is_instance_valid(_lv_btn):
		_lv_btn.text = "第%d/%d关" % [level_index + 1, n]
		_lv_btn.tooltip_text = "现在是第 %d 关，共 %d 关 · 点一下切到下一关" \
			% [level_index + 1, n]
	_new_game()

func game_title() -> String:
	return "小游戏"


func game_rule() -> String:
	return ""


## 内部分到多少算赢（五子棋不走这条，直接 `_declare_win()`）
func game_win_score() -> int:
	return 100


## 一局给几步（子类自己定义"一步"是交换 / 落块 / 走格）
func game_budget() -> int:
	return 40


## 这个游戏能不能给"下一步"的提示（能算出唯一最优解的那些才行）
func has_hint() -> bool:
	return false


## 点了「提示」要做什么
func _on_hint() -> void:
	pass


func score_name() -> String:
	return "本局"


func _new_game() -> void:
	score = 0
	won = false
	won_points = 0
	over = false
	budget = game_budget()
	_target = maxi(game_win_score(), 1)
	_refresh_hud()
	_status_lbl.text = "开始吧"


func _refresh_hud() -> void:
	if _score_lbl != null:
		if _target > 0:
			_score_lbl.text = "%s　%d / %d" % [score_name(), score, _target]
		else:
			_score_lbl.text = "%s　%d" % [score_name(), score]
	if _wallet_lbl != null:
		_wallet_lbl.text = "✦ %d　·　今天还能赢 %d 次" % [_wallet(), _wins_left()]


func _wallet() -> int:
	if host == null:
		return 0
	return int(host.game_points())


func _wins_left() -> int:
	if host == null:
		return 0
	return int(host.game_wins_left(kind))


## 内部分加分；够到目标就当场判赢（一局只判一次）
func _add(pts: int) -> void:
	if over or pts <= 0:
		return
	score += pts
	if not won and _target > 0 and score >= _target:
		_declare_win()
	_refresh_hud()


## 判赢：进外部港湾货币。`points_override` 给五子棋这种"直观输赢"的用。
func _declare_win(points_override: int = -1) -> void:
	if won:
		return
	won = true
	won_points = 0
	if host != null:
		won_points = int(host.game_win(kind, 5 if points_override < 0 else points_override))
	if won_points > 0:
		_status_lbl.text = "这一局赢了 · 港湾货币 +%d" % won_points
	else:
		_status_lbl.text = "这一局赢了（%s 今天的分已经拿满了）" % game_title()
	_refresh_hud()
	_show_win_panel()


## 花一步。步数用完这一局就结束。
func _spend(n: int = 1) -> bool:
	if over:
		return false
	budget -= n
	if budget <= 0:
		budget = 0
		_end_game("这一局的 %d 步走完了。" % game_budget())
		return false
	_refresh_hud()
	return true


func _end_game(reason: String, force: bool = false) -> void:
	if over and not force:
		return
	over = true
	var final_score := score
	# 一局结束，内部分就归零 —— 它是"本局的分"，不带到下一局，
	# 也不跟着你走出这张卡。最终成绩写进状态行，免得看不见。
	_status_lbl.text = "%s　本局 %d 分（内部分已归零）" % [reason, final_score]
	if host != null:
		host.game_done(kind, final_score, won)
	score = 0
	budget = 0
	_refresh_hud()


# --------------------------------------------------------------------------
# 赢了这一局：庆祝页 + （无限局）继续 / 收手
#
# 用户要的是一张"成功页面"：撒彩纸、写上这一局多少分、拿到几点港湾货币，
# 然后问一句 —— 接着玩，还是见好就收。继续挑战会把达标线抬高一档，
# 所以它不是"赢了就结束"，而是每过一个档位停一次。
# --------------------------------------------------------------------------

func _build_win_panel() -> void:
	_win_panel = Control.new()
	_win_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_win_panel.visible = false
	_win_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_win_panel)

	var dim := ColorRect.new()
	dim.color = Color(0.22, 0.18, 0.13, 0.42)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_win_panel.add_child(dim)

	var conf := CELEBRATE.new()
	conf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	conf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_panel.add_child(conf)
	_win_confetti = conf

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_panel.add_child(center)

	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.988, 0.945)
	sb.set_corner_radius_all(18)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.84, 0.79, 0.68)
	sb.shadow_color = Color(0.30, 0.24, 0.16, 0.30)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	sb.set_content_margin_all(22)
	card.add_theme_stylebox_override("panel", sb)
	card.clip_contents = true
	center.add_child(card)

	# 成功页也铺同一张方格纸（用户："页面也不是手写风格"）
	var wgrid := TextureRect.new()
	wgrid.texture = GRID_TEX
	wgrid.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wgrid.stretch_mode = TextureRect.STRETCH_TILE
	wgrid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wgrid.modulate = Color(1, 1, 1, 0.85)
	wgrid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(wgrid)

	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(320, 0)
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	var star := Label.new()
	star.text = "★ ★ ★"
	star.add_theme_font_size_override("font_size", 26)
	star.add_theme_color_override("font_color", GOLD)
	star.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(star)

	_win_title = Label.new()
	_win_title.text = "赢了一局！"
	_win_title.add_theme_font_size_override("font_size", 26)
	_win_title.add_theme_color_override("font_color", INK)
	_win_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_win_title)

	_win_sub = Label.new()
	_win_sub.text = ""
	_win_sub.add_theme_font_size_override("font_size", 14)
	_win_sub.add_theme_color_override("font_color", INK_SOFT)
	_win_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_win_sub)

	_win_hint = Label.new()
	_win_hint.text = ""
	_win_hint.add_theme_font_size_override("font_size", 12)
	_win_hint.add_theme_color_override("font_color", Color(0.55, 0.48, 0.38))
	_win_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_win_hint)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	v.add_child(gap)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)

	_win_go = Button.new()
	_win_go.text = "继续挑战"
	_win_go.custom_minimum_size = Vector2(132, 44)
	_note_btn(_win_go, 16)
	# 主按钮：同一张蓝便签，压成偏绿的一档 —— 不抢眼，但和"收手"分得开
	var gsb := _note_style()
	gsb.modulate_color = Color(0.84, 0.93, 0.80)
	_win_go.add_theme_stylebox_override("normal", gsb)
	var ghi := gsb.duplicate() as StyleBoxTexture
	ghi.modulate_color = Color(0.92, 0.99, 0.88)
	var glo := gsb.duplicate() as StyleBoxTexture
	glo.modulate_color = Color(0.74, 0.84, 0.70)
	_win_go.add_theme_stylebox_override("hover", ghi)
	_win_go.add_theme_stylebox_override("pressed", glo)
	_win_go.pressed.connect(func():
		_win_panel.visible = false
		if is_endless():
			# 接着玩：把线抬高一档，下一次够到再停
			over = false
			won = false
			_target += maxi(game_win_score(), 1)
			_refresh_hud()
			_status_lbl.text = "接着来 —— 到 %d 分再停一次" % _target
		else:
			_new_game())
	row.add_child(_win_go)

	_win_stop = Button.new()
	_win_stop.text = "收手"
	_win_stop.custom_minimum_size = Vector2(132, 44)
	_note_btn(_win_stop, 16)
	_win_stop.pressed.connect(func():
		_win_panel.visible = false
		_end_game("收手了。本局 %d 分。" % score, true)
		if not is_endless():
			closed.emit())
	row.add_child(_win_stop)


func _show_win_panel() -> void:
	if _win_panel == null or not is_instance_valid(_win_panel):
		_build_win_panel()
	# 停在成功页上：子类都看 over，画面就冻住了
	over = true
	_win_title.text = "赢了一局！"
	var bits: Array = ["%s %d 分" % [score_name(), score]]
	if won_points > 0:
		bits.append("港湾货币 +%d" % won_points)
	else:
		bits.append("今天的分已经拿满了")
	_win_sub.text = "　·　".join(bits)
	if is_endless():
		_win_go.text = "继续挑战"
		_win_stop.text = "收手"
		_win_hint.text = "接着玩会越攒越多；收手就把这一局记下来。"
	else:
		_win_go.text = "再来一局"
		_win_stop.text = "关上"
		_win_hint.text = "这一局已经记进港湾了。"
	_win_panel.visible = true
	_win_panel.move_to_front()
	Music.fanfare()          # 彩头音：和彩纸一起出来
	if _win_confetti != null and is_instance_valid(_win_confetti):
		_win_confetti.call("restart")


# --------------------------------------------------------------------------
# 画图小工具
# --------------------------------------------------------------------------

func _font() -> Font:
	return get_theme_default_font()


func _text(pos: Vector2, s: String, size: int, col: Color,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(_font(), pos, s, align, width, size, col)


func _round_rect(r: Rect2, col: Color, radius: float = 6.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(radius))
	draw_style_box(sb, r)


## 画板底：一块浅纸色 + 细边
func _board_bg() -> void:
	_round_rect(BOARD, PAPER, 10.0)
	draw_rect(BOARD, LINE, false, 1.0)
