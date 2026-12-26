extends SceneTree

## 一次性小工具：把截图里的一块裁出来放大，方便肉眼看细节。
## godot --headless --path . --script tools/crop_shot.gd -- <in> <out> x0 y0 x1 y1 scale

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 6:
		print("usage: <in> <out> x0 y0 x1 y1 scale")
		quit()
		return
	var img := Image.load_from_file(a[0])
	if img == null:
		print("load fail ", a[0])
		quit()
		return
	var x0 := int(float(a[2]))
	var y0 := int(float(a[3]))
	var x1 := int(float(a[4]))
	var y1 := int(float(a[5]))
	var s := float(a[6])
	var r := img.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))
	r.resize(int((x1 - x0) * s), int((y1 - y0) * s), Image.INTERPOLATE_NEAREST)
	r.save_png(a[1])
	print("ok ", a[1], " ", r.get_width(), "x", r.get_height())
	quit()
