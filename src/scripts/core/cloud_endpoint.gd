# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name CloudEndpoint
extends RefCounted

## 《记忆港湾》云服务地址（默认云托管；应用会自动连接，不用玩家自己填）。
##
## 以后迁到自己的服务器时只改这里（或让玩家在「共建港湾 → 切换服务器」里填自己的地址，
## 会记在本机 user://sync_url.txt 覆盖默认值）：
##   1. 把 SELF_HOSTED_URL 改成 https://你的域名（或 http://IP:端口）
##   2. 把 SELF_HOSTED_TOKEN 改成服务器 token.txt 里的访问口令
##   3. 在 build_all.sh 里把新地址同步进打包（见 README「后端部署 / 切换服务器」）
## 服务端只需把 deploy/harbor-cloud/harbor_server.py 放到自己的机器上跑，数据都在同目录 harbor.db。
const CLOUD_URL := "https://memory-harbor-sync.app.workbuddy.host/?sharecode=ZCCPFRYAIM"
const CLOUD_TOKEN := "26Gj4HBuHivQ2tMkMj"
const CLOUD_HOST := "memory-harbor-sync.app.workbuddy.host"

## 以后自己的服务器（留空 = 继续用云托管）。填了之后新装应用默认连它。
const SELF_HOSTED_URL := ""
const SELF_HOSTED_TOKEN := ""

## 主地址连不上时依次再试的备用地址（例如云托管换域名后把旧地址留作兜底）
const FALLBACK_URLS := []

## 新装应用默认用的地址 / 口令（自建优先，其次云托管）
static func default_url() -> String:
	if not SELF_HOSTED_URL.strip_edges().is_empty():
		return SELF_HOSTED_URL.strip_edges()
	return CLOUD_URL

static func default_token() -> String:
	if not SELF_HOSTED_URL.strip_edges().is_empty() and not SELF_HOSTED_TOKEN.strip_edges().is_empty():
		return SELF_HOSTED_TOKEN.strip_edges()
	return CLOUD_TOKEN
