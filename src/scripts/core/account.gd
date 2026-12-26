# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name Account
extends RefCounted

## 港湾的"门"：谁在里面写、以及写在哪一张纸上。
##
## 为什么要有这一层：
##   以前一座城就是这台电脑上的一份 JSON —— 没有"人"，也就没有"别人"。
##   私人港湾 / 共建港湾这两种玩法，第一个岔路口就是"你以谁的身份证进来"。
##
## 三层目录：
##   user://                        没有登录时的老家（老版本的存档都在这儿，原样可读）
##   user://accounts/<id>/          每个账号一套：profile.json / notes.json / note_images/
##   user://shared_city/            共建港湾：几个账号共用这一座城
##
## 密码只存盐 + 迭代哈希，绝不存明文。这是本机存档，不是银行 ——
## 但"明文密码"这件事没有任何理由做。

const ROOT := "user://accounts"
const INDEX := "user://accounts/list.json"
## 自己挑的头像图放这儿（一台设备一份，文件名用账号 uid，不会互相盖掉）
const AVATAR_ROOT := "user://avatars"
## 共建港湾：一座城一个目录，成员名单写在一张总表里。
## 以前只有一个 user://shared_city/，等于"这台电脑上所有人都挤在同一座城" ——
## 既没法两个人各建一座，也没法只跟某一个人共用。
const SHARED_ROOT := "user://shared"
const SHARED_INDEX := "user://shared/list.json"
## 老版本的唯一一座共建城。第一次加载名单时搬进 SHARED_ROOT/legacy。
const LEGACY_SHARED := "user://shared_city"
## 迭代次数：GDScript 里 3000 轮大约几十毫秒，够挡住"顺手翻一眼存档"，
## 又不会让人每次登录都等一秒。
const ROUNDS := 3000


## web 上 globalize_path() 不可靠 —— 桌面 / 安卓一律走它（行为一个字都不变），
## 浏览器里原样交回 user:// 路径，由 DirAccess 自己按前缀落到 IndexedDB 挂载点。
##
## 为什么要有这个分支：user:// 在 web 上是 Emscripten 的 /userfs（IndexedDB），
## 拿"宿主机绝对路径"那套去 make_dir_recursive_absolute 是没有意义的 ——
## 这是"注册账号 / 读笔记直接失败"的分水岭，所以宁可多走一层。
static func fsp(p: String) -> String:
	if OS.has_feature("web"):
		return p
	return ProjectSettings.globalize_path(p)

## 当前登录的人（空 = 没登录，走老家的存档）
static var current := ""
## "private" 私人港湾 / "shared" 共建港湾 / "" 没登录
static var mode := ""
## 当前进的是哪一座共建城（mode == "shared" 时才有意义）
static var shared_id := ""
static var shared_name := ""
static var shared_members: Array = []
## 这座城的**港湾代号**（服务器分配的 6 位，例如 K7QM3X）。
## 老版本建的那些城没有代号 —— 那就是空串，界面据此退回"没有代号"的样子。
## 代号只含 A-Z 与 2-9（没有 0/1/I/O，手抄不会认错），所以拿它拼目录名是安全的。
static var shared_code := ""
## "换港湾"：重载场景之后先把码头那一页摊开，不用重新输密码
static var reopen_ahead := false
## 重载后摊开码头的哪一页（-1 = 按模式推断：共建城回「共建港湾」页，私人城回「选港湾」页）。
## 用户：点顶栏「共建港湾 · 名字」那张蓝纸条，应该直接进「共建港湾」页（连服务器 / 进港），
## 而不是落在「私人港湾 / 共建港湾 / 个人」那一页再点一次。
static var reopen_page := -1
static var _shared_ready := false

static var _users := {}
static var _loaded := false


static func is_logged_in() -> bool:
	return not current.is_empty()


## 当前这一次场景的存档槽（_ready 开头定下来，整场不变）。
##
## 为什么不能每次存盘都临时看 mode：切港湾 / 退出港湾时先改 mode 再
## reload_current_scene，这中间还挂着的同步回调（pull/push 回来）会调 _save()，
## 那时候 data_dir() 已经指向私人港湾 —— 共建城里的心事就被写进私人存档，
## 把玩家自己的东西盖掉了（12-17 存档串库事故）。
## 所以：**这一场读的哪个槽，这一场就只准写哪个槽**。
static var session_dir := ""


## 场景启动时钉住本场存档槽
static func begin_session() -> void:
	session_dir = data_dir()


## 存档写入用的目录（一律走它，不直接用 data_dir()）
static func store_dir() -> String:
	if not session_dir.is_empty():
		return session_dir
	return data_dir()


## 覆盖写之前先留一份 .prev（上一版）。读写错了还能从它救回来。
static func backup_prev(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	DirAccess.copy_absolute(fsp(path), fsp(path + ".prev"))


## 存档放在哪：共建港湾所有人同一份，私人港湾一人一份，没登录就用老家
static func data_dir() -> String:
	if mode == "shared":
		# 共建模式但 id 还没记住时也绝不能落到账号目录（会把私人存档当成共建城写）
		if not shared_id.is_empty():
			return SHARED_ROOT + "/" + shared_id + "/"
		return SHARED_ROOT + "/_unknown/"
	if current.is_empty():
		return "user://"
	return ROOT + "/" + uid_of(current) + "/"


## 账号目录名：名字可能带空格、中文、斜杠 —— 一律哈希成稳定短串，
## 目录名就永远是安全的 ASCII。真正的名字存在账号表里。
static func uid_of(name: String) -> String:
	var n := name.strip_edges()
	return "u" + n.sha256_text().substr(0, 12)


static func _ensure_index() -> void:
	if _loaded:
		return
	_loaded = true
	_users = {}
	if not FileAccess.file_exists(INDEX):
		return
	var f := FileAccess.open(INDEX, FileAccess.READ)
	if f == null:
		return
	var raw := f.get_as_text()
	f.close()
	var d: Variant = JSON.parse_string(raw)
	if typeof(d) != TYPE_DICTIONARY:
		return
	var us: Variant = d.get("users", {})
	if typeof(us) == TYPE_DICTIONARY:
		_users = us


static func _save_index() -> void:
	DirAccess.make_dir_recursive_absolute(fsp(ROOT))
	var f := FileAccess.open(INDEX, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": 1, "users": _users}, "  "))
	f.close()


static func exists(name: String) -> bool:
	_ensure_index()
	return _users.has(name.strip_edges())


## 某个账号的基本信息（只有 made / rounds 这类非敏感字段；哈希与盐不外传）
static func profile_of(name: String) -> Dictionary:
	_ensure_index()
	var n := name.strip_edges()
	if not _users.has(n):
		return {}
	var rec: Dictionary = _users[n]
	return {"made": int(rec.get("made", 0))}


static func known_names() -> Array:
	_ensure_index()
	var out: Array = []
	for k in _users:
		out.append(str(k))
	out.sort()
	return out


# --------------------------------------------------------------------------
# 头像
#
# 只有两种形状，都写在 list.json 的 users[name]["avatar"] 里：
#   {"kind": "icon",  "icon": "star", "color": "#f0d9a8"}   一枚线描图标 + 一块柔和底色
#   {"kind": "image", "file": "<uid>.png"}                  自己挑的一张图（存 user://avatars/）
#
# 为什么不单开一个 avatar.json：头像和"这个名字有没有开过号"是同一件事。
# 分成两个文件就要处理"账号还在、头像丢了"以及"账号换了、头像还挂着"这两截半状态，
# 而它本来只是账号记录上的一个字段。
# --------------------------------------------------------------------------

## 某人的头像。没设过 / 名字不在名单里 → 空字典（调用方据此"不画头像"）
static func avatar_of(name: String) -> Dictionary:
	_ensure_index()
	var n := name.strip_edges()
	if n.is_empty() or not _users.has(n):
		return {}
	var rec: Dictionary = _users[n]
	var a: Variant = rec.get("avatar", {})
	if typeof(a) != TYPE_DICTIONARY:
		return {}
	var kind := str((a as Dictionary).get("kind", ""))
	if kind == "icon":
		var ic := str((a as Dictionary).get("icon", "")).strip_edges()
		if ic.is_empty():
			return {}
		return {"kind": "icon", "icon": ic,
			"color": _safe_color(str((a as Dictionary).get("color", "")))}
	if kind == "image":
		var f := _safe_file(str((a as Dictionary).get("file", "")))
		if f.is_empty():
			return {}
		return {"kind": "image", "file": f}
	return {}


## 存头像。传空字典 = 清掉（回到"没有头像"，身份牌上就不画那枚小圆）。
## 只认上面两种形状：写坏的数据一律拒绝，免得读到一半的存档把界面画崩。
static func set_avatar(name: String, dict: Dictionary) -> bool:
	var n := name.strip_edges()
	if n.is_empty():
		return false
	_ensure_index()
	if not _users.has(n):
		return false
	if not dict.is_empty():
		var kind := str(dict.get("kind", ""))
		if kind == "icon":
			if str(dict.get("icon", "")).strip_edges().is_empty():
				return false
		elif kind == "image":
			if _safe_file(str(dict.get("file", ""))).is_empty():
				return false
		else:
			return false
	var rec: Dictionary = _users[n]
	if dict.is_empty():
		rec.erase("avatar")
	else:
		rec["avatar"] = dict.duplicate(true)
	_users[n] = rec
	_save_index()
	return true


## 头像图的完整路径（file 只是文件名，不许带目录 —— 见 _safe_file）
static func avatar_path(file: String) -> String:
	return AVATAR_ROOT.path_join(file)


static func avatar_dir() -> String:
	return AVATAR_ROOT


## 文件名只许是"名字 + 后缀"：带斜杠或 .. 的一律不认（这条路径会真的去读盘）
static func _safe_file(f: String) -> String:
	var s := f.strip_edges()
	if s.is_empty() or s.contains("/") or s.contains("\\") or s.contains(".."):
		return ""
	return s


## 颜色只收 #rrggbb / #rrggbbaa，别的写坏了一律回落到默认的米黄
static func _safe_color(h: String) -> String:
	var s := h.strip_edges()
	if s.begins_with("#"):
		s = s.substr(1)
	if s.length() != 6 and s.length() != 8:
		return "#f0d9a8"
	for i in s.length():
		if "0123456789abcdefABCDEF".find(s[i]) < 0:
			return "#f0d9a8"
	return "#" + s


## 盐 + 迭代 SHA-256。不用明文、不用固定盐 —— 两个人密码一样，哈希也不一样。
static func hash_password(pw: String, salt: String, rounds: int = ROUNDS) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((salt + "|" + pw).to_utf8_buffer())
	var digest: PackedByteArray = ctx.finish()
	for i in maxi(1, rounds - 1):
		ctx = HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(digest)
		ctx.update(salt.to_utf8_buffer())
		ctx.update(pw.to_utf8_buffer())
		digest = ctx.finish()
	return digest.hex_encode()


static func _random_salt() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	return bytes.hex_encode()


## 第一次用这个名字 = 注册；已经在了 = 登录。返回 {ok, msg, created}
static func enter(name: String, pw: String, wanted_mode: String) -> Dictionary:
	var n := name.strip_edges()
	if n.is_empty():
		return {"ok": false, "msg": "先起个名字吧"}
	if n.length() > 16:
		return {"ok": false, "msg": "名字短一点，16 个字以内"}
	if pw.length() < 4:
		return {"ok": false, "msg": "密码至少 4 位"}
	if wanted_mode != "private" and wanted_mode != "shared":
		return {"ok": false, "msg": "先选一个港湾"}

	_ensure_index()
	var created := false
	if _users.has(n):
		var rec: Dictionary = _users[n]
		var h := hash_password(pw, str(rec.get("salt", "")),
			int(rec.get("rounds", ROUNDS)))
		if h != str(rec.get("hash", "")):
			return {"ok": false, "msg": "这个名字的密码不对"}
	else:
		_users[n] = {
			"salt": _random_salt(),
			"rounds": ROUNDS,
			"made": int(Time.get_unix_time_from_system()),
		}
		_users[n]["hash"] = hash_password(pw, str(_users[n]["salt"]),
			int(_users[n]["rounds"]))
		_save_index()
		DirAccess.make_dir_recursive_absolute(
			fsp(ROOT + "/" + uid_of(n)))
		_migrate_legacy(uid_of(n))
		created = true

	current = n
	mode = wanted_mode
	_remember(n)
	DirAccess.make_dir_recursive_absolute(
		fsp(data_dir()))
	return {"ok": true, "msg": "" if not created else "给你开了一个新账号", "created": created}


## 第一次开账号时，把老存档（这台电脑上还没分账号时写的）搬进来。
## 不搬的话，老玩家一登录就看见一片空纸 —— 那不是"新账号"，是"东西丢了"。
static func _migrate_legacy(uid: String) -> void:
	var dst := ROOT + "/" + uid + "/"
	DirAccess.make_dir_recursive_absolute(fsp(dst))
	var moved := false
	for fn in ["memory_harbor_profile.json", "memory_harbor_notes.json"]:
		if FileAccess.file_exists(dst + fn) or not FileAccess.file_exists("user://" + fn):
			continue
		DirAccess.copy_absolute(fsp("user://" + fn),
			fsp(dst + fn))
		moved = true
	# 配图目录整份拷过去（一张心事配一张图，不搬的话图会变成空白）
	if DirAccess.dir_exists_absolute(fsp("user://note_images")):
		_copy_dir("user://note_images", dst + "note_images")
	# 老存档挪过去之后，原来的文件改名留一个备份，别让两个账号读到同一份
	if moved:
		for fn in ["memory_harbor_profile.json", "memory_harbor_notes.json"]:
			if FileAccess.file_exists("user://" + fn):
				DirAccess.rename_absolute(fsp("user://" + fn),
					fsp("user://" + fn + ".moved"))


static func _copy_dir(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(fsp(dst))
	var d := DirAccess.open(src)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if not d.current_is_dir():
			DirAccess.copy_absolute(fsp(src.path_join(name)),
				fsp(dst.path_join(name)))
		name = d.get_next()
	d.list_dir_end()


## 回码头（换账号 / 换港湾都要重新加载整个场景）
static func leave() -> void:
	current = ""
	mode = ""
	shared_id = ""
	shared_name = ""
	shared_members = []
	shared_code = ""


## 本机换人（码头「个人」页 →「管理用户」里点「切换」用，12-22 晚）：
## 不用再输密码 —— 只认这台设备账号表里已经有的名字。
## 和 enter() 的区别就在这里：登录页（认人那一页）仍然必须名字 + 密码；
## 管理用户是"这台设备上已经开过的账号"之间的快捷切换。
## 换完 mode 先落在私人港湾（和登录后的默认一样），场景重载后按新用户的存档读。
static func switch_to(name: String) -> bool:
	var n := name.strip_edges()
	if n.is_empty():
		return false
	_ensure_index()
	if not _users.has(n):
		return false
	current = n
	mode = "private"
	shared_id = ""
	shared_name = ""
	shared_members = []
	shared_code = ""
	_remember(n)
	DirAccess.make_dir_recursive_absolute(fsp(data_dir()))
	return true


# --------------------------------------------------------------------------
# 共建港湾的名单
#
# list.json 里每条形如：
#   {"id": "s1a2b3c4d5e6", "name": "张翰堃和小B的港湾",
#    "members": ["张翰堃", "小B"], "by": "张翰堃", "made": 1760000000}
# id 由"城名 + 成员"哈希出来 —— 同样的几个人、同样的名字，不会建出两座。
# --------------------------------------------------------------------------

static func _read_shared() -> Array:
	var out: Array = []
	if not FileAccess.file_exists(SHARED_INDEX):
		return out
	var f := FileAccess.open(SHARED_INDEX, FileAccess.READ)
	if f == null:
		return out
	var raw := f.get_as_text()
	f.close()
	var d: Variant = JSON.parse_string(raw)
	if typeof(d) != TYPE_DICTIONARY:
		return out
	var arr: Variant = d.get("cities", [])
	if typeof(arr) != TYPE_ARRAY:
		return out
	for it in arr:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		if str(it.get("id", "")).is_empty():
			continue
		var ms: Array = []
		for m in it.get("members", []):
			var nm := str(m).strip_edges()
			if not nm.is_empty():
				ms.append(nm)
		if ms.is_empty():
			continue
		out.append({
			"id": str(it.get("id", "")),
			"name": str(it.get("name", "共建城")),
			# 代号：服务器给的那 6 位。老记录没有这个字段 → 空串（照旧能进）
			"code": str(it.get("code", "")).strip_edges().to_upper(),
			"members": ms,
			"by": str(it.get("by", "")),
			# 发起人（服务器 /join 报回来的那个名字）—— 只有发起人删得掉整座港湾。
			# 老记录没有这个键 → 空串（界面据此把两颗按钮都露出来，服务器说了算）
			"owner": str(it.get("owner", "")),
			"made": int(it.get("made", 0)),
		})
	return out


static func _write_shared(list: Array) -> void:
	DirAccess.make_dir_recursive_absolute(
		fsp(SHARED_ROOT))
	var f := FileAccess.open(SHARED_INDEX, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": 1, "cities": list}, "  "))
	f.close()


## 老存档迁移：user://shared_city/ 搬到 user://shared/legacy/，并登记进名单。
## 老版本没有成员名单 —— "共建"就是这台电脑上所有账号共用，所以先按"所有已知账号"
## 填一份，之后谁都能在列表里找到它。
static func _migrate_shared() -> void:
	if _shared_ready:
		return
	_shared_ready = true
	DirAccess.make_dir_recursive_absolute(
		fsp(SHARED_ROOT))
	if not DirAccess.dir_exists_absolute(fsp(LEGACY_SHARED)):
		return
	var dst := SHARED_ROOT + "/legacy"
	if not DirAccess.dir_exists_absolute(fsp(dst)):
		DirAccess.rename_absolute(fsp(LEGACY_SHARED),
			fsp(dst))
	if not DirAccess.dir_exists_absolute(fsp(dst)):
		return                       # 搬不动就别硬来：宁可当作没有，也别删东西
	var list := _read_shared()
	for it in list:
		if str(it.get("id", "")) == "legacy":
			return
	var ms := known_names()
	if ms.is_empty():
		ms = ["记忆港湾"]
	list.append({"id": "legacy", "name": "老共建城", "members": ms,
		"by": "", "made": int(Time.get_unix_time_from_system())})
	_write_shared(list)


## 我能进的共建城（成员名单里有我）
static func my_shared() -> Array:
	_migrate_shared()
	var out: Array = []
	for it in _read_shared():
		var ms: Array = it.get("members", [])
		if ms.has(current):
			out.append(it)
	return out


## 建一座新的共建城。partners 是"和谁一起"的名字（可以还没注册）。
static func create_shared(title: String, partners: Array) -> Dictionary:
	if current.is_empty():
		return {"ok": false, "msg": "先登录"}
	var mem: Array = [current]
	for p in partners:
		var nm := str(p).strip_edges()
		if nm.is_empty() or nm == current:
			continue
		if not mem.has(nm):
			mem.append(nm)
	if mem.size() < 2:
		return {"ok": false, "msg": "至少要再填一个人 —— 共建港湾是两个人以上共用的"}
	if mem.size() > 6:
		return {"ok": false, "msg": "一座城最多六个人"}
	var nm2 := title.strip_edges()
	if nm2.is_empty():
		nm2 = "%s的共建城" % current
	var id := "s" + (nm2 + "|" + ",".join(PackedStringArray(mem))).sha256_text().substr(0, 10)
	_migrate_shared()
	var list := _read_shared()
	for it in list:
		var ms: Array = it.get("members", [])
		if ms.size() == mem.size():
			var same := true
			for m in mem:
				if not ms.has(m):
					same = false
					break
			if same:
				return {"ok": true, "id": str(it.get("id", "")),
					"msg": "你们已经有一座了，直接进去就好"}
	list.append({"id": id, "name": nm2, "members": mem, "by": current,
		"made": int(Time.get_unix_time_from_system())})
	_write_shared(list)
	DirAccess.make_dir_recursive_absolute(
		fsp(SHARED_ROOT + "/" + id))
	return {"ok": true, "id": id, "msg": ""}


## 进某座共建城。名单里没有我 → 不让进（只认名单，不认目录存在）
static func use_shared(id: String) -> bool:
	_migrate_shared()
	for it in _read_shared():
		if str(it.get("id", "")) != id:
			continue
		var ms: Array = it.get("members", [])
		if not ms.has(current):
			return false
		mode = "shared"
		shared_id = id
		shared_name = str(it.get("name", "共建城"))
		shared_members = ms.duplicate()
		shared_code = str(it.get("code", "")).strip_edges().to_upper()
		DirAccess.make_dir_recursive_absolute(
			fsp(data_dir()))
		return true
	return false


## 凭**港湾代号**进一座城（用户："进入港湾就是输入那个港湾的代号"）。
##
## 和 create_shared 的分工：create_shared 是"名单里点谁"的老路子，
## 这里认的是服务器发的那 6 位代号 —— 谁有代号谁能进，名单是进来之后长出来的。
## 记录 id 用 "h" + 小写代号：
##   · 它同时是 user://shared/<id>/ 的目录名，代号只含 A-Z2-9，所以路径永远安全；
##   · 同一个人凭同一个代号进来两次，拿到的永远是同一条记录、同一个目录。
## members 传服务端给的名单：**非空就以服务器为准**（有人退出了，这边也要少掉他），
## 空则保留本地原有名单；再并上"我"，上限 12 人。
## owner = 发起人（服务器报的；空串表示不知道 / 老记录）。
static func join_shared(code: String, title: String, members: Array,
		owner: String = "") -> Dictionary:
	if current.is_empty():
		return {"ok": false, "msg": "先登录"}
	var c := code.strip_edges().to_upper()
	if c.is_empty():
		return {"ok": false, "msg": "代号是空的"}
	var id := "h" + c.to_lower()
	var nm := title.strip_edges()
	if nm.is_empty():
		nm = "%s的港湾" % current
	_migrate_shared()
	var list := _read_shared()
	var at := -1
	for i in list.size():
		if str(list[i].get("id", "")) == id:
			at = i
			break
	var mem: Array = []
	var from_server: Array = []
	for m in members:
		if typeof(m) == TYPE_DICTIONARY:
			continue
		var who := str(m).strip_edges()
		if who.is_empty() or from_server.has(who):
			continue
		from_server.append(who)
	if not from_server.is_empty():
		for who in from_server:
			mem.append(who)
	elif at >= 0:
		for m in list[at].get("members", []):
			var old := str(m).strip_edges()
			if not old.is_empty() and not mem.has(old):
				mem.append(old)
	if not mem.has(current):
		mem.append(current)
	while mem.size() > 12:
		mem.pop_back()
	var own := owner.strip_edges()
	if own.is_empty() and at >= 0:
		own = str(list[at].get("owner", ""))
	# v18：owner 空 = 还不知道谁是发起人（成员凭代号自己进来、服务器没报 by）。
	# 以前这里兜底成 current —— 成员在本地被写成发起人，_is_shared_city_owner / 改旧笔记
	# 权限全跟着错。现在不猜：留空串，等 /harbor 或 /join 报回 by 再由调用方补上；
	# 老记录（没有 owner 字段）仍由 _is_shared_city_owner 按 by 兜底。
	if at >= 0:
		list[at]["code"] = c
		list[at]["members"] = mem
		list[at]["owner"] = own
		# 城名以服务器上的为准（发起的人改了名，别人进来也要看见新的）；
		# 服务器没给名字就保留原来的
		if not title.strip_edges().is_empty():
			list[at]["name"] = nm
	else:
		list.append({"id": id, "code": c, "name": nm, "members": mem,
			"by": current, "owner": own, "made": int(Time.get_unix_time_from_system())})
	_write_shared(list)
	DirAccess.make_dir_recursive_absolute(
		fsp(SHARED_ROOT + "/" + id))
	return {"ok": true, "id": id, "msg": ""}


## 这台设备记着的全部共建城（不分是谁；给"还没登录时查更新"用）
static func all_shared() -> Array:
	_migrate_shared()
	return _read_shared()


## 某个人能进的共建城（按成员名单筛；不看当前登录态）
static func shared_for(who: String) -> Array:
	_migrate_shared()
	var out: Array = []
	var nm := who.strip_edges()
	if nm.is_empty():
		return out
	for it in _read_shared():
		if (it.get("members", []) as Array).has(nm):
			out.append(it)
	return out


## 从本机名单里划掉一座共建城（退出 / 被删掉之后调）。
## 只动名单，不删 user://shared/<id>/ 目录 —— 里面可能还有自己写过的字，
## 留在硬盘上不会碍事，删了就真没了。
static func forget_shared(id: String) -> bool:
	if id.is_empty():
		return false
	_migrate_shared()
	var list := _read_shared()
	var out: Array = []
	var hit := false
	for it in list:
		if str(it.get("id", "")) == id:
			hit = true
			continue
		out.append(it)
	if hit:
		_write_shared(out)
	return hit


static func use_private() -> void:
	mode = "private"
	shared_id = ""
	shared_name = ""
	shared_members = []
	shared_code = ""


## 上一次进港的人。码头会把名字填好 —— 密码还是得自己敲，
## 但"每次都要重新想自己叫什么"这件事本来就不该发生。
const LAST := "user://accounts/last.txt"


static func last_name() -> String:
	if not FileAccess.file_exists(LAST):
		return ""
	var f := FileAccess.open(LAST, FileAccess.READ)
	if f == null:
		return ""
	var n := f.get_as_text().strip_edges()
	f.close()
	return n


static func _remember(name: String) -> void:
	DirAccess.make_dir_recursive_absolute(
		fsp(ROOT))
	var f := FileAccess.open(LAST, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(name.strip_edges())
	f.close()


# --------------------------------------------------------------------------
# 本机用户管理（用户："如果该用户不再记笔记，能不能撤销该用户，防止占用设备
# 存储空间？在个人界面那里多加一个「管理用户」吧"）
#
# 一台设备上每个账号一套目录（user://accounts/<uid>/），头像是一张 PNG；
# 共建城另存 user://shared/<id>/。撤销一个人 = 把这台设备上属于 TA 的
# 账号存档、头像删掉，并从账号表和共建城成员名单里除名，空间立刻还回来。
# 共建城里的心事属于那座港湾 —— 只要还有别的成员就留在原地不删。
# --------------------------------------------------------------------------

## 某个账号在这台设备上的存档占用：几条心事、几张配图、一共多少字节
static func storage_of(name: String) -> Dictionary:
	var n := name.strip_edges()
	if n.is_empty():
		return {"notes": 0, "imgs": 0, "bytes": 0, "dir": ""}
	var dir := ROOT + "/" + uid_of(n) + "/"
	var notes := 0
	var np := dir + "memory_harbor_notes.json"
	if FileAccess.file_exists(fsp(np)):
		var f := FileAccess.open(np, FileAccess.READ)
		if f != null:
			var raw := f.get_as_text()
			f.close()
			var d: Variant = JSON.parse_string(raw)
			if typeof(d) == TYPE_DICTIONARY \
					and typeof((d as Dictionary).get("notes", [])) == TYPE_ARRAY:
				notes = ((d as Dictionary)["notes"] as Array).size()
	var bytes := _dir_size(dir)
	var imgs := 0
	var idir := dir + "note_images"
	if DirAccess.dir_exists_absolute(fsp(idir)):
		imgs = _count_files(idir)
	# 头像图（user://avatars/<uid>.png）也是 TA 占的
	var av := avatar_of(n)
	if not av.is_empty() and str(av.get("kind", "")) == "image":
		bytes += _file_size(avatar_path(str(av.get("file", ""))))
	return {"notes": notes, "imgs": imgs, "bytes": bytes, "dir": dir}


## 这台设备上所有账号 + 占用的总览（给「管理用户」那一页用）
static func device_usage() -> Dictionary:
	_ensure_index()
	var users: Array = []
	var total := 0
	for n in known_names():
		var st := storage_of(str(n))
		total += int(st.get("bytes", 0))
		users.append({"name": str(n), "notes": int(st.get("notes", 0)),
			"imgs": int(st.get("imgs", 0)), "bytes": int(st.get("bytes", 0))})
	return {"users": users, "count": users.size(), "bytes": total}


## 撤销一个用户：删掉 TA 的账号目录与头像、从账号表与共建城名单里除名。
## 返回 {ok, msg, freed, cities, was_current}；失败时不动任何文件。
static func remove_account(name: String) -> Dictionary:
	var n := name.strip_edges()
	if n.is_empty():
		return {"ok": false, "msg": "名字是空的"}
	_ensure_index()
	if not _users.has(n):
		return {"ok": false, "msg": "这台设备上没有这个用户"}
	var st := storage_of(n)
	var av := avatar_of(n)
	var freed := int(st.get("bytes", 0))
	# 1) 共建城名单里划掉 TA：还有别人的城保留（发起人换给第一个剩下的人），
	#    只剩 TA 一个人的城连同目录一起删掉
	_migrate_shared()
	var list := _read_shared()
	var kept: Array = []
	var dropped := 0
	for it in list:
		var old: Array = it.get("members", [])
		if not old.has(n):
			kept.append(it)
			continue
		var ms: Array = []
		for m in old:
			var nm := str(m).strip_edges()
			if not nm.is_empty() and nm != n and not ms.has(nm):
				ms.append(nm)
		if ms.is_empty():
			_remove_tree(SHARED_ROOT + "/" + str(it.get("id", "")))
			dropped += 1
			continue
		if str(it.get("owner", "")) == n or str(it.get("owner", "")).is_empty():
			it["owner"] = str(ms[0])
		it["members"] = ms
		kept.append(it)
	_write_shared(kept)
	# 2) 删账号目录（notes / note_images / profile / .prev 全在里面）
	_remove_tree(ROOT + "/" + uid_of(n) + "/")
	# 3) 删头像图
	if not av.is_empty() and str(av.get("kind", "")) == "image":
		var p := avatar_path(str(av.get("file", "")))
		if FileAccess.file_exists(fsp(p)):
			DirAccess.remove_absolute(fsp(p))
			freed += _file_size(p)
	# 4) 从账号表除名；「上一次是谁」也一起改掉
	_users.erase(n)
	_save_index()
	if last_name() == n:
		var rest := known_names()
		var lf := FileAccess.open(LAST, FileAccess.WRITE)
		if lf != null:
			lf.store_string(str(rest[0]) if rest.size() > 0 else "")
			lf.close()
	# 5) 正登录着 TA → 退出
	var was_current := current == n
	if was_current:
		leave()
	return {"ok": true, "freed": freed, "cities": dropped,
		"was_current": was_current, "msg": "已撤销「%s」" % n}


static func _dir_size(path: String) -> int:
	if not DirAccess.dir_exists_absolute(fsp(path)):
		return 0
	var total := 0
	var d := DirAccess.open(fsp(path))
	if d == null:
		return 0
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var p := path.path_join(fn)
			if d.current_is_dir():
				total += _dir_size(p)
			else:
				total += _file_size(p)
		fn = d.get_next()
	d.list_dir_end()
	return total


static func _file_size(path: String) -> int:
	if not FileAccess.file_exists(fsp(path)):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


static func _count_files(path: String) -> int:
	var c := 0
	var d := DirAccess.open(fsp(path))
	if d == null:
		return 0
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if fn != "." and fn != ".." and not d.current_is_dir():
			c += 1
		fn = d.get_next()
	d.list_dir_end()
	return c


static func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(fsp(path)):
		return
	var d := DirAccess.open(fsp(path))
	if d != null:
		d.list_dir_begin()
		var fn := d.get_next()
		while fn != "":
			if fn != "." and fn != "..":
				var p := path.path_join(fn)
				if d.current_is_dir():
					_remove_tree(p)
				else:
					DirAccess.remove_absolute(fsp(p))
			fn = d.get_next()
		d.list_dir_end()
	DirAccess.remove_absolute(fsp(path))
