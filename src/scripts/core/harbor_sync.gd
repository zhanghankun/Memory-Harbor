# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name HarborSync
extends Node

## 局域网共建客户端（把 server/harbor_server.py 那座城接进游戏）。
##
## 只做一件事：把 HTTP 收发包起来，变成"发一个请求，等一个信号"。
## 不碰存档、不碰 UI、不碰 main.gd —— 谁用它，谁决定拿到的东西怎么落地。
##
## 为什么不用 await 直接连：HTTPRequest 同时只能跑一个请求，而"进来先 join、
## 再 pull、手里有东西就 push"往往连着来。这里排一个队列，一个一个发，
## 不会出现"两个请求撞在同一个 HTTPRequest 上"的乱账。
##
## 共建页的两条路：
##   新建一座 → create_harbor("一起住的城")  → created(code, harbor_name)
##   进入港湾 → harbor_info("K7QM3X")        → harbor_found(info) → join(code, nick)
## 二维码给谁看都是同一张图：qr_url(code) 拼出 <服务器>/qr?code=K7QM3X&size=300，
## 交给 HTTPRequest 下载成 Image 就能显示（不在本脚本里做，UI 自己决定怎么画）。
##
## 港湾代号：6 位大写，字符集 23456789ABCDEFGHJKLMNPQRSTUVWXYZ（没有 0/1/I/O）。
## 服务端只认严格大写，所以这里用 normalize_code() 帮用户把
## "k7qm-3x"、"k7qm3x" 之类先收拾干净。
##
## main 里怎么用（三行）：
##     var sync := HarborSync.new(); add_child(sync)
##     sync.configure("http://192.168.1.23:8000")
##     sync.note_arrived.connect(func(n): _on_remote_note(n))
## 再接上 create_harbor / harbor_info / join / pull / push，接线就齐了。
##
## 服务的接口清单见 server/README.md。这里只认 JSON、字段名小写。

## 进了城：since = 这座城当前的序号水位，members = 城里都有谁
signal joined(since: int, members: Array)
## 新建成功：code = 服务端发的 6 位代号，harbor_name = 城名（空名字时服务端会补默认名）
signal created(code: String, harbor_name: String)
## 查到一座城：info 是服务端原样返回的字段
##（code / name / members / notes / cells / created / last）
signal harbor_found(info: Dictionary)
## v15：共建港湾搜索引擎 —— 按港湾名称 / 成员昵称 / 代号搜出来的城（只带概况）
signal search_arrived(harbors: Array, query: String)
signal search_failed(msg: String)
## v15：登录使用应用上报成功（服务器回「现在一共有多少座私人港湾」）
signal visit_done(private_total: int)
## v20：年报里的「3D 城」分享 —— 服务器存好快照后回一个好友能打开旋转观赏的链接
signal showcase_done(id: String, url: String)
signal showcase_failed(msg: String)
## 拉到一条别人的心事（每条各发一次，省得调用方再拆数组）
signal note_arrived(note: Dictionary)
## v10 全量对账：一次 pull(0, true) 回来的整份快照（notes + cells 一起交出来）。
## 收到它的那次 pull 不再逐条发 note_arrived —— 调用方必须**整份对账**，
## 把本地旧的坐标/幽灵副本一次性纠正，避免一边一条地合并在搬家互换时互相卡死。
signal snapshot_arrived(notes: Array, cells: Array)
## 拉到一批格子归属（谁在哪一格盖了房子）
signal cells_arrived(cells: Array)
## 一次 pull 收完：since 是新水位，note_count / cell_count 是这次的条数
signal pulled(since: int, note_count: int, cell_count: int)
## 一次 push 收完：accepted 是收下的条数，conflicts 是"格子被别人占了"的清单，
## skipped 是服务端按作者保护忽略的条数（别人的笔记 / 冒名新建 —— 调用方不要重试、不要挪房子）
signal pushed(accepted: int, conflicts: Array, skipped: int)
## 城里的人都谁、此刻谁在线（每次 pull / join 都会报一次）
## 在线 = 服务器 45 秒内见过这个人（客户端 4 秒 pull 一次，pull 就带昵称报到）
signal presence(members: Array, online: Array)
## 「有没有别人写的新心事」的答复（GET /updates）：code / name / owner / unread / seq / by / ts
signal updates_info(info: Dictionary)
## 退出港湾成功：info = {code, members, owner, deleted}
signal left(info: Dictionary)
## 删掉港湾成功：info = {code, deleted}
signal deleted(info: Dictionary)
## 探服务器（GET /health）成功：info = {ok, server_time, cities, notes, version}
## 还没进任何港湾（不知道代号）时用它确认"服务器通了、上面有几座城"
signal pong(info: Dictionary)
## 服务器上的港湾货币（全城共用一份，随 pull 回来）
signal points_arrived(points: int)
## 城里成员的头像（v7：名字 → {kind, icon/color 或 data}），随 pull / join 回来
signal avatars_arrived(avatars: Dictionary)
## 收到一条聊天 / 礼物消息（随 pull 的 chat 数组一起回来）
signal chat_arrived(msg: Dictionary)
## 自己发的聊天 / 礼物发出去了
signal chat_sent(msg: Dictionary)
## v12：拉到整城的点赞 / 留言（随每次 pull 下发，全量替换本地表）。
## likes: [{note, by, ts}]；comments: [{id, note, by, text, ts}]
signal social_arrived(likes: Array, comments: Array)
## 点赞 / 取消赞成功（服务端最新计数）
signal like_sent(note: String, liked: bool, count: int)
## 留言发送成功
signal comment_sent(comment: Dictionary)
## 收到别人送来的装饰礼物（/pull 下发的未领取礼物）
signal gift_arrived(gifts: Array)
## 送出装饰成功
signal gift_sent(to_name: String, decor: String, ok: bool)
## v13：整城的表情回应（随 pull 下发，全量替换）：[{note, emoji, count, mine}]
signal reactions_arrived(reactions: Array)
## 表情回应成功：最新回应数
signal reaction_sent(note: String, emoji: String, reacted: bool, count: int)
## 留言里 @ 了我（未确认的）：[{id, note, from, text, ts}]
signal mentions_arrived(mentions: Array)
## 群成员头衔（随 pull 下发）：{名字: [头衔...]}
signal titles_arrived(titles: Dictionary)
## 城市周报明信片（GET /weekly）
signal weekly_info(info: Dictionary)
## 取周报失败（不动同步状态行）
signal weekly_failed(msg: String)
## 连不上 / 服务器说不行 / 返回看不懂 —— 都走这里，不会把游戏搞崩
signal sync_failed(msg: String)

## 服务器地址（configure 之后才非空）
var base_url := ""
## 当前这座城的 id（main 里用 Account.shared_id）
var city := ""
## 当前这个人（昵称；没有密码体系，只是一个名字）
var nick := ""
## 最近一次失败的原因；成功一次就清空
var last_error := ""
## 访问口令：服务器开了保护（--token / token.txt）才要。空 = 不带口令（局域网旧用法）。
var token := ""
## 云托管分享链接里的 sharecode（https://xxx.host/?sharecode=ABC）：网关要求每个请求都带，
## 所以从地址里拆出来，之后每个请求自动拼上。
var share_code := ""

var _since := 0
var _http: HTTPRequest = null
var _queue: Array = []
var _current: Dictionary = {}
var _busy := false
## v20：这一条是什么时候发出去的（看门狗用：手机切后台 / 切网时请求可能永远等不到回音）
var _busy_since_ms := 0

const TOKEN_FILE := "user://sync_token.txt"
## 云端共建服务器的默认访问口令（2026-12-22 起内置，和 DEFAULT_CLOUD_URL 配套）：
## 本机没单独存过口令时用它，新装的玩家不用填口令就能连上云端。
## 自建 / 局域网服务器有自己的口令：在「访问口令」那格改了就会存到 sync_token.txt 覆盖它。
const DEFAULT_CLOUD_TOKEN := CloudEndpoint.CLOUD_TOKEN


func _ready() -> void:
	set_process(false)      # 不需要逐帧跑
	token = load_token()


## 本机记住的访问口令（和 sync_url.txt 一样，换机器要重填）；没存过 → 内置的云端口令
static func load_token() -> String:
	if not FileAccess.file_exists(TOKEN_FILE):
		return DEFAULT_CLOUD_TOKEN
	var f := FileAccess.open(TOKEN_FILE, FileAccess.READ)
	if f == null:
		return DEFAULT_CLOUD_TOKEN
	var s := f.get_as_text().strip_edges()
	f.close()
	return s if not s.is_empty() else DEFAULT_CLOUD_TOKEN


## 从一条地址里取 sharecode（云托管分享链接 ?sharecode=ABC）。没有返回空串。
static func share_code_of(url: String) -> String:
	var q := url.find("?")
	if q < 0:
		return ""
	for kv in url.substr(q + 1).split("&", false):
		if kv.begins_with("sharecode="):
			return kv.substr("sharecode=".length())
	return ""


## 官方云托管服务器的主机名：这个地址永远用内置口令。
const DEFAULT_CLOUD_HOST := CloudEndpoint.CLOUD_HOST


static func is_builtin_cloud_url(url: String) -> bool:
	return url.strip_edges().to_lower().contains(DEFAULT_CLOUD_HOST)


## 这条地址该配哪个口令：官方云端永远用内置口令 —— 本机 sync_token.txt 里遗留的旧口令
## （以前连过自建 / 局域网服务器、或旧版本写进去的）不作数，否则会一直 401「访问口令不对」；
## 只有自建 / 局域网地址才用本机存的那个。
static func token_for_url(url: String) -> String:
	if is_builtin_cloud_url(url):
		return DEFAULT_CLOUD_TOKEN
	return load_token()


## 写本机口令：内置口令不落盘（顺手把遗留的旧口令文件清掉）；空串 = 删掉。
static func save_token(t: String) -> void:
	var s := t.strip_edges()
	if s.is_empty() or s == DEFAULT_CLOUD_TOKEN:
		var real := ProjectSettings.globalize_path(TOKEN_FILE)
		if FileAccess.file_exists(TOKEN_FILE) or FileAccess.file_exists(real):
			DirAccess.remove_absolute(real)
		return
	var f := FileAccess.open(TOKEN_FILE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(s)
	f.close()


func set_token(t: String) -> void:
	save_token(t)
	token = t.strip_edges()


## 给请求路径带上口令（?k= 或 &k=）和云托管分享码（sharecode=）。都没有就原样返回。
func _with_token(path: String) -> String:
	var out := path
	if not token.is_empty():
		out += ("&" if out.contains("?") else "?") + "k=" + _esc(token)
	if not share_code.is_empty():
		out += ("&" if out.contains("?") else "?") + "sharecode=" + _esc(share_code)
	return out


# ---------------------------------------------------------------------------
# 配置 / 查询
# ---------------------------------------------------------------------------

## 设置服务器地址。允许只写 "192.168.1.23:8000" —— 会自动补 http://
## 顺带从 user://sync_token.txt 重读访问口令（main 里改了输入框就调 save_token）。
func configure(url: String) -> void:
	var u := url.strip_edges()
	while u.ends_with("/"):
		u = u.substr(0, u.length() - 1)
	# 云托管分享链接形如 https://xxx.host/?sharecode=ABC：把 sharecode 拆出来单独记
	share_code = ""
	var qi := u.find("?")
	if qi >= 0:
		var q := u.substr(qi + 1)
		u = u.substr(0, qi)
		for kv in q.split("&", false):
			if kv.begins_with("sharecode="):
				share_code = kv.substr("sharecode=".length())
		while u.ends_with("/"):
			u = u.substr(0, u.length() - 1)
	if not u.is_empty() and not u.begins_with("http://") and not u.begins_with("https://"):
		u = "http://" + u
	base_url = u
	# 官方云端忽略了本机遗留的旧口令，直接用内置的；自建 / 局域网才读本机存的
	token = token_for_url(url)


## 客户端记住的序号水位：下次 pull 带它，只拿新的
func since_value() -> int:
	return _since


## 手动把水位挪一下（比如从本地存档里恢复上次的进度）
func set_since(value: int) -> void:
	_since = maxi(0, value)


## 还有几个请求在排队（含正在发的那个）
func pending() -> int:
	return _queue.size() + (1 if _busy else 0)


## 代号归一化：去空格/连字符/下划线、转大写。
## 用户在输入框里随手打的 "k7qm-3x" → "K7QM3X"；服务器只认这一种写法。
static func normalize_code(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	s = s.replace("-", "").replace(" ", "").replace("_", "").replace("\t", "")
	return s


## 二维码地址（给 HTTPRequest 下载成图，UI 自己决定画多大）。
## 空地址 / 空代号返回空串，调用方据此跳过。
func qr_url(code: String) -> String:
	var c := normalize_code(code)
	if base_url.is_empty() or c.is_empty():
		return ""
	return base_url.trim_suffix("/") + _with_token("/qr?code=%s&size=300" % c)


# ---------------------------------------------------------------------------
# 共建页的两条路：新建一座 / 进入港湾
# ---------------------------------------------------------------------------

## 新建一座港湾。成功 → created(code, harbor_name)；失败 → sync_failed
## 服务端负责发代号（6 位大写）和建城，并把当前 nick 记成第一个成员。
## 拿到 code 之后本脚本会自动把它设成 city，接着 pull / push 就行。
func create_harbor(harbor_name: String) -> void:
	var nm := harbor_name.strip_edges()
	_enqueue(HTTPClient.METHOD_POST, "/create", {"name": nm, "nick": nick}, "create")


## 查一座城。成功 → harbor_found(info)；不存在 → sync_failed("服务器上没有这座城…")
## 用途：进港湾前先确认代号打对了，顺便显示城里几个人、多少条心事。
func harbor_info(code: String) -> void:
	var c := normalize_code(code)
	if c.is_empty():
		_fail("先填港湾代号（6 位大写字母/数字）")
		return
	_enqueue(HTTPClient.METHOD_GET, "/harbor?code=" + _esc(c), null, "harbor", c)


## v15：共建港湾搜索引擎。按港湾名称 / 成员昵称 / 代号找城。
## 成功 → search_arrived(harbors, query)；失败 → search_failed(msg)。不触发重连（只是查一下）。
func search_harbors(text: String) -> void:
	var qq := text.strip_edges()
	if qq.is_empty():
		search_arrived.emit([], "")
		return
	_enqueue(HTTPClient.METHOD_GET, "/search?q=" + _esc(qq), null, "search", "", {"q": qq})


## v15：登录使用应用上报 —— 只要登录使用过应用，就算一位用户 / 一座私人港湾。
## 成功 → visit_done(总数)；失败静默（不影响游戏）。
func visit(who: String, notes_count: int = 0, platform: String = "", version: String = "") -> void:
	var nm := who.strip_edges()
	if nm.is_empty():
		return
	_enqueue(HTTPClient.METHOD_POST, "/visit",
		{"name": nm, "platform": q_safe(platform), "version": q_safe(version),
		 "notes": maxi(0, notes_count)},
		"visit")


## v20：把年报里的 3D 城快照传到服务器，换一个好友能打开、拖动旋转观赏的链接。
## payload = {name, city, year, notes:[{x,z,m,p}]}。成功 → showcase_done(id, url)；
## 失败 → showcase_failed(msg)。不触发重连（只是分享一下）。
func publish_showcase(payload: Dictionary) -> void:
	_enqueue(HTTPClient.METHOD_POST, "/showcase", payload, "showcase")


## 只留 ASCII 可见字符、截短 —— 平台名 / 版本号这类小字段用
static func q_safe(v: String) -> String:
	var out := ""
	for ch in v.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) < 127:
			out += ch
		if out.length() >= 24:
			break
	return out


# ---------------------------------------------------------------------------
# 进城 / 同步
# ---------------------------------------------------------------------------

## 进城。成功 → joined(since, members)；失败 → sync_failed
## 代号必须已经存在（城只能由 create_harbor 开）。
func join(city_id: String, name: String) -> void:
	city = normalize_code(city_id)
	nick = name.strip_edges()
	if city.is_empty() or nick.is_empty():
		_fail("进城要先有港湾代号和昵称")
		return
	_enqueue(HTTPClient.METHOD_POST, "/join", {"city": city, "name": nick}, "join", city)


## 问服务器：这座城里有没有别人写的新心事（我还没拉过的）。
## 成功 → updates_info(info)；城被删了 → sync_failed("服务器上没有这座城（代号 XXX）")
func check_updates(code: String, name: String) -> void:
	var c := normalize_code(code)
	if c.is_empty():
		_fail("先填港湾代号（6 位大写字母/数字）")
		return
	var path := "/updates?city=" + _esc(c)
	var who := name.strip_edges()
	if not who.is_empty():
		path += "&name=" + _esc(who)
	_enqueue(HTTPClient.METHOD_GET, path, null, "updates", c)


## 退出这座港湾（把自己从成员里拿掉）。成功 → left(info)；城没了 → sync_failed
func leave_harbor(code: String, name: String) -> void:
	var c := normalize_code(code)
	_enqueue(HTTPClient.METHOD_POST, "/leave",
		{"city": c, "name": name.strip_edges()}, "leave", c)


## 删掉整座港湾（只有发起人能删，服务器会拒绝并回 not_owner）。
func delete_harbor(code: String, name: String) -> void:
	var c := normalize_code(code)
	_enqueue(HTTPClient.METHOD_POST, "/delete",
		{"city": c, "name": name.strip_edges()}, "delete", c)


## 拉增量。since 省略（-1）就用自己记住的水位。
##
## 顺便当心跳：把昵称带上去，服务器据此算"此刻谁在线"（见 presence 信号）。
## 共建港湾里每 4 秒调一次，两个人的操作就能互相看见。
## full = true 时（配合 since = 0）服务端回整份快照，这里不逐条发 note_arrived，
## 而是发一次 snapshot_arrived(notes, cells) 让调用方做原子对账（v10）。
func pull(since: int = -1, full: bool = false) -> void:
	if city.is_empty():
		_fail("还没进城（先 join）")
		return
	var from := _since if since < 0 else maxi(0, since)
	var path := "/pull?city=%s&since=%d" % [_esc(city), from]
	if not nick.is_empty():
		path += "&name=" + _esc(nick)
	# v10：since=0 服务端回的就是整份（含墓碑），这里也按整份快照交出去（snapshot_arrived）
	_enqueue(HTTPClient.METHOD_GET, path, null, "pull", "", {"full": full or from <= 0})


## 推自己写的东西。notes 是心事数组，cells 是格子归属数组。
## 同 id 的笔记会被服务端按"最新 ts 胜"覆盖，所以重推一次不会变成两条。
func push(notes: Array, cells: Array = []) -> void:
	if city.is_empty():
		_fail("还没进城（先 join）")
		return
	var out_notes: Array = []
	for n in notes:
		if typeof(n) == TYPE_DICTIONARY:
			out_notes.append(_prepare_note(n))
	var out_cells: Array = []
	for c in cells:
		if typeof(c) == TYPE_DICTIONARY:
			out_cells.append({
				"gx": int(c.get("gx", 0)),
				"gz": int(c.get("gz", 0)),
				"page": maxi(0, int(c.get("page", 0))),
				"by": str(c.get("by", nick)),
				"deleted": bool(c.get("deleted", false)),
			})
	_enqueue(HTTPClient.METHOD_POST, "/push",
		{"city": city, "name": nick, "notes": out_notes, "cells": out_cells}, "push")


## 探一下服务在不在（不进城也能用）。成功 → pong(info)；失败 → sync_failed
func ping() -> void:
	_enqueue(HTTPClient.METHOD_GET, "/health", null, "ping")


## v12：给一条心事点赞 / 取消赞。on = true 点、false 取消、null = 切换。
func toggle_like(note_id: String, on: Variant = null) -> void:
	if city.is_empty():
		_fail("还没进城（先 join）")
		return
	var body := {"city": city, "name": nick, "note": note_id}
	if on != null:
		body["on"] = bool(on)
	_enqueue(HTTPClient.METHOD_POST, "/like", body, "like", note_id)


## v12：给一条心事留言（≤300 字）。
func send_comment(note_id: String, text: String) -> void:
	if city.is_empty():
		_fail("还没进城（先 join）")
		return
	var t := text.strip_edges()
	if t.is_empty():
		return
	_enqueue(HTTPClient.METHOD_POST, "/comment",
		{"city": city, "name": nick, "note": note_id, "text": t}, "comment", note_id)


## v13：给一条心事点表情回应 / 取消（on = true/false/null 切换）。
func toggle_reaction(note_id: String, emoji: String, on: Variant = null) -> void:
	if city.is_empty():
		_fail("还没进城（先 join）")
		return
	var body := {"city": city, "name": nick, "note": note_id, "emoji": emoji}
	if on != null:
		body["on"] = bool(on)
	_enqueue(HTTPClient.METHOD_POST, "/react", body, "react", note_id, {"emoji": emoji})


## v13：被 @ 之后确认看到了（服务器不再重复下发 / 计入未读）。
func ack_mentions(ids: Array) -> void:
	if city.is_empty() or nick.is_empty() or ids.is_empty():
		return
	_enqueue(HTTPClient.METHOD_POST, "/mention_ack",
		{"city": city, "name": nick, "ids": ids}, "mention_ack")


## v13：取一座城的周报明信片（默认当前城；不在城里也能看名单里的城）。
func fetch_weekly(city_code: String = "") -> void:
	var c := city_code.strip_edges() if not city_code.is_empty() else city
	if c.is_empty():
		_fail("还没进城（先 join）")
		return
	_enqueue(HTTPClient.METHOD_GET, "/weekly?city=%s&name=%s" % [_esc(c), _esc(nick)],
		null, "weekly")


## v12：把一件已兑换的装饰送给城里的某位好友。
func send_decor_gift(to_name: String, decor_id: String) -> void:
	if city.is_empty() or nick.is_empty():
		_fail("还没进城（先 join）")
		return
	_enqueue(HTTPClient.METHOD_POST, "/gift",
		{"city": city, "from": nick, "to": to_name, "decor": decor_id}, "gift", decor_id)


## v12：告诉服务器这些礼物已经收到（之后 pull 不再重复下发）。
func claim_gifts(ids: Array) -> void:
	if city.is_empty() or nick.is_empty() or ids.is_empty():
		return
	_enqueue(HTTPClient.METHOD_POST, "/gift_claim",
		{"city": city, "name": nick, "ids": ids}, "gift_claim")


## 在共建港湾里发一条消息 / 礼物。kind = "chat"（普通聊天）/ "gift"（礼物盒）/
## "flower"（花束）；to_name 是收礼人（礼物类必填）。成功 → chat_sent(msg)
func send_chat(text: String, kind: String = "chat", to_name: String = "") -> void:
	if city.is_empty():
		_fail("还没进城（先 join）")
		return
	_enqueue(HTTPClient.METHOD_POST, "/chat",
		{"city": city, "name": nick, "text": text, "kind": kind, "to": to_name}, "chat")


## 把自己的港湾货币推上服务器（共建港湾里全城共用一份，v6）。积分变了就调用。
func send_points(points: int) -> void:
	if city.is_empty():
		return
	_enqueue(HTTPClient.METHOD_POST, "/points",
		{"city": city, "name": nick, "points": maxi(0, points)}, "points")


## 把自己的头像推到服务器（v7）：avatar 为空字典 = 清掉头像。
## 图片版头像要先在调用方压成 64px 缩略图 base64（见 main.gd 的 _avatar_wire）。
func send_avatar(avatar: Dictionary) -> void:
	if city.is_empty() or nick.is_empty():
		return
	_enqueue(HTTPClient.METHOD_POST, "/avatar",
		{"name": nick, "avatar": avatar}, "avatar")


## 一条心事在服务端的稳定 id：同一台设备上重推不会变成两条。
## 规则和服务端一致（by|gx|gz|page|ts|text 的 sha256 前 16 位），两边算出来是同一个。
static func note_id_for(note: Dictionary) -> String:
	var by := str(note.get("by", ""))
	var gx := int(note.get("gx", 0))
	var gz := int(note.get("gz", 0))
	var page := maxi(0, int(note.get("page", 0)))
	var ts := int(note.get("ts", 0))
	var text := str(note.get("text", ""))
	var seed := "%s|%d|%d|%d|%d|%s" % [by, gx, gz, page, ts, text]
	return "n" + seed.sha256_text().substr(0, 16)


# ---------------------------------------------------------------------------
# 内部：把一条心事补齐成服务端能收的样子
# ---------------------------------------------------------------------------
func _prepare_note(n: Dictionary) -> Dictionary:
	var out := {
		"text": str(n.get("text", "")),
		"ts": int(n.get("ts", 0)),
		"mood": int(n.get("mood", -1)),
		"gx": int(n.get("gx", 0)),
		"gz": int(n.get("gz", 0)),
		"kind": str(n.get("kind", "home")),
		"page": maxi(0, int(n.get("page", 0))),
		"by": str(n.get("by", nick)),
		"deleted": bool(n.get("deleted", false)),
	}
	var face: Variant = n.get("face", [])
	if typeof(face) == TYPE_ARRAY and (face as Array).size() == 2:
		out["face"] = [int(face[0]), int(face[1])]
	else:
		out["face"] = []
	var id := str(n.get("id", ""))
	out["id"] = id if not id.is_empty() else note_id_for(out)
	return out


# ---------------------------------------------------------------------------
# 内部：队列 + HTTPRequest
# ---------------------------------------------------------------------------
func _ensure_http() -> void:
	if _http != null and is_instance_valid(_http):
		return
	_http = HTTPRequest.new()
	# 公共云托管走 HTTPS，网关冷启动 / 弱网时 8 秒容易先超时再成功；放宽到 15 秒。
	_http.timeout = 15.0
	_http.use_threads = false          # web 上线程不可靠，统一走主线程
	add_child(_http)
	_http.request_completed.connect(_on_request_done)


func _enqueue(method: int, path: String, body: Variant, kind: String, code: String = "",
		extra: Dictionary = {}) -> void:
	if base_url.is_empty():
		_fail("还没设置服务器地址（先 configure）")
		return
	var job := {"method": method, "path": path, "body": body,
		"kind": kind, "code": code}
	for k in extra:
		job[k] = extra[k]
	_queue.append(job)
	_pump()


func _pump() -> void:
	if _busy or _queue.is_empty():
		return
	if not is_inside_tree():
		# 刚 new 出来还没 add_child 就有人调了 join：等进了场景树再发。
		# 不等的话 HTTPRequest 会直接报 "not inside tree"（ERR_UNCONFIGURED）。
		call_deferred("_pump")
		return
	_ensure_http()
	if _http == null:
		_fail("HTTPRequest 建不出来")
		return
	var job: Dictionary = _queue.pop_front()
	var body_text := ""
	if job["body"] != null:
		body_text = JSON.stringify(job["body"])
	var headers := PackedStringArray(["Content-Type: application/json; charset=utf-8"])
	_current = job
	_busy = true
	_busy_since_ms = Time.get_ticks_msec()
	var err: int = _http.request(base_url + _with_token(str(job["path"])), headers,
		int(job["method"]), body_text)
	if err != OK:
		_busy = false
		_busy_since_ms = 0
		_current = {}
		_fail_job(job, "请求发不出去：%s" % _err_text(err))
		_pump()


## v20：手机切后台 / 切网时，正在等的那条请求可能永远等不到 request_completed ——
## 以前 _busy 就卡死在 true，之后所有 pull / push / chat 全排在后面发不出去，
## 只能杀掉应用重开。这里给它一个看门狗：超时（默认 19 秒 > 15 秒 HTTP 超时）就换掉这个
## 连接节点、清掉积压的过期请求，并把当前这条当成失败报上去（上层会安排自动重连）。
func watchdog(max_ms: int = 19000) -> void:
	if not _busy or _busy_since_ms <= 0:
		return
	if Time.get_ticks_msec() - _busy_since_ms <= max_ms:
		return
	print("SYNC 网络看门狗：请求卡了超过 %d ms，换新连接重来" % max_ms)
	_hard_reset("连接超时（已自动换新连接重试）")


## v20：切回前台 —— 挂着的旧请求一律作废（旧 socket 多半已经死了），让上层马上重连。
func on_resume() -> void:
	if _busy:
		print("SYNC 切回前台：清掉挂着的旧连接")
		_hard_reset("切回前台后旧连接失效，正在重连")


func _hard_reset(reason: String) -> void:
	var job := _current
	_busy = false
	_busy_since_ms = 0
	_current = {}
	# 积压的请求都是旧网络下的过期活：全丢，让重连后重新来
	_queue.clear()
	if _http != null:
		if is_instance_valid(_http):
			_http.queue_free()
		_http = null
	if not job.is_empty():
		_fail_job(job, reason)


func _on_request_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _current.is_empty():
		return   # 已经被 _hard_reset 作废的旧连接回音
	_busy = false
	_busy_since_ms = 0
	var job: Dictionary = _current
	_current = {}

	if result != HTTPRequest.RESULT_SUCCESS:
		_fail_job(job, _result_text(result))
		_pump()
		return

	var text := body.get_string_from_utf8()
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		_fail_job(job, "服务器返回看不懂（HTTP %d）" % code)
		_pump()
		return

	var d: Dictionary = data
	if code != 200 or not bool(d.get("ok", false)):
		var why := str(d.get("error", "未知错误"))
		_fail_job(job, _server_error_text(code, why, str(job.get("code", ""))))
		_pump()
		return

	last_error = ""
	_apply(str(job.get("kind", "")), d, job)
	_pump()


## 把服务端的错误码翻成人话。404 是最常见的一种：代号打错了。
func _server_error_text(status: int, why: String, code: String) -> String:
	# 服务器开了访问口令（公网部署）：说清楚是没填还是填错了，别让人去查网络。
	if why == "need_token":
		return "服务器要访问口令 —— 在服务器地址下面那格「访问口令」里填上再连"
	if why == "bad_token":
		return "访问口令不对 —— 核对一下（问给地址的人）"
	if why == "too_many_tries":
		return "口令错太多次，被服务器暂时挡住了 —— 等 5 分钟再试"
	if status == 404 and why == "no_such_harbor":
		if code.is_empty():
			return "服务器上没有这座城"
		return "服务器上没有这座城（代号 %s）" % code
	if why == "bad_code":
		return "港湾代号不对：要 6 位大写字母/数字（没有 0、1、I、O）"
	if why == "not_owner":
		return "只有港湾发起人能删掉这座港湾（好友可以点「退出港湾」）"
	if why == "no_such_note":
		return "这条心事已经不在服务器上了（可能被删掉了）"
	if why == "cannot_gift_self":
		return "不能送给自己"
	if why == "bad_decor":
		return "装饰编号不对"
	if why == "bad_emoji":
		return "这个表情回应服务器还不支持"
	if why == "server_too_old":
		return "服务器版本旧了，升级 harbor_server.py 后才有这个功能"
	return "服务器说不行：%s（HTTP %d）" % [why, status]


func _apply(kind: String, d: Dictionary, job: Dictionary = {}) -> void:
	match kind:
		"create":
			var new_code := str(d.get("code", ""))
			city = new_code
			_since = 0
			created.emit(new_code, str(d.get("name", "")))
		"harbor":
			harbor_found.emit(d)
		"search":
			search_arrived.emit(d.get("harbors", []), str(d.get("q", job.get("q", ""))))
		"visit":
			visit_done.emit(int(d.get("private_total", 0)))
		"showcase":
			showcase_done.emit(str(d.get("id", "")), str(d.get("url", "")))
		"join":
			_since = int(d.get("since", _since))
			joined.emit(_since, d.get("members", []))
			if d.has("avatars"):
				avatars_arrived.emit(d.get("avatars", {}))
			if d.has("online"):
				presence.emit(d.get("members", []), d.get("online", []))
		"pull":
			var notes: Array = d.get("notes", [])
			var cells: Array = d.get("cells", [])
			var chat: Array = d.get("chat", [])
			_since = int(d.get("since", _since))
			if d.has("points"):
				points_arrived.emit(int(d.get("points", 0)))
			if d.has("avatars"):
				avatars_arrived.emit(d.get("avatars", {}))
			if d.has("online"):
				presence.emit(d.get("members", []), d.get("online", []))
			if bool(job.get("full", false)) or bool(d.get("full", false)):
				# 整份快照：原子对账（不逐条发 note_arrived，避免搬家互换时本地彼此占格卡住）
				snapshot_arrived.emit(notes, cells)
			else:
				for n in notes:
					if typeof(n) == TYPE_DICTIONARY and not bool((n as Dictionary).get("deleted", false)):
						note_arrived.emit(n)
			if not cells.is_empty():
				cells_arrived.emit(cells)
			for cm in chat:
				if typeof(cm) == TYPE_DICTIONARY:
					chat_arrived.emit(cm)
			# v12：点赞 / 留言整表随 pull 回来；送来的装饰礼物也是走这里下发
			social_arrived.emit(d.get("likes", []), d.get("comments", []))
			# v13：表情回应 / @ 提醒 / 成员头衔（旧服务器没这些字段 → 空，不报错）
			reactions_arrived.emit(d.get("reactions", []))
			var ms: Variant = d.get("mentions", [])
			if typeof(ms) == TYPE_ARRAY and not (ms as Array).is_empty():
				mentions_arrived.emit(ms)
			var tt: Variant = d.get("titles", {})
			if typeof(tt) == TYPE_DICTIONARY:
				titles_arrived.emit(tt)
			var gs: Variant = d.get("gifts", [])
			if typeof(gs) == TYPE_ARRAY and not (gs as Array).is_empty():
				gift_arrived.emit(gs)
			pulled.emit(_since, notes.size(), cells.size())
		"push":
			_since = int(d.get("since", _since))
			pushed.emit(int(d.get("accepted", 0)), d.get("conflicts", []),
				int(d.get("skipped", 0)))
		"updates":
			updates_info.emit(d)
		"leave":
			left.emit(d)
		"delete":
			deleted.emit(d)
		"ping":
			pong.emit(d)
		"chat":
			chat_sent.emit(d.get("msg", {}))
		"points":
			points_arrived.emit(int(d.get("points", 0)))
		"avatar":
			var who := str(d.get("name", nick))
			if not who.is_empty():
				avatars_arrived.emit({who: d.get("avatar", {})})
		"like":
			like_sent.emit(str(d.get("note", job.get("code", ""))),
				bool(d.get("liked", false)), int(d.get("count", 0)))
		"comment":
			var cm: Variant = d.get("comment", {})
			if typeof(cm) == TYPE_DICTIONARY:
				comment_sent.emit(cm)
		"gift":
			var gg: Variant = d.get("gift", {})
			var gd: Dictionary = gg if typeof(gg) == TYPE_DICTIONARY else {}
			gift_sent.emit(str(gd.get("to", "")), str(gd.get("decor", job.get("code", ""))), true)
		"gift_claim":
			pass
		"react":
			reaction_sent.emit(str(d.get("note", job.get("code", ""))),
				str(d.get("emoji", job.get("emoji", ""))),
				bool(d.get("reacted", false)), int(d.get("count", 0)))
		"mention_ack":
			pass
		"weekly":
			weekly_info.emit(d)
		_:
			pass


func _fail(msg: String) -> void:
	last_error = msg
	push_warning("[HarborSync] " + msg)
	sync_failed.emit(msg)


## 失败的收尾分岔：周报走自己的 weekly_failed；点赞 / 留言 / 表情 / @ 确认这类小操作
## 失败只记 warning，不把同步状态行刷成红字，也不触发重连。
func _fail_job(job: Dictionary, msg: String) -> void:
	var k := str(job.get("kind", ""))
	if k == "weekly":
		last_error = msg
		push_warning("[HarborSync] " + msg)
		weekly_failed.emit(msg)
		return
	if k == "react" or k == "mention_ack" or k == "like" or k == "comment" \
			or k == "visit":
		last_error = msg
		push_warning("[HarborSync] " + msg)
		if k == "visit":
			visit_done.emit(-1)
		return
	if k == "search":
		last_error = msg
		push_warning("[HarborSync] " + msg)
		search_failed.emit(msg)
		return
	if k == "showcase":
		last_error = msg
		push_warning("[HarborSync] " + msg)
		showcase_failed.emit(msg)
		return
	_fail(msg)


# ---------------------------------------------------------------------------
# 内部：人话版错误
# ---------------------------------------------------------------------------
func _result_text(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT:
			return "连不上服务器（地址对吗？手机和电脑在同一个 WiFi 吗？校园网可能把设备互相隔离了）"
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "找不到这个地址（名字打错了，或者 DNS 解析不了）"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "连接断了（服务是不是关了）"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "服务器没回话（超时 15 秒）"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "HTTPS 握手失败"
		HTTPRequest.RESULT_REQUEST_FAILED:
			return "请求没发出去"
		_:
			return "网络出错（result=%d）" % result


func _err_text(err: int) -> String:
	match err:
		ERR_UNCONFIGURED:
			return "这个 HTTPRequest 还没准备好"
		ERR_BUSY:
			return "上一个请求还在跑"
		ERR_INVALID_PARAMETER:
			return "地址写得不对"
		_:
			return "错误码 %d" % err


static func _esc(s: String) -> String:
	return s.uri_encode()
