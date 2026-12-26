# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name NoteStore
extends RefCounted

## 笔记持久化。
##
## v3 起每条笔记带格子坐标 (gx, gz)：
##   - 同一格子的多条笔记 = 同一栋房子的多层（按 ts 排序，先写的在下面）
##   - v2 的老存档没有坐标，读取时标记为 missing_pos，由主场景迁移到空格子上
##
## v4 起再多两样东西：
##   - 每条笔记带 page：一张纸写满了可以"翻页"，每页各是一张纸、各有各的城镇。
##   - 顶层 pages：现在一共几张纸（空着的页也要记住，否则一重开就少一页）。

## v5 起再多一样：顶层 page_seeds —— 每页的地面种子（湖与草木的位置）。
##   老存档读到空就补 0（第一张纸那套固定的湖），于是老镇子原样不动。
## 存档位置跟着"当前是谁在写"走（见 account.gd）
const ACC := preload("res://scripts/core/account.gd")
## v6：每条心事可以配一张图。图本身存在 img_dir() 下，这里只存文件名 ——
## 存档还是一份 JSON，不会被一张大图撑成二进制。
const VERSION := 8
static func save_path() -> String:
	return ACC.store_dir() + "memory_harbor_notes.json"


## 配图跟着账号走：共建港湾里大家共用一份图库，私人港湾各存各的
static func img_dir() -> String:
	return ACC.store_dir() + "note_images"


static func load_notes() -> Array:
	if not FileAccess.file_exists(save_path()):
		return []
	var f := FileAccess.open(save_path(), FileAccess.READ)
	if f == null:
		return []
	var raw := f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return []
	var arr: Variant = data.get("notes", [])
	if typeof(arr) != TYPE_ARRAY:
		return []

	var out: Array = []
	for item in arr:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var text := str(item.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		var note := {
			"text": text,
			"ts": int(item.get("ts", 0)),
			"mood": int(item.get("mood", -1)),
			"manual": bool(item.get("manual", false)),
		}
		# 老版本存档没有坐标 → 交给主场景补
		if item.has("gx") and item.has("gz"):
			note["gx"] = int(item["gx"])
			note["gz"] = int(item["gz"])
		# 这条心事建的是什么（v4 起）：住宅 / 餐厅 / 邮局 …
		note["kind"] = str(item.get("kind", "home"))
		# 写在纸的第几页（老存档没有 → 第 1 页）
		note["page"] = maxi(0, int(item.get("page", 0)))
		# v6：这条心事配的一张图（存在 user://note_images/ 下的文件名）
		var img := str(item.get("img", ""))
		if not img.is_empty():
			note["img"] = img
		# 门朝哪边（v7）：老存档没有 → 让主场景按默认的"朝镜头"处理
		var fc: Variant = item.get("face", null)
		if typeof(fc) == TYPE_ARRAY and (fc as Array).size() == 2:
			note["face"] = [int(fc[0]), int(fc[1])]
		# 谁写的（共建港湾）：一个人的港湾里这一项是空的
		var by := str(item.get("by", ""))
		if not by.is_empty():
			note["by"] = by
		# v8：同步用的稳定 id。搬房子只改 gx/gz，这条 id 不能变 ——
		# 以前靠 "by|坐标|页|时间|文字" 现算，房子一搬 id 就变了，
		# 服务器上旧坐标那条又变成一栋新楼（重进游戏后房子变多、笔记被复制）。
		var nid := str(item.get("id", ""))
		if not nid.is_empty():
			note["id"] = nid
		out.append(note)

	# 按时间排序，保证同一格子里"先写的在下层"
	out.sort_custom(func(a, b): return int(a["ts"]) < int(b["ts"]))
	return out


## 一共几张纸。空页也要记住，否则重开就悄悄少一页。
static func load_pages() -> int:
	if not FileAccess.file_exists(save_path()):
		return 1
	var f := FileAccess.open(save_path(), FileAccess.READ)
	if f == null:
		return 1
	var raw := f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return 1
	return maxi(1, int(data.get("pages", 1)))


## 每页的地面种子（空的页也要有：它决定了这一页的湖与草木长什么样）。
## 老存档没有这一项 → 一律补 0（第一张纸那套固定的湖）。
static func load_page_seeds() -> Array:
	if not FileAccess.file_exists(save_path()):
		return [0]
	var f := FileAccess.open(save_path(), FileAccess.READ)
	if f == null:
		return [0]
	var raw := f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return [0]
	var arr: Variant = data.get("page_seeds", [])
	if typeof(arr) != TYPE_ARRAY:
		return [0]
	var out: Array = []
	for v in arr:
		out.append(int(v))
	if out.is_empty():
		out.append(0)
	return out


static func save_notes(notes: Array, pages: int = 1, page_seeds: Array = [0]) -> void:
	# 账号目录可能还没建（比如出图时用 --as= 直接指了一个新名字）
	# 路径一律过 ACC.fsp：web 上原样交回 user://，桌面/安卓仍走 globalize_path
	var dst_path := save_path()
	DirAccess.make_dir_recursive_absolute(
		ACC.fsp(dst_path.get_base_dir()))
	ACC.backup_prev(dst_path)
	var f := FileAccess.open(dst_path, FileAccess.WRITE)
	if f == null:
		push_warning("笔记保存失败：无法写入 " + save_path())
		return
	var clean: Array = []
	for n in notes:
		clean.append({
			"text": str(n.get("text", "")),
			"ts": int(n.get("ts", 0)),
			"mood": int(n.get("mood", -1)),
			"manual": bool(n.get("manual", false)),
			"gx": int(n.get("gx", 0)),
			"gz": int(n.get("gz", 0)),
			"kind": str(n.get("kind", "home")),
			"page": int(n.get("page", 0)),
			"img": str(n.get("img", "")),
			"face": n.get("face", []),
			# 谁写的。共建港湾里这句话是别人的 —— 不存下去，重开一次就认不出来了
			"by": str(n.get("by", "")),
			# 稳定 id（v8）
			"id": str(n.get("id", "")),
		})
	var seeds: Array = []
	for s in page_seeds:
		seeds.append(int(s))
	f.store_string(JSON.stringify({
		"version": VERSION,
		"pages": maxi(1, pages),
		"page_seeds": seeds,
		"notes": clean,
	}, "  "))
	f.close()
