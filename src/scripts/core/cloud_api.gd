# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name CloudApi
extends Node

## 云端小接口（2026-12-22）：
##   · 退出港湾的反馈（POST /feedback）
##   · 手机号云账号：绑定 / 登录（POST /acct/login）、备份（POST /acct/backup）、
##     恢复（GET /acct/restore）
##
## 和 HarborSync 的关系：同步共建城那一大套还在 HarborSync 里；这里只放"偶尔调用一次"
## 的轻接口，省得把那边越写越大。地址 / 口令由调用方 configure 进来（main 里读
## sync_url / sync_token，或内置的云端默认值）。
##
## 用法（必须先在场景树里）：
##     var api := CloudApi.new()
##     add_child(api)
##     api.configure(url, token)
##     var r := await api.post_json("/feedback", {...})
##     api.queue_free()

var base_url := ""
var token := ""
var share_code := ""

## 单次请求超时（秒）—— 反馈 / 登录这种短请求，等太久像卡死
var timeout_sec := 8.0
## 备份包上限（原始字节；base64 后约 1.34 倍，要留在服务器的 MAX_BODY=4MB 之内）
const PACK_MAX_BYTES := 2 * 1024 * 1024
## 单张图片超过这个大小就不塞进备份（多半是头像原图）
const PACK_IMG_MAX := 320 * 1024


func configure(url: String, tok: String = "") -> void:
	var u := url.strip_edges()
	while u.ends_with("/"):
		u = u.substr(0, u.length() - 1)
	share_code = ""
	var qi := u.find("?")
	if qi >= 0:
		var qs := u.substr(qi + 1)
		u = u.substr(0, qi)
		for kv in qs.split("&", false):
			if kv.begins_with("sharecode="):
				share_code = kv.substr("sharecode=".length())
		while u.ends_with("/"):
			u = u.substr(0, u.length() - 1)
	if not u.is_empty() and not u.begins_with("http://") and not u.begins_with("https://"):
		u = "http://" + u
	base_url = u
	token = tok.strip_edges()


func _esc(s: String) -> String:
	return s.uri_encode()


func _full(path: String, extra: Dictionary = {}) -> String:
	var out: String = base_url + path
	var parts: Array = []
	if not token.is_empty():
		parts.append("k=" + _esc(token))
	if not share_code.is_empty():
		parts.append("sharecode=" + _esc(share_code))
	for k in extra.keys():
		parts.append("%s=%s" % [str(k), _esc(str(extra[k]))])
	if not parts.is_empty():
		out += ("&" if out.contains("?") else "?") + "&".join(PackedStringArray(parts))
	return out


func _parse(res: int, code: int, body: PackedByteArray) -> Dictionary:
	var text := body.get_string_from_utf8()
	var data: Dictionary = {}
	if not text.strip_edges().is_empty():
		var p: Variant = JSON.parse_string(text)
		if typeof(p) == TYPE_DICTIONARY:
			data = p as Dictionary
	var net_ok: bool = res == HTTPRequest.RESULT_SUCCESS
	var http_ok: bool = net_ok and code >= 200 and code < 300
	var ok: bool = http_ok and bool(data.get("ok", true))
	var err := ""
	if not ok:
		err = str(data.get("error", ""))
		if err.is_empty():
			err = "网络不通" if not net_ok else ("服务器返回 %d" % code)
	# 常见错误码翻成人话
	if err == "bad_credentials":
		err = "手机号或密码不对"
	elif err == "need_token" or err == "bad_token":
		err = "服务器口令不对（检查「访问口令」）"
	elif err == "empty_feedback":
		err = "反馈是空的"
	elif err == "bad_phone":
		err = "手机号要 11 位数字"
	elif err == "weak_pw":
		err = "密码至少 6 位"
	elif err == "blob_too_large":
		err = "存档太大了，塞不进云端备份"
	return {"ok": ok, "status": code, "res": res, "data": data, "error": err, "text": text}


## 发一次请求，带「瞬时超时」重试。
## 2026-12-22 晚实测：刚开游戏的头几帧里发请求，偶尔会在 1~2 毫秒内就返回
## RESULT_TIMEOUT（res=13，并不是真的等了超时）。真实耗时 < 0.5 秒的「超时」
## 隔 0.35 秒换一个新 HTTPRequest 再试，最多 3 次；真等满超时的就不磨蹭了。
func _send(method: int, path: String, extra: Dictionary, body: String, timeout_override: float) -> Dictionary:
	var use_timeout: float = timeout_override if timeout_override > 0.0 else timeout_sec
	var last: Dictionary = {}
	for i in 3:
		var req := HTTPRequest.new()
		req.timeout = use_timeout
		add_child(req)
		var t0 := Time.get_ticks_msec()
		var err: int
		if method == HTTPClient.METHOD_POST:
			err = req.request(_full(path, extra), PackedStringArray(["Content-Type: application/json"]),
				HTTPClient.METHOD_POST, body)
		else:
			err = req.request(_full(path, extra))
		if err != OK:
			req.queue_free()
			return {"ok": false, "status": 0, "res": -1, "data": {},
				"error": "请求发不出去（%d）" % err, "text": ""}
		var r: Array = await req.request_completed
		req.queue_free()
		last = _parse(int(r[0]), int(r[1]), r[3] as PackedByteArray)
		if bool(last.get("ok", false)):
			return last
		var elapsed := Time.get_ticks_msec() - t0
		if int(r[0]) == HTTPRequest.RESULT_TIMEOUT and elapsed < 500 and i < 2:
			await get_tree().create_timer(0.35).timeout
			continue
		return last
	return last


func post_json(path: String, payload: Dictionary, timeout_override: float = 0.0) -> Dictionary:
	if base_url.is_empty():
		return {"ok": false, "status": 0, "res": -1, "data": {}, "error": "还没设置服务器地址", "text": ""}
	return await _send(HTTPClient.METHOD_POST, path, {}, JSON.stringify(payload), timeout_override)


func get_json(path: String, extra: Dictionary = {}, timeout_override: float = 0.0) -> Dictionary:
	if base_url.is_empty():
		return {"ok": false, "status": 0, "res": -1, "data": {}, "error": "还没设置服务器地址", "text": ""}
	return await _send(HTTPClient.METHOD_GET, path, extra, "", timeout_override)


# --------------------------------------------------------------------------
# 手机号校验（和服务器 acct 接口同一套规矩；本地先拦，省一次网络）
# --------------------------------------------------------------------------
static func phone_ok(phone: String) -> bool:
	var p := phone.strip_edges()
	if p.length() != 11:
		return false
	for ch in p:
		if ch < "0" or ch > "9":
			return false
	return p.begins_with("1")


static func mask_phone(phone: String) -> String:
	var p := phone.strip_edges()
	if p.length() != 11:
		return p
	return p.substr(0, 3) + "****" + p.substr(7)


# --------------------------------------------------------------------------
# 云备份包：把"这个账号的港湾"打成一个 JSON 字符串，并能原样写回去
#
#   · 账号自己的目录 user://accounts/<uid>/（心事、户型、生活、收藏…… + note_images/）
#   · user://shared/list.json（我的共建港湾名单：代号 / 城名 —— 换设备后能直接回城）
#   · 跳过 .prev 备份、单张 > 320KB 的图片；总量超过 2MB 时先丢图片，再丢非核心文件
# --------------------------------------------------------------------------

static func _dir_files(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not fn.begins_with("."):
			var p := dir.path_join(fn)
			if d.current_is_dir():
				_dir_files(p, out)
			else:
				out.append(p)
		fn = d.get_next()
	d.list_dir_end()


## 把当前用户（name）的私人港湾存档打包。返回 {ok, blob, files, bytes, skipped}。
static func pack_account(name: String) -> Dictionary:
	var nm := name.strip_edges()
	if nm.is_empty():
		return {"ok": false, "blob": "", "files": 0, "bytes": 0, "skipped": [], "error": "没有登录"}
	var uid := Account.uid_of(nm)
	var acc_dir := Account.ROOT + "/" + uid
	var all: Array = []
	_dir_files(acc_dir, all)
	# v20：绑定手机号后，共建港湾的数据也跟着云同步 ——
	# 把「这个账号在名单里能进的共建城」的 shared/<id>/ 目录一起打包。
	var shared_list := "user://shared/list.json"
	var shared_dirs: Array = []
	for rec in Account.shared_for(nm):
		if typeof(rec) != TYPE_DICTIONARY:
			continue
		var sid := str((rec as Dictionary).get("id", ""))
		if sid.is_empty() or shared_dirs.has(sid):
			continue
		shared_dirs.append(sid)
	shared_dirs.sort()
	var shared_all: Array = []
	for sid in shared_dirs:
		_dir_files("user://shared/" + str(sid), shared_all)
	shared_all.sort()

	# 优先级（超限时从后往前砍）：
	#   ① 自己私人港湾的非图片文件（心事 / 社区 / 设置）
	#   ② shared/list.json（共建城名单）
	#   ③ 共建城的非图片文件（心事 / 城数据）
	#   ④ 自己私人港湾的图片（头像等）
	#   ⑤ 共建城里的图片
	# plan 里每项 = [路径, 单文件上限(0=不限)]
	var plan: Array = []
	var imgs: Array = []
	var shared_imgs: Array = []
	for p in all:
		var sp := str(p)
		if sp.ends_with(".prev"):
			continue
		var low := sp.to_lower()
		if low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg") or low.ends_with(".webp"):
			imgs.append(sp)
		else:
			plan.append([sp, 0])
	if FileAccess.file_exists(shared_list):
		plan.append([shared_list, 0])
	for p in shared_all:
		var sp2 := str(p)
		if sp2.ends_with(".prev"):
			continue
		var low2 := sp2.to_lower()
		if low2.ends_with(".png") or low2.ends_with(".jpg") or low2.ends_with(".jpeg") or low2.ends_with(".webp"):
			shared_imgs.append(sp2)
		else:
			plan.append([sp2, 0])
	for c in imgs:
		plan.append([str(c), PACK_IMG_MAX])
	for d in shared_imgs:
		plan.append([str(d), PACK_IMG_MAX])

	var files: Dictionary = {}
	var skipped: Array = []
	var total := 0
	for item in plan:
		var sp3 := str(item[0])
		var max_img := int(item[1])
		var f := FileAccess.open(sp3, FileAccess.READ)
		if f == null:
			continue
		var raw: PackedByteArray = f.get_buffer(f.get_length())
		f.close()
		var sz := raw.size()
		if max_img > 0 and sz > max_img:
			skipped.append(sp3.trim_prefix("user://"))
			continue
		if sz > PACK_MAX_BYTES or total + sz > PACK_MAX_BYTES:
			skipped.append(sp3.trim_prefix("user://"))
			continue
		var key := sp3.trim_prefix("user://")
		var low3 := sp3.to_lower()
		if low3.ends_with(".json") or low3.ends_with(".txt"):
			files[key] = {"t": "text", "d": raw.get_string_from_utf8()}
		else:
			files[key] = {"t": "b64", "d": Marshalls.raw_to_base64(raw)}
		total += sz

	var blob: String = JSON.stringify({
		"v": 1,
		"name": nm,
		"at": int(Time.get_unix_time_from_system()),
		"files": files,
		"skipped": skipped,
	})
	return {"ok": true, "blob": blob, "files": files.size(), "bytes": total,
		"skipped": skipped, "error": ""}


## 把 pack_account 打的包写回本机。只认 accounts/ 与 shared/ 两张目录（不许写到别处）。
## 返回 {ok, files, bytes, error}。写之前对已有文件先留一份 .prev。
static func apply_pack(blob: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(blob)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "files": 0, "bytes": 0, "error": "云端备份的格式看不懂"}
	var d: Dictionary = parsed
	var files_v: Variant = d.get("files")
	if typeof(files_v) != TYPE_DICTIONARY:
		return {"ok": false, "files": 0, "bytes": 0, "error": "云端备份里没有文件"}
	var files: Dictionary = files_v
	var n := 0
	var total := 0
	for key_v in files.keys():
		var key := str(key_v)
		if not (key.begins_with("accounts/") or key.begins_with("shared/")):
			continue
		if key.contains("..") or key.contains("\\"):
			continue
		var ent_v: Variant = files[key]
		if typeof(ent_v) != TYPE_DICTIONARY:
			continue
		var ent: Dictionary = ent_v
		var path := "user://" + key
		DirAccess.make_dir_recursive_absolute(Account.fsp(path.get_base_dir()))
		if FileAccess.file_exists(path):
			Account.backup_prev(path)
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return {"ok": false, "files": n, "bytes": total, "error": "写不进去：%s" % key}
		var raw: PackedByteArray
		if str(ent.get("t", "text")) == "b64":
			raw = Marshalls.base64_to_raw(str(ent.get("d", "")))
		else:
			raw = str(ent.get("d", "")).to_utf8_buffer()
		f.store_buffer(raw)
		f.close()
		n += 1
		total += raw.size()
	if n == 0:
		return {"ok": false, "files": 0, "bytes": 0, "error": "云端备份是空的"}
	return {"ok": true, "files": n, "bytes": total, "error": ""}


# --------------------------------------------------------------------------
# 本地待发反馈：网络不通时先攒着，下次有网再发（user://feedback_pending.json）
# --------------------------------------------------------------------------
const PENDING_FILE := "user://feedback_pending.json"


static func _read_pending() -> Array:
	if not FileAccess.file_exists(PENDING_FILE):
		return []
	var f := FileAccess.open(PENDING_FILE, FileAccess.READ)
	if f == null:
		return []
	var v: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return v if typeof(v) == TYPE_ARRAY else []


static func save_pending(items: Array) -> void:
	var f := FileAccess.open(PENDING_FILE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(items))
	f.close()


static func queue_pending(item: Dictionary) -> void:
	var arr := _read_pending()
	arr.append(item)
	# 最多攒 50 条，老的先丢
	while arr.size() > 50:
		arr.pop_front()
	save_pending(arr)


static func pending_items() -> Array:
	return _read_pending()
