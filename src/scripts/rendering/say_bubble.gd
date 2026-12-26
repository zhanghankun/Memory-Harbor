# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Node3D

## 一句浮在装饰头顶的大白泡泡 —— 和居民头顶那种是同一个造型。
##
## 为什么不用底栏那行 toast：那行字在屏幕最下面、12 号字、还会被天气染色，
## 站在纸面上根本没人看得到。居民的气泡之所以显眼，是因为它
##   · 是**画面上的一块白色贴纸**（不是界面里的一行字），
##   · 尺寸按世界单位算，凑近看就很大，
##   · 材质 unshaded，天色再暗也不会被染成灰蓝。
##
## 所以这里照抄那套做法：一片正对镜头的椭圆 + 左下角的小尾巴 + 一行文字。

const INK := Color(0.30, 0.26, 0.21)
const PAPER := Color(1.0, 0.992, 0.958)
const RIM := Color(0.80, 0.78, 0.72)

## 一行最多几个字。
## 以前泡宽是按**整句字数**算的，但又卡了一个 1.05 的上限 —— 句子一长
## （"感谢你的供品，咪想拔出石中剑，还想有一条龙。"）文字就直接戳到泡外面去。
## 所以改成先折行、再按最长的那一行定宽：泡永远包得住字。
const PER_LINE := 10

var t := 0.0
var life := 2.4
var dead := false
var _plane: Node3D
var _label: Label3D
var _ox := 0.0
var _oy := 0.0

## 验收用：这一颗泡的半宽 / 半高，以及它量出来的文字宽高
## （headless 也能查 —— 看不到像素，至少要能断言"泡比字大"）。
var dbg_rx := 0.0
var dbg_ry := 0.0
var dbg_tw := 0.0
var dbg_th := 0.0

## 还活着的泡泡。剧情对话是"常驻"的（life < 0），要点一下才收 ——
## 没人点就一直挂在头顶，所以得有个地方能一次全收掉。
static var live: Array = []


## 在 `at`（世界坐标）弹一句话。`parent` 用场景里的装饰根节点。
## `secs <= 0` = 常驻，等玩家点掉（剧情对话用这个）。
static func pop(parent: Node3D, at: Vector3, text: String, secs: float = 2.4) -> Node3D:
	var b: Node3D = load("res://scripts/rendering/say_bubble.gd").new()
	b.position = at
	b.life = secs
	parent.add_child(b)
	b._build(text)
	live.append(b)
	b.tree_exiting.connect(func() -> void: live.erase(b))
	return b


## 把常驻的气泡全收掉。返回"刚才确实收了东西没有"——
## 收掉了就把这次点击吃掉，别让同一根手指又顺手点开别的面板。
static func dismiss_all() -> bool:
	var any := false
	for b in live.duplicate():
		if not is_instance_valid(b):
			continue
		var bb := b as Node3D
		if bb.get("life") != null and float(bb.get("life")) <= 0.0:
			bb.set("dead", true)
			any = true
	return any


func _build(raw: String) -> void:
	# 折行：中文没有空格可断，只能按字数切；切点尽量落在标点后面，
	# 读起来不会在半个词中间断开。
	var lines := _wrap(raw, PER_LINE)
	var text := ""
	var widest := 1
	for ln in lines:
		text += ("\n" if text != "" else "") + str(ln)
		widest = maxi(widest, str(ln).length())
	var rows := lines.size()
	# 尺寸按"默认视距下读得清"倒推：默认相机高 24 个单位、1080 像素 → 45 像素一个单位。
	# 泡宽不再靠"字数 × 猜的字宽"估：以前还夹了一个 1.55 的上限，长句就一路
	# 戳到泡外面（用户："小花园的语言气泡里的字超出了气泡"）。现在直接问字体。
	var glyph := 0.22
	var fs := 64
	var k: float = glyph / float(fs)
	var text_w: float = glyph * 1.04 * float(widest)
	var text_h: float = glyph * 1.42 * float(rows)
	var f: Font = ThemeDB.fallback_font
	if f != null:
		# 真实度量：最长行多宽、这么多行多高（Label3D 的 line_spacing 要另加）
		var ms: Vector2 = f.get_multiline_string_size(text,
			HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		if ms.x > 0.0:
			text_w = ms.x * k
		if ms.y > 0.0:
			text_h = (ms.y + 10.0 * float(maxi(rows - 1, 0))) * k
		# 整块文字是一个矩形（4 行就是 2.2×1.2 的方块），椭圆要**包住四个角**，
		# 只比"半宽 / 半高"大一点点是不够的：矩形角会从椭圆弧的斜边戳出去
		# （用户截图：花园那句"有些故事不在明面上…"左右两行都伸出泡外）。
		# 先按行高定 ry，再按角点恰好落在椭圆内反推 rx。
	var half_w: float = text_w * 0.5
	var half_h: float = text_h * 0.5
	var pad_y: float = maxf(0.24, half_h * 0.55 + 0.08)
	var ry: float = maxf(0.32, half_h + pad_y)
	var fit: float = sqrt(maxf(0.12, 1.0 - (half_h / ry) * (half_h / ry)))
	var rx: float = maxf(0.42, half_w / fit + 0.14)
	dbg_rx = rx
	dbg_ry = ry
	dbg_tw = text_w
	dbg_th = text_h

	_plane = Node3D.new()
	_plane.name = "Bubble"
	add_child(_plane)
	# ---- 让"尖尖"正好落在传进来的那个点上（用户：以尖尖的头为基准）----
	# 尾巴尖的本地坐标是 (-rx*0.22, -ry*1.70)。把整块泡身往右上挪同样多，
	# 尖端就落在这个 Node3D 的原点上 —— 于是 pop(parent, at, ...) 的 at
	# 就是"尖尖所指的那个人"，而不是泡身的中心。
	# 泡身是 billboard 材质，本地 XY 就是屏幕上的左右 / 上下，所以这个偏移
	# 无论镜头怎么转，看起来都还是"泡在人和字的上方、尾巴戳到人身上"。
	var dx: float = rx * 0.22
	var dy: float = ry * 1.70
	# 一圈描边垫在后面，只露出很薄的一线
	_emit_oval(_plane, _mat(RIM), rx * 1.055, ry * 1.075, -0.004, dx, dy)
	_emit_oval(_plane, _mat(PAPER), rx, ry, 0.0, dx, dy)
	_emit_tail(_plane, _mat(RIM), rx, ry, -0.004, 1.055, dx, dy)
	_emit_tail(_plane, _mat(PAPER), rx, ry, 0.0, 1.0, dx, dy)

	var lb := Label3D.new()
	lb.text = text
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# v17：网页版气泡空白 / 乱字符的根因 —— Label3D 不读主题字体，只吃 ThemeDB.fallback_font；
	# 网页没有系统字体兜底，所以这里**显式**把打包进来的中文字体挂上去（拿不到兜底字体就自己 load）
	var bf := _bubble_font()
	if bf != null:
		lb.font = bf
	lb.font_size = 64
	lb.pixel_size = glyph / 64.0
	lb.modulate = INK
	lb.outline_size = 0
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 文字和泡身是两片**各自朝着镜头**的平面：泡身贴纸会转到正对镜头，
	# 文字如果按固定的世界 z 偏移往前推，换个机位就跑到泡身背后去了。
	# 所以文字干脆关掉深度测试 —— 泡泡只在头顶活两秒，压住一点别的也无所谓。
	lb.no_depth_test = true
	lb.render_priority = 2
	lb.shaded = false
	lb.line_spacing = 10.0
	lb.position = Vector3(dx, dy, 0)
	_plane.add_child(lb)
	_label = lb
	_ox = dx
	_oy = dy
	_sync_label_to_bubble()

	# 弹出来：先小后过冲一点，再落定
	var tw := create_tween()
	tw.tween_property(_plane, "scale", Vector3.ONE * 1.0, 0.16) \
		.from(Vector3.ONE * 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 让文字中心永远压在椭圆泡身中心上（12-22 晚：用户截图「换个角度字就露出来」）。
## 泡身是网格 + 广告牌材质，它的偏移 (dx, dy) 写在顶点里，由广告牌矩阵按**屏幕方向**
## 展开（永远朝镜头的右上方挪）；文字是另一个 Label3D 节点，位置只能给世界坐标 ——
## 以前它直接填 (dx, dy, 0)，镜头一换方向，文字就按世界轴挪，跟泡身不同步，
## 于是从泡的一侧滑出去（花园那句「天上划过一颗流星…」最明显）。
## 现在每帧按当前相机的右 / 上方向重算一次文字位置，泡怎么转、字都在泡正中。
## 气泡字体：优先用主界面挂好的兜底字体（ThemeDB.fallback_font = LXGW WenKai + Noto 兜底），
## 主界面还没初始化时自己直接从打包资源里拿一份 —— 网页版没有系统字体，缺字就是一个字都看不见。
static func _bubble_font() -> Font:
	var f: Font = ThemeDB.fallback_font
	if f != null:
		return f
	for p in ["res://assets/fonts/LXGWWenKaiLite-Regular.ttf",
			"res://assets/fonts/NotoSansSC-Regular.woff2"]:
		if ResourceLoader.exists(p):
			var ff: Font = load(p)
			if ff != null:
				return ff
	return null


func _sync_label_to_bubble() -> void:
	if _label == null or not is_instance_valid(_label):
		return
	if _plane == null or not is_instance_valid(_plane) or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	# 泡身网格的偏移经过广告牌后是"屏幕方向的 (dx, dy) × 当前世界缩放"
	var pb: Basis = _plane.global_transform.basis
	var sx: float = pb.x.length()
	var sy: float = pb.y.length()
	var cb: Basis = cam.global_transform.basis
	_label.global_position = _plane.global_position \
		+ cb.x * (_ox * sx) + cb.y * (_oy * sy)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	# 泡身也要压在最前面：树冠、屋檐、雕塑的肩都会正好挡在头顶那句话前面，
	# 文字关了深度测试、泡身没关，于是画面成了"一行字漂在树上"。
	m.no_depth_test = true
	m.render_priority = 1
	return m


## 按字数折行。
## 中文没有空格，只能按字数切；但标点不能落在行首 —— "，还需要一条恐龙"
## 这种行看着就像断了半句。所以断点只在**标点之后**（且已经够长时）才生效，
## 一行里实在没有标点才硬切。最后一行只剩一两个字时并回上一行。
func _wrap(text: String, per: int) -> Array:
	var out: Array = []
	# 原文里已经手写好的换行要保留（对话是一句一行写的）
	for seg in text.split("\n"):
		_wrap_seg(str(seg), per, out)
	# 收尾：最后一行只剩一两个字符（比如一个句号）就并回上一行
	if out.size() >= 2 and str(out[out.size() - 1]).length() <= 2:
		var last: String = out.pop_back()
		out[out.size() - 1] = str(out[out.size() - 1]) + last
	if out.is_empty():
		out.append("")
	return out


func _wrap_seg(text: String, per: int, out: Array) -> void:
	var line := ""
	var i := 0
	while i < text.length():
		var ch := text.substr(i, 1)
		line += ch
		i += 1
		# 省略号是两个字符，不能拆成 "…" 和 "…" 分在两行
		if ch == "…" and i < text.length() and text.substr(i, 1) == "…":
			line += "…"
			i += 1
		if "，。！？；：、…".contains(ch) and line.length() >= per - 3:
			out.append(line)
			line = ""
		elif line.length() >= per:
			out.append(line)
			line = ""
	if line != "":
		out.append(line)


## 椭圆泡身（XY 平面上的一片贴纸）。`ox/oy`：整块泡身在屏幕上挪多少 ——
## 用来把尾巴尖对到原点上（见 _build 里的说明）。
func _emit_oval(parent: Node3D, mat: StandardMaterial3D, rx: float, ry: float,
		z: float, ox: float = 0.0, oy: float = 0.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 28
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var p0 := Vector3(cos(a0) * rx + ox, sin(a0) * ry + oy, z)
		var p1 := Vector3(cos(a1) * rx + ox, sin(a1) * ry + oy, z)
		_tri(st, Vector3(ox, oy, z), p0, p1, mat.albedo_color)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## 左下角的小尾巴：尖端正好落在原点（被说明的那件东西上）
func _emit_tail(parent: Node3D, mat: StandardMaterial3D, rx: float, ry: float,
		z: float, k: float, ox: float = 0.0, oy: float = 0.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-rx * 0.30 * k + ox, -ry * 0.86 * k + oy, z)
	var b := Vector3(rx * 0.06 * k + ox, -ry * 0.86 * k + oy, z)
	var c := Vector3(-rx * 0.22 * k + ox, -ry * 1.70 * k + oy, z)
	_tri(st, a, b, c, mat.albedo_color)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.z < 0.0:
		n = -n
	for p in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


func _process(delta: float) -> void:
	# 换角度（相机转动 / 缩放）后文字要跟着泡身走 —— 常驻气泡也要，所以放在最前面
	_sync_label_to_bubble()
	if dead:
		queue_free()
		return
	# 常驻（剧情）气泡：不计时、不淡出，等玩家点掉
	if life <= 0.0:
		return
	t += delta
	# 最后 0.4 秒淡出 + 缩一点，别硬生生消失
	if t > life - 0.4:
		var k: float = clampf((life - t) / 0.4, 0.0, 1.0)
		if _plane != null:
			_plane.scale = Vector3.ONE * (0.75 + 0.25 * k)
			modulate_alpha(k)
	if t >= life:
		dead = true


func modulate_alpha(a: float) -> void:
	for c in _plane.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.material_override != null:
			var m := mi.material_override as StandardMaterial3D
			m.albedo_color.a = a
			continue
		var lb := c as Label3D
		if lb != null:
			lb.modulate.a = a
