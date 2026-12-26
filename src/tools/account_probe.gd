extends SceneTree

## 账号系统的冒烟测试：注册 / 登录 / 错密码 / 目录隔离 / 哈希不落明文

const ACC := preload("res://scripts/core/account.gd")

func _init() -> void:
	var nm := "测试甲"
	var pw := "harbor1234"
	# 清一遍上次的残留
	ACC.leave()
	ACC._ensure_index()
	ACC._users.erase(nm)
	ACC._save_index()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(
		"user://accounts/" + ACC.uid_of(nm) + "/memory_harbor_profile.json"))

	var r1: Dictionary = ACC.enter(nm, pw, "private")
	print("ACC register ok=%s created=%s dir=%s" % [str(r1["ok"]),
		str(r1.get("created", false)), ACC.data_dir()])

	ACC.leave()
	var bad: Dictionary = ACC.enter(nm, "wrongpw", "private")
	print("ACC wrongpw ok=%s msg=%s" % [str(bad["ok"]), str(bad["msg"])])

	ACC.leave()
	var r2: Dictionary = ACC.enter(nm, pw, "shared")
	print("ACC login ok=%s created=%s mode=%s dir=%s" % [str(r2["ok"]),
		str(r2.get("created", true)), ACC.mode, ACC.data_dir()])

	ACC._ensure_index()
	var rec: Dictionary = ACC._users[nm]
	print("ACC hash salt=%d hashlen=%d rounds=%d plain_in_file=%s" % [
		str(rec["salt"]).length(), str(rec["hash"]).length(), int(rec["rounds"]),
		str(FileAccess.get_file_as_string(ACC.INDEX).contains(pw))])

	var t0 := Time.get_ticks_msec()
	ACC.hash_password(pw, "deadbeef")
	print("ACC hash_ms=%d" % (Time.get_ticks_msec() - t0))

	# 两个名字必须落在不同目录
	ACC.leave()
	ACC.enter("另一个人", "pw1234", "private")
	print("ACC dirs differ=%s (%s)" % [
		str(ACC.data_dir() != "user://accounts/" + ACC.uid_of(nm) + "/"),
		ACC.data_dir()])

	# 清理：测试账号不留在玩家的账号表里
	for who in [nm, "另一个人"]:
		ACC._users.erase(who)
		var d := "user://accounts/" + ACC.uid_of(who)
		for fn in ["memory_harbor_profile.json", "memory_harbor_notes.json"]:
			if FileAccess.file_exists(d + "/" + fn):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(d + "/" + fn))
	ACC._save_index()
	print("ACC cleaned")
	quit()
