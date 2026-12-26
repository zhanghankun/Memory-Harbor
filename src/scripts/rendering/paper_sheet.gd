# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name PaperSheet
extends RefCounted

## 真正的作文稿纸地面。
##
## 对齐参考稿纸的四个特征：
##   1. 纸面近白、微微偏暖（不是米黄地板），但刻意比纯白暗一档，
##      好让墙面从纸面上"浮"出来（v0.4 压曝光后不再和纸糊成一片）
##   2. 格线细且深（印刷灰），线宽 ≈ 格宽的 1%，远景也不会糊成一团
##   3. 四周有一圈比格线更粗更深的外边框，把"一页纸"框住
##   4. 纸有厚度：下面压着两层错位的纸，读作一叠稿纸的侧边
##
## 所有格线用 SurfaceTool 合成一张网格（一次绘制），线是真实几何体，
## 所以正交远景下不会被 mipmap 抹平。

const PAPER_TOP := Color("f7f4e9")
const PAPER_UNDER := Color("ece8db")
const PAPER_UNDER2 := Color("ded9c9")
const LINE_COLOR := Color("8e8d80")     # 印刷格线：中性灰，带一点点绿
const BORDER_COLOR := Color("6f6e61")   # 外边框：更深更实

const LINE_HALF := 0.0065               # 格线半宽（格宽 1.15 → 约 1.1%）
const BORDER_HALF := 0.013              # 外框半宽
const BORDER_OFF := 0.012               # 外框相对格线区的偏移


static func build(root: Node3D, city: GridCity) -> void:
	var hx: float = city.paper_half_x()
	var hz: float = city.paper_half_z()

	# 纸面
	var plane := PlaneMesh.new()
	plane.size = Vector2(hx * 2.0, hz * 2.0)
	var paper := MeshInstance3D.new()
	paper.name = "Paper"
	paper.mesh = plane
	paper.material_override = paper_material()
	# 纸面是整张平铺的底板，永远不需要投影。它一旦参与阴影贴图，
	# 会和只高 7mm 的路面在阴影图里挤在同一层，路面上就浮出一排排等距 acne 条纹。
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(paper)

	# 格线 + 外框：合成一张网格
	var ink := MeshInstance3D.new()
	ink.name = "GridInk"
	ink.mesh = _ink_mesh(city)
	var im := StandardMaterial3D.new()
	im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	im.albedo_color = Color.WHITE
	im.vertex_color_use_as_albedo = true
	im.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.material_override = im
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ink)

	# 纸张厚度：一叠纸的侧边
	var under := MeshInstance3D.new()
	var b1 := BoxMesh.new()
	b1.size = Vector3(hx * 2.0, 0.22, hz * 2.0)
	under.mesh = b1
	under.position = Vector3(0.012, -0.113, 0.012)
	under.material_override = _flat_mat(PAPER_UNDER)
	# 这块板比纸面还大、紧贴在纸下面当厚度用。它一旦投影，整张纸都落在它的阴影里，
	# 于是比纸高几毫米的路面上会浮出一排排等距的 acne 条纹。
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(under)

	var under2 := MeshInstance3D.new()
	var b2 := BoxMesh.new()
	b2.size = Vector3(hx * 2.0 - 0.06, 0.14, hz * 2.0 - 0.06)
	under2.mesh = b2
	under2.position = Vector3(-0.02, -0.285, -0.02)
	under2.material_override = _flat_mat(PAPER_UNDER2)
	under2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(under2)


static func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	return m


## 纸面材质：程序化纸浆/纤维噪声（shaders/paper.gdshader）
static var _paper_mat: ShaderMaterial


static func paper_material() -> ShaderMaterial:
	if _paper_mat == null:
		var m := ShaderMaterial.new()
		var sh: Shader = load("res://shaders/paper.gdshader")
		if sh != null:
			m.shader = sh
		m.set_shader_parameter("base_color", PAPER_TOP)
		m.set_shader_parameter("time_tint", Color.WHITE)
		_paper_mat = m
	return _paper_mat


## 光色：`tint` 是这一刻纸面要乘上去的颜色（清晨偏粉、正午近白、落日偏橙、
## 夜里偏蓝），`n` 是夜色浓度，管的是"灯亮不亮"那一档。
## 两个分开是有原因的：黄昏的纸是暖橙色的，但那时灯已经该亮起来了。
static func set_light(tint: Color, n: float, level: float = 0.66) -> void:
	if _paper_mat == null:
		return
	_paper_mat.set_shader_parameter("time_tint", tint)
	_paper_mat.set_shader_parameter("night", clampf(n, 0.0, 1.0))
	# 暖光会把纸压暗成"沙地"，这一段靠提高纸本身的亮度补回来：
	# 纸是这张画面的底，它一旦发暗，整座镇子就读成黄昏的沙盘而不是稿纸。
	_paper_mat.set_shader_parameter("level", clampf(level, 0.2, 0.9))


static func set_night(n: float) -> void:
	if _paper_mat != null:
		_paper_mat.set_shader_parameter("night", clampf(n, 0.0, 1.0))


static func _ink_mesh(city: GridCity) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y := 0.0025
	var lx: float = city.grid_half_x()
	var lz: float = city.grid_half_z()
	var cell: float = GridCity.CELL
	var w := LINE_HALF

	# 竖向格线：正好 20 条，最外侧两条压在格线区边界上
	for i in range(-GridCity.HALF_W, GridCity.HALF_W + 2):
		var x: float = (float(i) - 0.5) * cell
		_quad(st, Vector3(x - w, y, -lz), Vector3(x + w, y, -lz),
			Vector3(x + w, y, lz), Vector3(x - w, y, lz), LINE_COLOR)

	# 横向格线
	for j in range(-GridCity.HALF_H, GridCity.HALF_H + 2):
		var z: float = (float(j) - 0.5) * cell
		_quad(st, Vector3(-lx, y, z - w), Vector3(lx, y, z - w),
			Vector3(lx, y, z + w), Vector3(-lx, y, z + w), LINE_COLOR)

	# 外边框：四条更粗更深的线，压在格线区外沿
	var bw := BORDER_HALF
	var ox := lx + BORDER_OFF
	var oz := lz + BORDER_OFF
	_quad(st, Vector3(-ox - bw, y, -oz - bw), Vector3(ox + bw, y, -oz - bw),
		Vector3(ox + bw, y, -oz + bw), Vector3(-ox - bw, y, -oz + bw), BORDER_COLOR)
	_quad(st, Vector3(-ox - bw, y, oz - bw), Vector3(ox + bw, y, oz - bw),
		Vector3(ox + bw, y, oz + bw), Vector3(-ox - bw, y, oz + bw), BORDER_COLOR)
	_quad(st, Vector3(-ox - bw, y, -oz - bw), Vector3(-ox + bw, y, -oz - bw),
		Vector3(-ox + bw, y, oz + bw), Vector3(-ox - bw, y, oz + bw), BORDER_COLOR)
	_quad(st, Vector3(ox - bw, y, -oz - bw), Vector3(ox + bw, y, -oz - bw),
		Vector3(ox + bw, y, oz + bw), Vector3(ox - bw, y, oz + bw), BORDER_COLOR)

	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		col: Color) -> void:
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(a)
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(b)
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(c)
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(a)
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(c)
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(d)


# --------------------------------------------------------------------------
# 房位心情格：这个格子被占用后，在格子内铺一层极淡的心情色
# --------------------------------------------------------------------------

static func plot_tint(parent: Node3D, pos: Vector3, color: Color, r: Rect2) -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(r.size.x + 0.06, r.size.y + 0.06)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = Vector3(r.position.x + r.size.x * 0.5, 0.004, r.position.y + r.size.y * 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, 0.18)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# --------------------------------------------------------------------------
# 格子高亮：鼠标悬停时告诉玩家"这一格可以盖房"
# --------------------------------------------------------------------------

static func hover_frame(parent: Node3D, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = GridCity.CELL * GridCity.FOOT * 0.5
	var y := 0.012
	var w := 0.026
	var c := color
	# 四条边围成的空心方框
	_quad(st, Vector3(-h, y, -h), Vector3(h, y, -h), Vector3(h, y, -h + w), Vector3(-h, y, -h + w), c)
	_quad(st, Vector3(-h, y, h - w), Vector3(h, y, h - w), Vector3(h, y, h), Vector3(-h, y, h), c)
	_quad(st, Vector3(-h, y, -h), Vector3(-h + w, y, -h), Vector3(-h + w, y, h), Vector3(-h, y, h), c)
	_quad(st, Vector3(h - w, y, -h), Vector3(h, y, -h), Vector3(h, y, h), Vector3(h - w, y, h), c)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	parent.add_child(mi)
	return mi
