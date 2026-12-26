# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name GhibliStyle
extends RefCounted

## 吉卜力取向的材质工厂（刻意不做黑色描边）。
##
## 判断依据：宫崎骏的美术是"手绘水彩 + 赛璐璐上色"，建筑轮廓是靠
## **光影与固有色的明度差**分层，不是靠勾黑线。所以这里：
##   - 漫反射用 toon 分级（两三个色阶的平涂感）
##   - 完全关掉高光（水彩纸不反光）
##   - 窗玻璃用"内发光"而不是镜面反射，模拟屋里透出的灯
##   - 同色材质做缓存，避免每栋房子新建一堆 material

static var _cache := {}
static var _vcolor_mat: StandardMaterial3D
static var _decor_mat: StandardMaterial3D
static var _night := 0.0


static func _base(c: Color, emissive: bool) -> StandardMaterial3D:
	var key := "%s|%s" % [c.to_html(), str(emissive)]
	if _cache.has(key):
		return _cache[key]

	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.metallic = 0.0
	if emissive:
		m.emission_enabled = true
		m.emission = c
		# 夜里新建的发光件也要直接是"亮着的"，否则要等下一次 set_night 才亮
		m.emission_energy_multiplier = lerpf(0.10, 1.75, _night)
	_cache[key] = m
	return m


## 普通色块：墙体、窗框、木构件、石头
static func flat(c: Color) -> StandardMaterial3D:
	return _base(c, false)


## 墙面：比普通件再压低一点高光，让大面积平涂更"纸"
static func wall_material(c: Color) -> StandardMaterial3D:
	return _base(c, false)


## 屋面：稍亮一点，因为屋顶朝天，接光最多
static func roof_material(c: Color) -> StandardMaterial3D:
	return _base(c, false)


static func frame_material(c: Color) -> StandardMaterial3D:
	return _base(c, false)


## 手绘表面材质：墙体与瓦片共用，颜色来自顶点色，叠加水彩噪声
static var _surface_mat: ShaderMaterial

static func surface_material() -> ShaderMaterial:
	if _surface_mat == null:
		var sh: Shader = load("res://shaders/ghibli_surface.gdshader")
		var m := ShaderMaterial.new()
		if sh != null:
			m.shader = sh
		_surface_mat = m
	return _surface_mat


## 顶点色材质：瓦片靠顶点色区分深浅，必须开 vertex_color_use_as_albedo，
## 否则整片屋面会被统一 albedo 冲成一块纯色布。
static func vcolor_material() -> StandardMaterial3D:
	if _vcolor_mat == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color.WHITE
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.roughness = 1.0
		_vcolor_mat = m
	return _vcolor_mat


## 窗玻璃 / 壁灯：暖光内透
static func glow(c: Color) -> StandardMaterial3D:
	return _base(c, true)


## 装饰物专用：双面渲染。
## 手工拼出来的小物件（风车叶片、恐龙尾巴）绕序难免有反的地方，
## 双面渲染让它们至少不会凭空消失；Godot 会自动翻转背面法线。
static func decor_material() -> StandardMaterial3D:
	if _decor_mat == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color.WHITE
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		_decor_mat = m
	return _decor_mat


static func clear_cache() -> void:
	_cache.clear()


# --------------------------------------------------------------------------
# 假光源：加色渐变片
#
# 这个项目里没有一个真实的点光源。原因有两个：
#   1. 整片美术都是自发光平涂，点光源打上去几乎看不出来，只有很硬的明暗交界；
#   2. 一栋房子好几扇窗，二十几栋房子就是上百盏 —— 性能直接崩。
# 所以"光"全靠一块 unshaded + 加色混合的渐变片来假装：
# 路灯脚下的光斑、窗口溢出的光晕、矮人小屋的窗光，用的都是这一套。
# 亮度统一由夜色浓度驱动，白天这些片子的透明度是 0，完全不见。
# --------------------------------------------------------------------------

static var _pool_mat: StandardMaterial3D


static func light_pool_material() -> StandardMaterial3D:
	if _pool_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		# 夜里新建的光斑也要直接是亮的，否则要等下一次 set_night
		m.albedo_color = Color(1, 1, 1, _night * 0.85)
		_pool_mat = m
	return _pool_mat


## 会转的东西（飞艇上的小灯笼）用这个：始终正对镜头的加色光晕。
## 光晕若是一块固定的片，飞艇一转就变成一条线；billboard 让它永远朝着镜头。
static var _bill_mat: StandardMaterial3D


static func billboard_glow_material() -> StandardMaterial3D:
	if _bill_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_color = Color(1, 1, 1, _night * 0.85)
		_bill_mat = m
	return _bill_mat


## 一片由中心向外淡出的椭圆片。
## `plane` = "xz" 平铺在地面（法线 +Y）；"xy" 立着（法线 +Z，用 face_quat 转去贴墙）。
## `hole` = true 时中心是空的、只在中间一圈最亮 —— 贴窗口用这种，
## 否则整扇窗连同窗棂都会被一层加色雾糊平，又变回"一块白板"。
static func glow_patch(rx: float, ry: float, plane: String, tint: Color,
		seg: int = 20, hole: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ground := plane == "xz"
	var nrm := Vector3.UP if ground else Vector3(0, 0, 1)
	var inner := 0.55
	var c_ctr := Color(tint.r, tint.g, tint.b, 0.0 if hole else tint.a)
	var c_mid := Color(tint.r, tint.g, tint.b, tint.a)
	var c_out := Color(tint.r, tint.g, tint.b, 0.0)

	var ctr := Vector3.ZERO
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var p0 := _ring_pt(a0, rx * inner, ry * inner, ground)
		var p1 := _ring_pt(a1, rx * inner, ry * inner, ground)
		_tri(st, ctr, p0, p1, c_ctr, c_mid, c_mid, nrm)

		var q0 := _ring_pt(a0, rx, ry, ground)
		var q1 := _ring_pt(a1, rx, ry, ground)
		_tri(st, p0, q0, q1, c_mid, c_out, c_out, nrm)
		_tri(st, p0, q1, p1, c_mid, c_out, c_mid, nrm)
	return st.commit()


static func _ring_pt(a: float, rx: float, ry: float, ground: bool) -> Vector3:
	if ground:
		return Vector3(cos(a) * rx, 0.0, sin(a) * ry)
	return Vector3(cos(a) * rx, sin(a) * ry, 0.0)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color, nrm: Vector3) -> void:
	var pts := [a, b, c]
	var cols := [ca, cb, cc]
	for i in 3:
		st.set_color(cols[i])
		st.set_normal(nrm)
		st.add_vertex(pts[i])


## 让一块"立在 XY 平面、法线朝 +Z"的片正对某个墙面法线。
## 墙面法线只有 ±X / ±Z 四种，绕 Y 转 90° 的整数倍就够，不会扭。
static func face_quat(nrm: Vector3) -> Quaternion:
	if absf(nrm.z) > 0.5:
		return Quaternion.IDENTITY if nrm.z > 0.0 else Quaternion(Vector3.UP, PI)
	return Quaternion(Vector3.UP, PI * 0.5 * signf(nrm.x))


## 昼夜：把**所有发光的件**（窗玻璃、门灯、路灯灯泡）的发光强度一起拉。
## 材质是按颜色缓存的，所以只要遍历缓存就能一次改完整座镇子 ——
## 不必在夜里重建网格。
static func set_night(n: float) -> void:
	var f := clampf(n, 0.0, 1.0)
	_night = f
	var e := lerpf(0.10, 1.75, f)
	for k in _cache:
		var m = _cache[k]
		if m is StandardMaterial3D and m.emission_enabled:
			m.emission_energy_multiplier = e
	if _pool_mat != null:
		_pool_mat.albedo_color = Color(1, 1, 1, f * 0.85)
	if _bill_mat != null:
		_bill_mat.albedo_color = Color(1, 1, 1, f * 0.85)
