#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
"""记忆港湾 · 局域网共建服务器（单文件，零第三方依赖）

    python harbor_server.py              # 监听 0.0.0.0:8000
    python harbor_server.py --port 8080  # 换个端口（防火墙也要放行这个端口）
    python harbor_server.py --host 127.0.0.1 --db D:\\tmp\\test.db   # 只给本机 + 临时库

只用 Python 标准库（http.server / sqlite3 / json / hashlib / zlib / struct），
好友机器上装了 Python 3 就能直接跑，不需要 pip install 任何东西。
二维码也是这里自己算的（版本 1..8 · byte 模式 · 纠错 M/L），没有联网调别人的接口。

数据全部落在本文件同目录的 harbor.db（SQLite 单文件）。
备份 = 把这个文件拷走；清空 = 停服务后删掉它（下次启动会自动重建）。

浏览器直接打开服务地址（http://<IP>:8000/）就能看见这座服务器里到底有什么。
"""

import argparse
import hashlib
import hmac
import html as htmllib
import json
import os
import random
import re
import socket
import sqlite3
import struct
import subprocess
import sys
import threading
import time
import traceback
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

APP = "memory-harbor-lan"
# v16（12-28）：共建港湾「其他成员可在别人住宅上加层」（同格同色住宅放行、格子归属不变）；
#   年报 3D 城分享页重做（更像城市的 3D 渲染 + 把全年统计写进分享页）。
# v15（12-26）：看板新增「私人港湾」口径（只要登录使用应用就算一位用户 / 一座私人港湾，POST /visit 上报，
#   app_users 表）；新增 GET /search?q= —— 按港湾名称 / 成员昵称 / 代号搜城（共建港湾的搜索引擎）；
#   云备份支持把该账号能进的共建港湾数据一起打包（/acct/backup 只是透传，体积上限 MAX_BODY 4MB）；
#   看板 / stats.json 增加 private 序列与 private_harbors 汇总；年报 3D 城分享（POST /showcase 存一份城市快照，
#   GET /s?id= 给好友一个能拖动旋转的 3D 观赏页，免口令、只读）。
# v14（12-24）：看板增加近 14 天每日新增用户 / 每日写入笔记曲线图；反馈区改为可横向滑动卡片；
#   发起人（cities.by == name）可修改本城已有别人署名的笔记（保留原作者署名）；/stats.json 带 daily。
# v13（12-23）：表情回应（/react，随 /pull 下发 reactions）、留言里 @ 成员提醒（/comment 自动拆 @，/mention_ack 确认，
#   /updates 带 mentions/mts，/pull 给被 @ 的人发 mentions）、群成员头衔（titles_for，随 /pull 下发 titles）、
#   城市周报明信片（GET /weekly，近 7 天汇总）。
# v12（12-23）：点赞 / 留言（/like、/comment，随 /pull 下发 likes/comments）、装饰赠送（/gift、/gift_claim，
#   随 /pull 给收礼人发 gifts）、云备份 /acct/restore?meta=1 只查时间戳不传整包（客户端启动自动同步用）。
# v11（12-22）：用户反馈（POST /feedback + 看板反馈区）、手机号云账号（/acct/login|backup|restore）、
#   看板改用单独的管理口令（admin_key.txt / HARBOR_ADMIN_KEY / --admin-key），不再和玩家共用的访问口令混在一起。
# v10（12-19）：两台设备看到同一座城、房子位置却不一样 —— 根子在 /push 谁都能改别人的
#   笔记（客户端把"整份本地"推上来，旧坐标就把服务器正本盖掉了）。本版加两件事：
#   ① 作者保护：同 id 已存在且署的是别人 → 整条忽略（不改 gx/gz/text/mood/ts/deleted，
#      不动格子、不算 accepted）；不存在的 id 只允许署自己的名。
#   ② 对账：cells 按活笔记一致化（reconcile_cells）、/pull?since=0 明确 full:true、
#      新增 /state 一次取全量快照（notes + cells + members + points + seq）。
VERSION = "16"
MAX_BODY = 4 * 1024 * 1024      # 一次 push 最多 4MB（几千条心事绰绰有余）
MAX_CITY = 64
MAX_NAME = 32
MAX_TEXT = 4000
PULL_LIMIT = 2000               # 一次最多拉 2000 条，多了下次再拉

# "在线"口径：客户端每 4 秒轮询一次（拉增量顺便当心跳），
# 45 秒没动静就算不在线 —— 大概是关掉了 / 断网了。
# 三倍于轮询间隔，丢一两次包也不会让头像上的小点乱闪。
ONLINE_WINDOW = 45

# 港湾代号：6 位大写，32 个字母表（去掉 0/1/I/O 这些看错的字符）
# 32^6 ≈ 10.7 亿种，局域网里几十座城根本撞不上；真撞了下面还会重试。
CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
CODE_LEN = 6
DEFAULT_HARBOR_NAME = "共用的港湾"
MAX_QR_SIZE = 600
MIN_QR_SIZE = 120

DB_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "harbor.db")
START_TIME = time.time()        # 服务起来的时间（看板算运行时长用）
# 访问口令：空 = 不校验（局域网旧用法，向后兼容）。
# 放到公网（云主机 / 托管）时务必设置：--token 参数 > 环境变量 HARBOR_TOKEN
# > 同目录（或数据库同目录）的 token.txt 文件。
TOKEN = ""
TOKEN_FILE_NAME = "token.txt"
# 管理口令（看板 / 用户反馈）：和玩家共用的访问口令 TOKEN 分开。空 = 退回用 TOKEN 看看板。
ADMIN_KEY = ""
ADMIN_FILE_NAME = "admin_key.txt"
# 不用口令也能访问的路径（客户端连之前要先探通 /health；favicon 无所谓）
OPEN_PATHS = ("/health", "/favicon.ico", "/s")
# 对公网"藏起来"的路径：没有口令时直接 404（看起来像没有这个地址）
HIDDEN_PATHS = ("/", "/stats.json")
# 同一个 IP 连续输错太多次就暂时挡住（防暴力猜口令）：窗口内最多错 20 次
AUTH_FAIL_WINDOW = 300
AUTH_FAIL_MAX = 20
_AUTH_FAILS = {}                # ip -> [次数, 第一次失败的时间]
LISTEN_HOST = "0.0.0.0"         # main() 里按 --host 覆盖
LISTEN_PORT = 8000              # main() 里按 --port 覆盖
LAN_IPS = []                    # main() 启动时探一次：物理网卡在前、虚拟网卡在后

# ---------------------------------------------------------------------------
# 打印：Windows 控制台默认是 GBK，中文没问题；个别符号遇到不认识的编码就替换，
# 不让一句 banner 把服务弄崩。
# ---------------------------------------------------------------------------
try:
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
except Exception:
    pass


# ---------------------------------------------------------------------------
# 数据库
#
# 每个线程一份连接（sqlite3 的连接不能跨线程用），WAL 模式让"有人在拉、
# 有人在推"不会互相锁死。所有写操作都在一个事务里，半截失败不会留下脏格。
# ---------------------------------------------------------------------------
_local = threading.local()


def db():
    conn = getattr(_local, "conn", None)
    if conn is None:
        conn = sqlite3.connect(DB_PATH, timeout=10.0)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA journal_mode=WAL")
        conn.execute("PRAGMA synchronous=NORMAL")
        conn.execute("PRAGMA busy_timeout=10000")
        _local.conn = conn
    return conn


SCHEMA = """
CREATE TABLE IF NOT EXISTS cities (
    id      TEXT PRIMARY KEY,
    name    TEXT NOT NULL DEFAULT '',
    seq     INTEGER NOT NULL DEFAULT 0,     -- 这座城当前的"序号水位"
    created INTEGER NOT NULL DEFAULT 0,
    "by"    TEXT NOT NULL DEFAULT '',       -- 发起人（只有他能删掉整座港湾）
    points  INTEGER NOT NULL DEFAULT 0      -- 共建港湾货币（v6：全城成员共用一份）
);
CREATE TABLE IF NOT EXISTS members (
    city     TEXT NOT NULL,
    name     TEXT NOT NULL,
    joined   INTEGER NOT NULL DEFAULT 0,
    seen     INTEGER NOT NULL DEFAULT 0,
    seen_seq INTEGER NOT NULL DEFAULT 0,    -- 这个人上次拉到的水位（算"还没看几条"用）
    PRIMARY KEY (city, name)
);
CREATE TABLE IF NOT EXISTS notes (
    city    TEXT NOT NULL,
    id      TEXT NOT NULL,
    text    TEXT NOT NULL DEFAULT '',
    ts      INTEGER NOT NULL DEFAULT 0,
    mood    INTEGER NOT NULL DEFAULT -1,
    gx      INTEGER NOT NULL DEFAULT 0,
    gz      INTEGER NOT NULL DEFAULT 0,
    kind    TEXT NOT NULL DEFAULT 'home',
    page    INTEGER NOT NULL DEFAULT 0,
    face    TEXT NOT NULL DEFAULT '[]',
    "by"    TEXT NOT NULL DEFAULT '',
    seq     INTEGER NOT NULL DEFAULT 0,
    deleted INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (city, id)
);
CREATE TABLE IF NOT EXISTS cells (
    city    TEXT NOT NULL,
    page    INTEGER NOT NULL DEFAULT 0,
    gx      INTEGER NOT NULL DEFAULT 0,
    gz      INTEGER NOT NULL DEFAULT 0,
    "by"    TEXT NOT NULL DEFAULT '',
    seq     INTEGER NOT NULL DEFAULT 0,
    deleted INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (city, page, gx, gz)
);
CREATE INDEX IF NOT EXISTS idx_notes_seq ON notes (city, seq);
CREATE INDEX IF NOT EXISTS idx_cells_seq ON cells (city, seq);
CREATE TABLE IF NOT EXISTS chat (
    id   INTEGER PRIMARY KEY AUTOINCREMENT,
    city TEXT NOT NULL,
    name TEXT NOT NULL DEFAULT '',
    text TEXT NOT NULL DEFAULT '',
    ts   INTEGER NOT NULL DEFAULT 0,
    seq  INTEGER NOT NULL DEFAULT 0,
    kind TEXT NOT NULL DEFAULT 'chat',
    to_name TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_chat_seq ON chat (city, seq);
CREATE TABLE IF NOT EXISTS profiles (
    name   TEXT PRIMARY KEY,
    avatar TEXT NOT NULL DEFAULT ''      -- v7：头像（JSON：图标版 icon/color，图片版 data base64 缩略图）
);
CREATE TABLE IF NOT EXISTS feedback (   -- v11：退出港湾时玩家主动填的反馈（看板里能看）
    id       INTEGER PRIMARY KEY AUTOINCREMENT,
    ts       INTEGER NOT NULL DEFAULT 0,
    kind     TEXT NOT NULL DEFAULT 'leave',
    name     TEXT NOT NULL DEFAULT '',
    harbor   TEXT NOT NULL DEFAULT '',
    code     TEXT NOT NULL DEFAULT '',
    text     TEXT NOT NULL DEFAULT '',
    contact  TEXT NOT NULL DEFAULT '',
    platform TEXT NOT NULL DEFAULT '',
    version  TEXT NOT NULL DEFAULT '',
    ip       TEXT NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS cloud_accounts (   -- v11：手机号云账号（手机号 = 账号名）
    phone   TEXT PRIMARY KEY,
    pw_hash TEXT NOT NULL DEFAULT '',          -- PBKDF2-SHA256（盐 16 字节 / 6 万轮）
    salt    TEXT NOT NULL DEFAULT '',
    name    TEXT NOT NULL DEFAULT '',          -- 对应的港湾账号名（码头里那个名字）
    token   TEXT NOT NULL DEFAULT '',          -- 登录后发的随机令牌（备份 / 恢复只认它）
    created INTEGER NOT NULL DEFAULT 0,
    seen    INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS cloud_backups (   -- v11：云账号的港湾备份（客户端打的 JSON 包）
    phone TEXT PRIMARY KEY,
    ts    INTEGER NOT NULL DEFAULT 0,
    size  INTEGER NOT NULL DEFAULT 0,
    blob  TEXT NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS note_likes (      -- v12：给心事点赞（像朋友圈）
    city TEXT NOT NULL,
    note TEXT NOT NULL,
    name TEXT NOT NULL,
    ts   INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (city, note, name)
);
CREATE TABLE IF NOT EXISTS note_comments (   -- v12：给心事留言
    id    INTEGER PRIMARY KEY AUTOINCREMENT,
    city  TEXT NOT NULL,
    note  TEXT NOT NULL,
    name  TEXT NOT NULL DEFAULT '',
    text  TEXT NOT NULL DEFAULT '',
    ts    INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS decor_gifts (     -- v12：把兑换好的装饰送给城里的某位好友
    id      INTEGER PRIMARY KEY AUTOINCREMENT,
    city    TEXT NOT NULL,
    from_n  TEXT NOT NULL DEFAULT '',
    to_n    TEXT NOT NULL DEFAULT '',
    decor   TEXT NOT NULL DEFAULT '',
    ts      INTEGER NOT NULL DEFAULT 0,
    claimed INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_likes_city ON note_likes (city, note);
CREATE INDEX IF NOT EXISTS idx_comments_city ON note_comments (city, note);
CREATE INDEX IF NOT EXISTS idx_gifts_to ON decor_gifts (city, to_n, claimed);
CREATE TABLE IF NOT EXISTS note_reactions (   -- v13：表情回应（点赞以外的回应，可多选）
    city  TEXT NOT NULL,
    note  TEXT NOT NULL,
    name  TEXT NOT NULL,
    emoji TEXT NOT NULL,
    ts    INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (city, note, name, emoji)
);
CREATE TABLE IF NOT EXISTS note_mentions (    -- v13：留言里 @ 到的成员（被 @ 的人收到提醒）
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    city       TEXT NOT NULL,
    note       TEXT NOT NULL,
    comment_id INTEGER NOT NULL DEFAULT 0,
    from_n     TEXT NOT NULL DEFAULT '',
    to_n       TEXT NOT NULL DEFAULT '',
    text       TEXT NOT NULL DEFAULT '',
    ts         INTEGER NOT NULL DEFAULT 0,
    seen       INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_reactions_city ON note_reactions (city, note);
CREATE INDEX IF NOT EXISTS idx_mentions_to ON note_mentions (city, to_n, seen);
CREATE TABLE IF NOT EXISTS app_users (         -- v15：登录使用过应用的人（= 一座私人港湾）
    name     TEXT PRIMARY KEY,                 -- 港湾账号名（登录名）
    first_ts INTEGER NOT NULL DEFAULT 0,       -- 第一次登录使用应用
    last_ts  INTEGER NOT NULL DEFAULT 0,       -- 最近一次登录 / 打开
    platform TEXT NOT NULL DEFAULT '',
    version  TEXT NOT NULL DEFAULT '',
    opens    INTEGER NOT NULL DEFAULT 0,       -- 打开过多少次
    notes    INTEGER NOT NULL DEFAULT 0        -- 他私人港湾里有多少条心事（最近一次上报）
);
CREATE INDEX IF NOT EXISTS idx_app_users_first ON app_users (first_ts);
CREATE TABLE IF NOT EXISTS showcases (         -- v15：年报 3D 城分享（好友打开 /s?id= 可拖动旋转观赏）
    id    TEXT PRIMARY KEY,
    ts    INTEGER NOT NULL DEFAULT 0,
    owner TEXT NOT NULL DEFAULT '',
    city  TEXT NOT NULL DEFAULT '',
    year  INTEGER NOT NULL DEFAULT 0,
    data  TEXT NOT NULL DEFAULT '',
    views INTEGER NOT NULL DEFAULT 0
);
"""

# v13：允许的表情回应（客户端同一份；乱传的 emoji 一律 400）
REACTION_EMOJIS = ("🌸", "☕", "💡", "😢", "🎉", "❤️")


def _ensure_column(conn, table: str, col: str, ddl: str) -> None:
    """老库升级：缺哪一列补哪一列（v3 → v4：cities.by / members.seen_seq）。"""
    cols = [r[1] for r in conn.execute("PRAGMA table_info(%s)" % table)]
    if col not in cols:
        conn.execute('ALTER TABLE %s ADD COLUMN "%s" %s' % (table, col, ddl))


def init_db():
    conn = db()
    conn.executescript(SCHEMA)
    _ensure_column(conn, "cities", "by", "TEXT NOT NULL DEFAULT ''")
    _ensure_column(conn, "cities", "points", "INTEGER NOT NULL DEFAULT 0")
    _ensure_column(conn, "members", "seen_seq", "INTEGER NOT NULL DEFAULT 0")
    conn.commit()
    # v8：清掉历史遗留的重复笔记（搬家前的幽灵副本）与陈旧格子占位。
    # 启动时跑一次，幂等；有自己的事务，不会和请求互相踩。
    try:
        cities = [r["id"] for r in conn.execute("SELECT id FROM cities").fetchall()]
        for cid in cities:
            with conn:
                dropped = cleanup_harbor_data(conn, cid)
                fixed = reconcile_cells(conn, cid)      # v10：cells 再对一次账（幂等）
            if dropped:
                print("  [清理] %s：合并重复笔记 %d 条，格子归属已按活笔记重建" % (cid, dropped))
            if fixed:
                print("  [清理] %s：校正格子归属 %d 处（以活笔记为准）" % (cid, fixed))
    except Exception as exc:
        print("  [清理] 历史数据整理失败（不影响启动）：%s" % exc)


def now() -> int:
    return int(time.time())


def q(v, limit: int) -> str:
    """字符串入参：去空白 + 截断。"""
    if v is None:
        return ""
    return str(v).strip()[:limit]


def num(v, default: int = 0) -> int:
    try:
        return int(v)
    except (TypeError, ValueError):
        return default


def flag(v) -> int:
    return 1 if v else 0


# ---------------------------------------------------------------------------
# 港湾代号：6 位大写，字符集去掉 0/1/I/O（肉眼和手抄都分得清）
# ---------------------------------------------------------------------------
def gen_code() -> str:
    """随机造一个代号。用 SystemRandom：不受 random.seed 影响，也不依赖时钟。"""
    pick = random.SystemRandom().choice
    return "".join(pick(CODE_ALPHABET) for _ in range(CODE_LEN))


def is_code(s) -> bool:
    """只认严格的大写 6 位。小写/连字符由客户端先归一化，服务端不做宽容。"""
    if not isinstance(s, str) or len(s) != CODE_LEN:
        return False
    for ch in s:
        if ch not in CODE_ALPHABET:
            return False
    return True


def clean_name(v, limit: int = MAX_NAME) -> str:
    """城名/昵称：去首尾空白、去控制字符（换行、\x00 之类）、截断。"""
    s = q(v, limit)
    s = "".join(ch for ch in s if ord(ch) >= 32 and ord(ch) != 127)
    return s.strip()[:limit]


def new_harbor(conn, name: str, nick: str):
    """新建一座港湾：生成唯一代号 → 建城 → 把创建者写进 members。

    碰撞就重试，最多 32 次（32^6 的空间里连续撞 32 次的概率约等于零，
    真发生了就返回 None，让上层回 500 而不是编一个重复的城出来）。
    返回 (code, created)，失败返回 (None, 0)。
    """
    created = now()
    with conn:
        for _ in range(32):
            code = gen_code()
            if conn.execute("SELECT 1 FROM cities WHERE id = ?", (code,)).fetchone():
                continue
            try:
                conn.execute(
                    'INSERT INTO cities (id, name, seq, created, "by") VALUES (?, ?, 0, ?, ?)',
                    (code, name, created, nick),
                )
            except sqlite3.IntegrityError:
                # 另一个线程刚好同一瞬间发了同一个代号：重挑一个，不是错误
                continue
            if nick:
                conn.execute(
                    "INSERT INTO members (city, name, joined, seen) VALUES (?, ?, ?, ?) "
                    "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen",
                    (code, nick, created, created),
                )
            return code, created
    return None, 0


def touch_member(conn, cid: str, name: str) -> None:
    """心跳：把 members.seen 推到此刻。

    客户端每 4 秒 pull 一次，顺带把自己带上来当心跳。只更新**已经在名单里**
    的人 —— 没 join 过的名字不该因为 pull 了一下就凭空出现在城里。
    8 秒内刚写过就不再写库（WAL 下每 4 秒一次写入虽然不疼，但没必要）。
    """
    if not name:
        return
    row = conn.execute(
        "SELECT seen FROM members WHERE city = ? AND name = ?", (cid, name)).fetchone()
    if row is None:
        return
    t = now()
    if int(row["seen"] or 0) >= t - 8:
        return
    with conn:
        conn.execute(
            "UPDATE members SET seen = ? WHERE city = ? AND name = ?", (t, cid, name))


def online_in(conn, cid: str) -> list:
    """此刻在线的名字（seen 在 ONLINE_WINDOW 秒内），刚活动的排前面。"""
    t = now()
    return [r["name"] for r in conn.execute(
        "SELECT name FROM members WHERE city = ? AND seen >= ? "
        "ORDER BY seen DESC, name", (cid, t - ONLINE_WINDOW))]


def clean_avatar(raw):
    """把客户端递上来的头像规整成可存 JSON 的字典；不合法返回 None。

    图标版：{"kind":"icon","icon":"star","color":"#f0d9a8"}
    图片版：{"kind":"image","data":"<64px 缩略图 PNG 的 base64>"}
    总大小封顶 96KB，防止有人塞一整张大图。
    """
    if not isinstance(raw, dict):
        return None
    kind = q(raw.get("kind"), 16)
    if kind == "icon":
        return {
            "kind": "icon",
            "icon": q(raw.get("icon"), 24) or "star",
            "color": q(raw.get("color"), 16) or "#f0d9a8",
        }
    if kind == "image":
        data = str(raw.get("data", "") or "")
        if not data:
            return None
        if len(data) > 96 * 1024:
            return None
        # 只认 base64 字符，别的一律拒掉
        import re as _re
        if not _re.fullmatch(r"[A-Za-z0-9+/=\s]+", data):
            return None
        return {"kind": "image", "data": data}
    return None


def avatars_for(conn, names) -> dict:
    """名单里每个人当前的头像：{name: avatar_dict}（没设过的名字不出现）。"""
    clean = []
    for n in names or []:
        s = str(n or "").strip()
        if s and s not in clean:
            clean.append(s)
    if not clean:
        return {}
    out = {}
    marks = ",".join("?" for _ in clean)
    for r in conn.execute(
            "SELECT name, avatar FROM profiles WHERE name IN (%s)" % marks, clean):
        raw = r["avatar"]
        if not raw:
            continue
        try:
            d = json.loads(raw)
        except Exception:
            continue
        if isinstance(d, dict) and d:
            out[str(r["name"])] = d
    return out


def harbor_summary(conn, cid: str):
    """一座城对外能看的样子；城不存在返回 None。"""
    row = conn.execute(
        'SELECT id, name, seq, created, "by", points FROM cities WHERE id = ?', (cid,)).fetchone()
    if row is None:
        return None
    members = [r["name"] for r in conn.execute(
        "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))]
    notes = conn.execute(
        "SELECT COUNT(*) AS n FROM notes WHERE city = ? AND deleted = 0", (cid,)).fetchone()["n"]
    cells = conn.execute(
        "SELECT COUNT(*) AS n FROM cells WHERE city = ? AND deleted = 0", (cid,)).fetchone()["n"]
    # 最后活动 = 最大 seq 那条笔记的时间；一条都没有就用建城时间
    last_row = conn.execute(
        "SELECT ts FROM notes WHERE city = ? ORDER BY seq DESC LIMIT 1", (cid,)).fetchone()
    created = int(row["created"])
    last = created
    if last_row is not None:
        ts = int(last_row["ts"] or 0)
        if ts > 0:
            last = ts
    return {
        "code": row["id"],
        "name": row["name"] or row["id"],
        "members": members,
        "by": row["by"] or "",          # 发起人
        "notes": int(notes),
        "cells": int(cells),
        "created": created,
        "last": last,
        "points": int(row["points"] or 0),
        "avatars": avatars_for(conn, members),
    }


def titles_for(conn, cid: str) -> dict:
    """v13：给城里每位成员算头衔（发起人 / 建筑师 / 热评人 / 点赞王 / 话匣子 / 夜猫子 / 送礼人）。
    按服务器上的真实数据来；每人最多挂 2 个头衔（发起人优先）。返回 {名字: [头衔...]}（空头衔不列）。"""
    city = conn.execute('SELECT "by" FROM cities WHERE id = ?', (cid,)).fetchone()
    if city is None:
        return {}
    members = [r["name"] for r in conn.execute(
        "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))]
    if not members:
        return {}
    notes_cnt = {r["k"]: int(r["n"]) for r in conn.execute(
        'SELECT "by" AS k, COUNT(*) AS n FROM notes WHERE city = ? AND deleted = 0 GROUP BY "by"', (cid,))}
    comments_cnt = {r["k"]: int(r["n"]) for r in conn.execute(
        "SELECT name AS k, COUNT(*) AS n FROM note_comments WHERE city = ? GROUP BY name", (cid,))}
    likes_given = {r["k"]: int(r["n"]) for r in conn.execute(
        "SELECT name AS k, COUNT(*) AS n FROM note_likes WHERE city = ? GROUP BY name", (cid,))}
    chat_cnt = {r["k"]: int(r["n"]) for r in conn.execute(
        "SELECT name AS k, COUNT(*) AS n FROM chat WHERE city = ? GROUP BY name", (cid,))}
    gifts_given = {r["k"]: int(r["n"]) for r in conn.execute(
        "SELECT from_n AS k, COUNT(*) AS n FROM decor_gifts WHERE city = ? GROUP BY from_n", (cid,))}
    night_cnt = {}
    for r in conn.execute(
            'SELECT "by" AS k, ts FROM notes WHERE city = ? AND deleted = 0', (cid,)):
        h = time.localtime(int(r["ts"] or 0)).tm_hour
        if 0 <= h < 5 and r["k"]:
            night_cnt[r["k"]] = night_cnt.get(r["k"], 0) + 1
    stats = [
        ("建筑师", notes_cnt, 2),
        ("热评人", comments_cnt, 2),
        ("点赞王", likes_given, 3),
        ("话匣子", chat_cnt, 3),
        ("夜猫子", night_cnt, 1),
        ("送礼人", gifts_given, 1),
    ]
    out = {m: [] for m in members}
    owner = clean_name(city["by"] or "")
    if owner and owner in out:
        out[owner].append("发起人")
    for title, counts, need in stats:
        if not counts:
            continue
        top = max(counts.values())
        if top < need:
            continue
        for w in sorted([k for k, v in counts.items()
                         if v == top and k in out and title not in out[k]]):
            if len(out[w]) < 2:
                out[w].append(title)
    return {m: ts for m, ts in out.items() if ts}


def extract_mentions(conn, cid: str, text: str, sender: str) -> list:
    """v13：从留言里拆出 @ 到的成员（只认城里的成员，不含自己；长名字优先，免得 @甲乙 被 @甲 吃掉）。"""
    names = [r["name"] for r in conn.execute(
        "SELECT name FROM members WHERE city = ? ORDER BY length(name) DESC, name", (cid,))]
    found = []
    for n in sorted([x for x in names if x and x != sender], key=len, reverse=True):
        if ("@" + n) in text and n not in found:
            found.append(n)
    return found


def updates_for(conn, cid: str, name: str):
    """某个人"还没看过"的更新：别人写的心事里 seq 超过他上次拉到的水位。

    给"还没进港湾 / 不在线"的人一个通知依据（GET /updates）。
    城不存在返回 None。没在名单里的人按水位 0 算（能看见全部别人的心事）。
    v13：另带 mentions（没看的 @ 提醒条数）与 mts（最新一条的 ts），角标 / 推送两样都算。
    """
    city = conn.execute(
        'SELECT id, name, seq, "by" FROM cities WHERE id = ?', (cid,)).fetchone()
    if city is None:
        return None
    seen = 0
    if name:
        m = conn.execute(
            "SELECT seen_seq FROM members WHERE city = ? AND name = ?", (cid, name)).fetchone()
        if m is not None:
            seen = int(m["seen_seq"] or 0)
    rows = conn.execute(
        'SELECT seq, ts, "by" FROM notes WHERE city = ? AND deleted = 0 '
        'AND seq > ? AND "by" != ? ORDER BY seq ASC', (cid, seen, name or "")).fetchall()
    last = rows[-1] if rows else None
    mentions = 0
    mts = 0
    if name:
        mr = conn.execute(
            "SELECT COUNT(*) AS n, MAX(ts) AS m FROM note_mentions "
            "WHERE city = ? AND to_n = ? AND seen = 0", (cid, name)).fetchone()
        mentions = int(mr["n"] or 0)
        mts = int(mr["m"] or 0)
    return {
        "code": cid,
        "name": city["name"] or cid,
        "owner": city["by"] or "",
        "seen_seq": seen,
        "unread": len(rows),
        "mentions": mentions,
        "mts": mts,
        "seq": int(last["seq"]) if last else seen,
        "by": (last["by"] if last else ""),
        "ts": (int(last["ts"] or 0) if last else 0),
        "members": [r["name"] for r in conn.execute(
            "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))],
    }


def all_harbors(conn) -> list:
    """看板用：所有城 + 每座城的统计，按最后活动倒序。"""
    out = []
    for row in conn.execute("SELECT id FROM cities"):
        info = harbor_summary(conn, row["id"])
        if info is not None:
            out.append(info)
    out.sort(key=lambda d: (d["last"], d["created"]), reverse=True)
    return out


def db_size() -> int:
    """库文件占多少磁盘：WAL 模式下新写的内容先落在 -wal 里，
    只看 .db 会显示成"4 KB"，让人以为数据没写进去（也就以为备份拷那一个文件就够）。"""
    total = 0
    for path in (DB_PATH, DB_PATH + "-wal"):
        try:
            total += os.path.getsize(path)
        except OSError:
            pass
    return total


def human_bytes(n: int) -> str:
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return ("%d %s" % (n, unit)) if unit == "B" else ("%.1f %s" % (n, unit))
        n /= 1024.0
    return "%d B" % n


def human_uptime(sec: float) -> str:
    sec = int(max(0, sec))
    if sec < 60:
        return "%d 秒" % sec
    m, s = divmod(sec, 60)
    if m < 60:
        return "%d 分 %d 秒" % (m, s)
    h, m = divmod(m, 60)
    if h < 24:
        return "%d 小时 %d 分" % (h, m)
    d, h = divmod(h, 24)
    return "%d 天 %d 小时" % (d, h)


def human_time(ts: int) -> str:
    if not ts:
        return "—"
    try:
        return time.strftime("%Y-%m-%d %H:%M", time.localtime(int(ts)))
    except (OSError, ValueError, OverflowError):
        return "—"


def bump_seq(conn, cid: str) -> int:
    """给这座城发一个新序号（单调递增）。谁写进去的东西都盖这个号。"""
    conn.execute("UPDATE cities SET seq = seq + 1 WHERE id = ?", (cid,))
    row = conn.execute("SELECT seq FROM cities WHERE id = ?", (cid,)).fetchone()
    return int(row["seq"]) if row else 0


def cell_owner(conn, cid: str, page: int, gx: int, gz: int):
    """这一格被谁占了；没人占返回 None。

    deleted=1 的格子算"空"（v8：搬家 / 删房子后旧格会被释放，见 cell_release_if_empty）。
    以前不看 deleted，释放过的格子永远还记着旧主人 —— 好友搬过去会被"自己挡自己"。
    """
    row = conn.execute(
        'SELECT "by", deleted FROM cells WHERE city = ? AND page = ? AND gx = ? AND gz = ?',
        (cid, page, gx, gz),
    ).fetchone()
    if row is None or row["deleted"] or not row["by"]:
        return None
    return str(row["by"])


def put_cell(conn, cid: str, page: int, gx: int, gz: int, by: str, deleted: int) -> int:
    seq = bump_seq(conn, cid)
    conn.execute(
        'INSERT INTO cells (city, page, gx, gz, "by", seq, deleted) VALUES (?, ?, ?, ?, ?, ?, ?) '
        'ON CONFLICT(city, page, gx, gz) DO UPDATE SET "by" = excluded."by", '
        'seq = excluded.seq, deleted = excluded.deleted',
        (cid, page, gx, gz, by, seq, deleted),
    )
    return seq


def cell_release_if_empty(conn, cid: str, page: int, gx: int, gz: int, by: str) -> None:
    """搬走 / 删掉一栋楼之后：这一格如果已经没有活着的笔记、归属还是这个人，就把格子释放掉。

    不释放的话，旧格会永远挂在他名下：好友永远盖不了那里，他自己搬回来还会被
    服务器上的旧记录判成"抢别人的格"。同格多层的房子只要还有一层活着就不释放。
    """
    row = conn.execute(
        'SELECT "by" FROM cells WHERE city = ? AND page = ? AND gx = ? AND gz = ?',
        (cid, page, gx, gz),
    ).fetchone()
    if row is None or row["by"] != by:
        return
    alive = conn.execute(
        'SELECT 1 FROM notes WHERE city = ? AND page = ? AND gx = ? AND gz = ? '
        'AND deleted = 0 AND "by" = ? LIMIT 1',
        (cid, page, gx, gz, by),
    ).fetchone()
    if alive is None:
        put_cell(conn, cid, page, gx, gz, by, 1)


def cleanup_harbor_data(conn, cid: str) -> int:
    """启动时把一座城的历史数据理一遍（幂等，返回删掉的重复笔记数）。

    ① 同内容指纹（by + page + ts + text）的笔记只留 id 最大的那一条。
       起因：以前搬家会按新坐标重算 id，服务器把旧坐标的副本也留着 ——
       同一条心事变成两栋楼，不同设备各自去重时留下的坐标还不一样
       （12-18：两个好友看到同一座城，房子位置却不同）。
       规则用"id 字符串大的当正本"：所有客户端 / 服务器算出同一个结果，不会来回翻。
    ② cells 按活着的笔记重建：清掉所有幽灵副本留下的陈旧占格。
    """
    dropped = 0
    rows = conn.execute(
        'SELECT id, "by", page, ts, text FROM notes '
        'WHERE city = ? AND deleted = 0 ORDER BY id ASC', (cid,)).fetchall()
    seen = {}
    for r in rows:
        key = (r["by"], int(r["page"]), int(r["ts"]), r["text"])
        prev = seen.get(key)
        if prev is not None:
            conn.execute('DELETE FROM notes WHERE city = ? AND id = ?', (cid, prev))
            dropped += 1
        seen[key] = r["id"]
    conn.execute("DELETE FROM cells WHERE city = ?", (cid,))
    live = conn.execute(
        'SELECT page, gx, gz, "by", seq FROM notes WHERE city = ? AND deleted = 0 '
        'ORDER BY seq ASC, id ASC', (cid,)).fetchall()
    for r in live:
        conn.execute(
            'INSERT INTO cells (city, page, gx, gz, "by", seq, deleted) VALUES (?, ?, ?, ?, ?, ?, 0) '
            'ON CONFLICT(city, page, gx, gz) DO UPDATE SET "by" = excluded."by", '
            'seq = excluded.seq, deleted = 0',
            (cid, r["page"], r["gx"], r["gz"], r["by"], r["seq"]),
        )
    return dropped


def reconcile_cells(conn, cid: str) -> int:
    """v10：让 cells 表跟"活着的笔记"对齐（幂等，返回修了几处）。

    为什么要有它：v10 之后别人的笔记推不动了（作者保护），可服务器上万一还留着
    "旧坐标占着的格"（历史幽灵副本、半截失败、手工改库）——那一格永远挂着某个人，
    谁都盖不进去，两台设备看到的地图就又不一样了。既然是"以活笔记为准"，
    那就在这里按活笔记把格子校正一遍：

      ① 有活笔记的格：cells 必须登记着，且归属就是写这条笔记的人（同格多人时
         以 seq 大的那条为准，和 put_cell 的规则一致）；
      ② 占着格（deleted=0）却一条活笔记都没有：释放掉。

    ② 是安全的：客户端只在自己的房子占着的格上声明 cells（main.gd 里 push(_notes, [])，
    cells 一直是空的，归属全靠服务器自己按笔记登记），所以"占着格子却没房子"只可能
    是历史残留，不是谁预留的地皮。

    每修一处都会推高 seq，客户端下一次 pull 就能把这处修正拉过去。
    """
    fixed = 0
    # ① 活笔记占的格，必须登记在案（多作者同格的极端情况：seq 大的最后写，跟 put_cell 一致）
    live = conn.execute(
        'SELECT page, gx, gz, "by", MAX(seq) AS seq FROM notes '
        'WHERE city = ? AND deleted = 0 GROUP BY page, gx, gz, "by" ORDER BY seq ASC, "by" ASC',
        (cid,)).fetchall()
    for r in live:
        row = conn.execute(
            'SELECT "by", deleted FROM cells WHERE city = ? AND page = ? AND gx = ? AND gz = ?',
            (cid, r["page"], r["gx"], r["gz"])).fetchone()
        if row is not None and not row["deleted"] and str(row["by"]) == str(r["by"]):
            continue
        put_cell(conn, cid, int(r["page"]), int(r["gx"]), int(r["gz"]), str(r["by"]), 0)
        fixed += 1
    # ② 空占格：一格上没有活笔记，归属就要放掉
    rows = conn.execute(
        'SELECT page, gx, gz, "by" FROM cells WHERE city = ? AND deleted = 0', (cid,)).fetchall()
    for r in rows:
        alive = conn.execute(
            'SELECT 1 FROM notes WHERE city = ? AND page = ? AND gx = ? AND gz = ? '
            'AND deleted = 0 LIMIT 1',
            (cid, r["page"], r["gx"], r["gz"])).fetchone()
        if alive is None:
            put_cell(conn, cid, int(r["page"]), int(r["gx"]), int(r["gz"]), str(r["by"]), 1)
            fixed += 1
    return fixed


def note_id_of(raw: dict, by: str) -> str:
    """笔记 id：客户端带了就用；没带就按内容算一个稳定 id。

    稳定 id 的意义：同一台机器上同一条心事重复 push（比如重试）不会变成两条。
    """
    nid = q(raw.get("id"), 64)
    if nid:
        return nid
    gx, gz = num(raw.get("gx")), num(raw.get("gz"))
    page = max(0, num(raw.get("page")))
    ts = num(raw.get("ts"))
    text = q(raw.get("text"), MAX_TEXT)
    seed = "%s|%d|%d|%d|%d|%s" % (by, gx, gz, page, ts, text)
    return "n" + hashlib.sha256(seed.encode("utf-8")).hexdigest()[:16]


def norm_note(raw: dict, name: str) -> dict:
    """把客户端递上来的一条心事规整成数据库字段。

    `by` 用 clean_name（和成员昵称同一套规矩：去控制字符、去首尾空白、截断），
    空则记在推送者名下；以 `raw["by"]` 为准是为了让"整份推送"里别人的笔记
    仍然带着原作者的署名 —— 作者保护要靠它来判断（见 api_push 第 2 段）。
    """
    by = clean_name(raw.get("by"), MAX_NAME) or name
    face = raw.get("face")
    if isinstance(face, (list, tuple)) and len(face) == 2:
        face_json = json.dumps([num(face[0]), num(face[1])])
    else:
        face_json = "[]"
    return {
        "id": note_id_of(raw, by),
        "text": q(raw.get("text"), MAX_TEXT),
        "ts": num(raw.get("ts")),
        "mood": num(raw.get("mood"), -1),
        "gx": num(raw.get("gx")),
        "gz": num(raw.get("gz")),
        "kind": q(raw.get("kind"), 24) or "home",
        "page": max(0, num(raw.get("page"))),
        "face": face_json,
        "by": by,
        "deleted": flag(raw.get("deleted")),
    }


def row_to_note(row) -> dict:
    face = row["face"] or "[]"
    try:
        face_arr = json.loads(face)
        if not isinstance(face_arr, list):
            face_arr = []
    except Exception:
        face_arr = []
    return {
        "id": row["id"],
        "text": row["text"],
        "ts": row["ts"],
        "mood": row["mood"],
        "gx": row["gx"],
        "gz": row["gz"],
        "kind": row["kind"],
        "page": row["page"],
        "face": face_arr,
        "by": row["by"],
        "seq": row["seq"],
        "deleted": row["deleted"],
    }


def row_to_cell(row) -> dict:
    return {
        "gx": row["gx"],
        "gz": row["gz"],
        "page": row["page"],
        "by": row["by"],
        "seq": row["seq"],
        "deleted": row["deleted"],
    }


def row_to_chat(row) -> dict:
    return {
        "id": int(row["id"]),
        "by": row["name"],
        "text": row["text"],
        "ts": int(row["ts"] or 0),
        "seq": int(row["seq"] or 0),
        "kind": row["kind"] or "chat",
        "to": row["to_name"] or "",
    }


# ===========================================================================
# 二维码编码器（纯标准库 · byte 模式 · 版本 1..8 · 纠错 M/L）
#
# 为什么自己写：运行时要零第三方依赖（不能 pip install qrcode/Pillow），局域网里
# 也可能根本没有外网（不能调别人的二维码接口）。于是按 ISO/IEC 18004 手写一遍：
#
#   文本 → 位流（模式+长度+数据+填充）→ 码字 → Reed-Solomon 纠错
#        → 分块交织 → 矩阵（定位/时序/校正/格式/版本图形）→ 8 种掩码选罚分最低
#        → 灰度 PNG（zlib + struct 手写）
#
# 纠错等级优先 M（屏幕拍照更稳），M 装不下退 L；版本取"装得下的最小版本"。
# qr_self_check() 会自检四件事并打到 stdout，smoke_test.py 会调它。
# ===========================================================================
QR_MIN_VER = 1
QR_MAX_VER = 8
QR_QUIET = 4                    # 四周静区模块数（4 是标准最低要求）

# (版本, 纠错等级) -> (每块纠错码字数, [(块数, 每块数据码字数), ...])
QR_BLOCKS = {
    (1, "L"): (7, [(1, 19)]),
    (1, "M"): (10, [(1, 16)]),
    (2, "L"): (10, [(1, 34)]),
    (2, "M"): (16, [(1, 28)]),
    (3, "L"): (15, [(1, 55)]),
    (3, "M"): (26, [(1, 44)]),
    (4, "L"): (20, [(1, 80)]),
    (4, "M"): (18, [(2, 32)]),
    (5, "L"): (26, [(1, 108)]),
    (5, "M"): (24, [(2, 43)]),
    (6, "L"): (18, [(2, 68)]),
    (6, "M"): (16, [(4, 27)]),
    (7, "L"): (20, [(2, 78)]),
    (7, "M"): (18, [(4, 31)]),
    (8, "L"): (24, [(2, 97)]),
    (8, "M"): (22, [(2, 38), (2, 39)]),
}

# 校正图形的中心坐标（版本 1 没有）
QR_ALIGN = {
    1: [], 2: [6, 18], 3: [6, 22], 4: [6, 26], 5: [6, 30],
    6: [6, 34], 7: [6, 22, 38], 8: [6, 24, 42],
}

# 版本信息（18 位 BCH），只有版本 ≥ 7 才写
QR_VER_INFO = {7: 0x07C94, 8: 0x085BC}

# 格式信息里的纠错等级编码（L=01 M=00 Q=11 H=10）
QR_ECC_BITS = {"L": 1, "M": 0, "Q": 3, "H": 2}
QR_ECC_TRY = ("M", "L")         # 先试 M，装不下再退 L

# ---- GF(256)：本原多项式 0x11D -------------------------------------------
_GF_EXP = [0] * 512
_GF_LOG = [0] * 256


def _gf_init():
    x = 1
    for i in range(255):
        _GF_EXP[i] = x
        _GF_LOG[x] = i
        x <<= 1
        if x & 0x100:
            x ^= 0x11D
    for i in range(255, 512):
        _GF_EXP[i] = _GF_EXP[i - 255]


_gf_init()


def _gf_mul(a: int, b: int) -> int:
    if a == 0 or b == 0:
        return 0
    return _GF_EXP[_GF_LOG[a] + _GF_LOG[b]]


def _rs_gen(n: int) -> list:
    """纠错生成多项式 ∏(x - α^i)，系数从高次到低次，g[0] 恒为 1。"""
    g = [1]
    for i in range(n):
        a = _GF_EXP[i]
        ng = [0] * (len(g) + 1)
        for j, c in enumerate(g):
            ng[j] ^= c
            ng[j + 1] ^= _gf_mul(c, a)
        g = ng
    return g


def _rs_ec(data_cw, n: int) -> list:
    """算 n 个纠错码字：数据多项式除以生成多项式，取余数。"""
    gen = _rs_gen(n)
    res = list(data_cw) + [0] * n
    for i in range(len(data_cw)):
        coef = res[i]
        if coef:
            for j in range(1, len(gen)):
                res[i + j] ^= _gf_mul(gen[j], coef)
    return res[len(data_cw):]


def _poly_eval(cw, k: int) -> int:
    """在 α^k 处求值（Horner）。码字合法时 k=0..纠错码字数-1 全为 0。"""
    a = _GF_EXP[k % 255]
    v = 0
    for coef in cw:
        v = _gf_mul(v, a) ^ coef
    return v


def _qr_capacity(version: int, ecc: str) -> int:
    """byte 模式下这个版本能装多少字节（版本 1..9 的长度位是 8 位）。"""
    data_cw = sum(cnt * size for cnt, size in QR_BLOCKS[(version, ecc)][1])
    return (data_cw * 8 - 4 - 8) // 8


def _qr_pick(byte_len: int):
    for ecc in QR_ECC_TRY:
        for v in range(QR_MIN_VER, QR_MAX_VER + 1):
            if byte_len <= _qr_capacity(v, ecc):
                return v, ecc
    return None, None


def _qr_format_bits(ecc: str, mask: int) -> int:
    """15 位格式信息：5 位(纠错等级+掩码) + 10 位 BCH，再异或 0x5412。"""
    data = (QR_ECC_BITS[ecc] << 3) | (mask & 7)
    rem = data
    for _ in range(10):
        rem = (rem << 1) ^ ((rem >> 9) * 0x537)
    return ((data << 10) | rem) ^ 0x5412


def _qr_penalty(mod) -> int:
    """四项标准罚分，越小越好（用来在 8 种掩码里挑一个最不"扎眼"的）。"""
    n = len(mod)
    score = 0
    cols = [[mod[r][c] for r in range(n)] for c in range(n)]
    lines = list(mod) + cols

    # N1 同色连续 5 个以上
    for line in lines:
        run = 1
        for i in range(1, n):
            if line[i] == line[i - 1]:
                run += 1
            else:
                if run >= 5:
                    score += 3 + (run - 5)
                run = 1
        if run >= 5:
            score += 3 + (run - 5)

    # N2 2x2 同色块
    for r in range(n - 1):
        for c in range(n - 1):
            v = mod[r][c]
            if v == mod[r][c + 1] == mod[r + 1][c] == mod[r + 1][c + 1]:
                score += 3

    # N3 形如 1011101 0000 / 0000 1011101 的"假定位图形"
    pat1 = [True, False, True, True, True, False, True, False, False, False, False]
    pat2 = pat1[::-1]
    for line in lines:
        for i in range(n - 10):
            seg = line[i:i + 11]
            if seg == pat1 or seg == pat2:
                score += 40

    # N4 黑白比例偏离 50%
    dark = 0
    for row in mod:
        for v in row:
            if v:
                dark += 1
    total = n * n
    k = (abs(dark * 20 - total * 10) + total - 1) // total - 1
    score += 10 * max(0, k)
    return score


def _qr_draw_format(mod, ecc: str, mask: int):
    """把格式信息写进两处（左上、右上+左下），外加右上那块固定的深色模块。"""
    n = len(mod)
    bits = _qr_format_bits(ecc, mask)

    def bit(i):
        return bool((bits >> i) & 1)

    for i in range(6):
        mod[i][8] = bit(i)            # 竖着：列 8，行 0..5
    mod[7][8] = bit(6)
    mod[8][8] = bit(7)
    mod[8][7] = bit(8)
    for i in range(9, 15):
        mod[8][14 - i] = bit(i)       # 横着：行 8，列 5..0
    for i in range(8):
        mod[8][n - 1 - i] = bit(i)    # 右上（行 8 尾段）
    for i in range(8, 15):
        mod[n - 15 + i][8] = bit(i)   # 左下（列 8 尾段）
    mod[n - 8][8] = True              # 固定的深色模块


def _qr_read_format(mod):
    """从矩阵把格式信息读回来：返回 (纠错等级, 掩码, 副本1原始位, 副本2原始位)。"""
    n = len(mod)
    raw1 = 0
    for i in range(6):
        if mod[i][8]:
            raw1 |= 1 << i
    if mod[7][8]:
        raw1 |= 1 << 6
    if mod[8][8]:
        raw1 |= 1 << 7
    if mod[8][7]:
        raw1 |= 1 << 8
    for i in range(9, 15):
        if mod[8][14 - i]:
            raw1 |= 1 << i

    raw2 = 0
    for i in range(8):
        if mod[8][n - 1 - i]:
            raw2 |= 1 << i
    for i in range(8, 15):
        if mod[n - 15 + i][8]:
            raw2 |= 1 << i

    data = (raw1 ^ 0x5412) >> 10
    ecc_bits, mask = (data >> 3) & 3, data & 7
    ecc = {1: "L", 0: "M", 3: "Q", 2: "H"}.get(ecc_bits, "?")
    return ecc, mask, raw1, raw2


class QRCode:
    """一张算好的二维码。modules[r][c] 为 True 表示黑（不含静区）。"""

    # 8 种掩码规则：True = 这一格翻面
    _MASK_RULES = (
        lambda r, c: (r + c) % 2 == 0,
        lambda r, c: r % 2 == 0,
        lambda r, c: c % 3 == 0,
        lambda r, c: (r + c) % 3 == 0,
        lambda r, c: (r // 2 + c // 3) % 2 == 0,
        lambda r, c: (r * c) % 2 + (r * c) % 3 == 0,
        lambda r, c: ((r * c) % 2 + (r * c) % 3) % 2 == 0,
        lambda r, c: ((r + c) % 2 + (r * c) % 3) % 2 == 0,
    )

    def __init__(self, text: str):
        self.text = text if isinstance(text, str) else str(text)
        self.payload = self.text.encode("utf-8")
        self.version, self.ecc = _qr_pick(len(self.payload))
        if self.version is None:
            raise ValueError(
                "内容太长，二维码装不下（%d 字节，版本 8-L 最多 %d 字节）"
                % (len(self.payload), _qr_capacity(8, "L")))
        self.size = self.version * 4 + 17
        self.data_codewords, self.blocks = self._encode_codewords()
        self.modules, self.func = self._build_function_patterns()
        self._place_data()

        best = None
        for mask in range(8):
            cand = [row[:] for row in self.modules]
            self._apply_mask(cand, mask)
            _qr_draw_format(cand, self.ecc, mask)
            pen = _qr_penalty(cand)
            if best is None or pen < best[0]:
                best = (pen, mask, cand)
        self.penalty, self.mask, self.modules = best

    # ------------------------------------------------------------------
    def _encode_codewords(self):
        per_block, groups = QR_BLOCKS[(self.version, self.ecc)]
        total_data = sum(cnt * size for cnt, size in groups)

        bits = []

        def put(val, width):
            for i in range(width - 1, -1, -1):
                bits.append((val >> i) & 1)

        put(0b0100, 4)                    # byte 模式
        put(len(self.payload), 8)         # 长度（版本 1..9 = 8 位）
        for b in self.payload:
            put(b, 8)

        capacity = total_data * 8
        bits.extend([0] * min(4, capacity - len(bits)))   # 终止符
        while len(bits) % 8:
            bits.append(0)

        codewords = bytearray()
        for i in range(0, len(bits), 8):
            v = 0
            for b in bits[i:i + 8]:
                v = (v << 1) | b
            codewords.append(v)
        pads = (0xEC, 0x11)
        k = 0
        while len(codewords) < total_data:
            codewords.append(pads[k % 2])
            k += 1

        data_blocks, ec_blocks, pos = [], [], 0
        for cnt, size in groups:
            for _ in range(cnt):
                blk = list(codewords[pos:pos + size])
                pos += size
                data_blocks.append(blk)
                ec_blocks.append(_rs_ec(blk, per_block))

        # 交织：先轮流取每块的数据码字，再轮流取每块的纠错码字
        out = []
        for i in range(max(len(b) for b in data_blocks)):
            for b in data_blocks:
                if i < len(b):
                    out.append(b[i])
        for i in range(per_block):
            for b in ec_blocks:
                out.append(b[i])

        blocks = [list(d) + list(e) for d, e in zip(data_blocks, ec_blocks)]
        return out, blocks

    # ------------------------------------------------------------------
    def _build_function_patterns(self):
        n = self.size
        mod = [[False] * n for _ in range(n)]
        fn = [[False] * n for _ in range(n)]

        def setf(r, c, dark):
            if 0 <= r < n and 0 <= c < n:
                mod[r][c] = bool(dark)
                fn[r][c] = True

        # 定位图形（7x7 回字）+ 一圈白色分隔符
        for (r0, c0) in ((0, 0), (0, n - 7), (n - 7, 0)):
            for r in range(-1, 8):
                for c in range(-1, 8):
                    dark = False
                    if 0 <= r <= 6 and 0 <= c <= 6:
                        dark = (r in (0, 6) or c in (0, 6)
                                or (2 <= r <= 4 and 2 <= c <= 4))
                    setf(r0 + r, c0 + c, dark)

        # 时序图形：第 6 行 / 第 6 列黑白交替
        for i in range(8, n - 8):
            setf(6, i, i % 2 == 0)
            setf(i, 6, i % 2 == 0)

        # 校正图形（5x5 中心黑）。落在第 6 行/列的会盖住时序线，这是标准做法。
        centers = QR_ALIGN.get(self.version, [])
        for r0 in centers:
            for c0 in centers:
                if (r0, c0) in ((6, 6), (6, n - 7), (n - 7, 6)):
                    continue
                for dr in range(-2, 3):
                    for dc in range(-2, 3):
                        dark = abs(dr) == 2 or abs(dc) == 2 or (dr == 0 and dc == 0)
                        setf(r0 + dr, c0 + dc, dark)

        # 格式信息占位（真正的内容最后才画）。
        # 注意：行 8 只占列 0..5 / 7 / 8，列 8 只占行 0..5 / 7 / 8 ——
        # (8,6) 和 (6,8) 属于第 6 行/列时序线，必须留给时序，不能被白格踩掉。
        for i in range(6):
            setf(8, i, False)
            setf(i, 8, False)
        for (r, c) in ((8, 7), (7, 8), (8, 8)):
            setf(r, c, False)
        for i in range(8):
            setf(8, n - 1 - i, False)
        for i in range(7):
            setf(n - 1 - i, 8, False)
        setf(n - 8, 8, True)              # 固定深色模块

        # 版本信息（≥7）：右上 3x6 + 左下 6x3
        if self.version >= 7:
            vbits = QR_VER_INFO[self.version]
            for i in range(18):
                dark = bool((vbits >> i) & 1)
                r, c = i // 3, n - 11 + (i % 3)
                setf(r, c, dark)
                setf(c, r, dark)

        return mod, fn

    def _place_data(self):
        """数据按"从右下角起、两列一组、蛇形上下"的规则填进去。"""
        n = self.size
        bits = []
        for cw in self.data_codewords:
            for i in range(7, -1, -1):
                bits.append((cw >> i) & 1)
        idx = 0
        upward = True
        col = n - 1
        while col > 0:
            if col == 6:                  # 第 6 列是时序线，跳过
                col -= 1
            for step in range(n):
                row = (n - 1 - step) if upward else step
                for c in (col, col - 1):
                    if self.func[row][c]:
                        continue
                    bit = bits[idx] if idx < len(bits) else 0
                    self.modules[row][c] = bool(bit)
                    idx += 1
            upward = not upward
            col -= 2

    def _apply_mask(self, mod, mask: int):
        rule = self._MASK_RULES[mask]
        n = self.size
        for r in range(n):
            for c in range(n):
                if self.func[r][c]:
                    continue
                if rule(r, c):
                    mod[r][c] = not mod[r][c]


# ---- PNG（灰度 8bit，手写 IHDR/IDAT/IEND）---------------------------------
def _png_gray(width: int, height: int, raw: bytes) -> bytes:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(raw, 9))
            + chunk(b"IEND", b""))


def qr_png(qr: "QRCode", want_size: int = 240) -> bytes:
    """画成 PNG。模块尺寸取整数，四周留 4 模块静区，边长 = 模块尺寸 × 总模块数。"""
    want = num(want_size, 240)
    want = max(MIN_QR_SIZE, min(MAX_QR_SIZE, want))
    total = qr.size + QR_QUIET * 2
    mod_px = max(1, want // total)
    side = mod_px * total

    canvas = bytearray(b"\xff") * (side * side)
    black = b"\x00" * mod_px
    for r in range(qr.size):
        for c in range(qr.size):
            if not qr.modules[r][c]:
                continue
            r0 = (r + QR_QUIET) * mod_px
            c0 = (c + QR_QUIET) * mod_px
            for y in range(r0, r0 + mod_px):
                base = y * side + c0
                canvas[base:base + mod_px] = black

    raw = bytearray()
    for y in range(side):
        raw.append(0)                     # 每行的过滤器字节
        raw.extend(canvas[y * side:(y + 1) * side])
    return _png_gray(side, side, bytes(raw))


def qr_content_for(host: str, code: str) -> str:
    """二维码里装的东西：手机扫开就能看见这行代号。"""
    return "http://%s/j?c=%s" % (host or fallback_host(), code)


def fallback_host() -> str:
    """请求没带 Host 时（curl 直接怼端口）用启动时探到的内网 IP。"""
    ips = LAN_IPS or local_ips()
    host = ips[0] if ips else "127.0.0.1"
    return "%s:%d" % (host, LISTEN_PORT)


def qr_self_check(verbose: bool = True) -> bool:
    """二维码自检：① 纠错块的 syndrome 全 0 ② 格式信息能读回同一掩码/等级
    ③ 尺寸 = 4×版本+17（+静区）④ 三个定位图形与时序线对得上。

    返回 True 表示全过。smoke_test.py 会调它，`--self-check` 也能单独跑。
    """
    samples = [
        "http://192.168.1.23:8000/j?c=K7QM3X",
        "http://10.0.0.5:8000/j?c=ABC234",
        "K7QM3X",
    ]
    all_ok = True
    if verbose:
        print("二维码自检（3 段文本 · byte 模式 · 纠错 M 优先）：")
    for text in samples:
        qr = QRCode(text)
        errs = []

        # ① 每个 RS 块的 syndrome 必须全 0
        ec_n = QR_BLOCKS[(qr.version, qr.ecc)][0]
        bad = 0
        for blk in qr.blocks:
            for k in range(ec_n):
                if _poly_eval(blk, k) != 0:
                    bad += 1
        if bad:
            errs.append("syndrome 非零 %d 处" % bad)

        # ② 从矩阵读回格式信息
        ecc, mask, raw1, raw2 = _qr_read_format(qr.modules)
        if ecc != qr.ecc or mask != qr.mask:
            errs.append("格式信息读回不符（读到 %s/%d，应为 %s/%d）" % (ecc, mask, qr.ecc, qr.mask))
        if raw1 != raw2:
            errs.append("两份格式信息不一致")
        if raw1 != _qr_format_bits(qr.ecc, qr.mask):
            errs.append("格式信息 BCH 校验不过")

        # ③ 尺寸：矩阵 4v+17，PNG 边长 = (矩阵+8) × 整数模块尺寸
        if qr.size != qr.version * 4 + 17:
            errs.append("矩阵尺寸不对（%d）" % qr.size)
        png = qr_png(qr, 240)
        if png[:8] != b"\x89PNG\r\n\x1a\n":
            errs.append("PNG 魔数不对")
        pw, ph = struct.unpack(">II", png[16:24])
        total = qr.size + QR_QUIET * 2
        if pw != ph or pw % total != 0 or pw < MIN_QR_SIZE:
            errs.append("PNG 边长不对（%dx%d，总模块 %d）" % (pw, ph, total))

        # ④ 定位图形（四角+中心黑，内圈白）与时序线
        for (r0, c0) in ((0, 0), (0, qr.size - 7), (qr.size - 7, 0)):
            for (dr, dc) in ((0, 0), (0, 6), (6, 0), (6, 6), (3, 3)):
                if not qr.modules[r0 + dr][c0 + dc]:
                    errs.append("定位图形 (%d,%d) 该黑没黑" % (r0 + dr, c0 + dc))
            if qr.modules[r0 + 1][c0 + 1] or qr.modules[r0 + 5][c0 + 5]:
                errs.append("定位图形 (%d,%d) 内圈该白没白" % (r0, c0))

        # 被校正图形盖住的那几格不算（标准允许盖掉时序线）
        blocked_r, blocked_c = set(), set()
        centers = QR_ALIGN.get(qr.version, [])
        for r0 in centers:
            for c0 in centers:
                if (r0, c0) in ((6, 6), (6, qr.size - 7), (qr.size - 7, 6)):
                    continue
                if r0 == 6:
                    blocked_r.update(range(c0 - 2, c0 + 3))
                if c0 == 6:
                    blocked_c.update(range(r0 - 2, r0 + 3))
        for i in range(8, qr.size - 8):
            want = (i % 2 == 0)
            if i not in blocked_r and qr.modules[6][i] != want:
                errs.append("第 6 行时序线在第 %d 列断了" % i)
                break
        for i in range(8, qr.size - 8):
            want = (i % 2 == 0)
            if i not in blocked_c and qr.modules[i][6] != want:
                errs.append("第 6 列时序线在第 %d 行断了" % i)
                break

        if errs:
            all_ok = False
            if verbose:
                print("  [FAIL] %-42s %s" % (_clip(text, 42), "；".join(errs)))
        elif verbose:
            print("  [PASS] %-42s v%d-%s 掩码 %d 罚分 %d 矩阵 %dx%d PNG %dx%d"
                  % (_clip(text, 42), qr.version, qr.ecc, qr.mask, qr.penalty,
                     qr.size, qr.size, pw, pw))
    if verbose:
        print("  二维码自检：%s" % ("全过" if all_ok else "有问题"))
    return all_ok


def _clip(s: str, n: int) -> str:
    return s if len(s) <= n else s[:n - 1] + "…"


# ===========================================================================
# 浏览器页面（看板 / 扫码落地页 / 404）
#
# 全部手写内联 CSS，不引任何外部资源、不引 JS 框架：
# 局域网里可能没有外网，手机打开也得能看。样式只为了"手机上看得清"。
# ===========================================================================
_PAGE_CSS = """
*{box-sizing:border-box}
body{margin:0;padding:18px 14px 40px;background:#f6f3ec;color:#2c2a26;
 font:15px/1.65 -apple-system,BlinkMacSystemFont,"Segoe UI","Microsoft YaHei",sans-serif}
main{max-width:880px;margin:0 auto}
h1{font-size:19px;margin:0 0 2px;letter-spacing:.5px}
h2{font-size:14px;margin:22px 0 10px;color:#8a8378;font-weight:600}
.sub{color:#8a8378;font-size:12.5px;margin:0 0 16px}
.card{background:#fff;border:1px solid #e6e0d4;border-radius:12px;padding:13px 15px;margin:0 0 14px}
.row{display:flex;flex-wrap:wrap;gap:10px 24px}
.kv{font-size:12px;color:#8a8378;word-break:break-all}
.kv b{display:block;color:#2c2a26;font-weight:600;font-size:13.5px;margin-top:1px}
.chips{display:flex;flex-wrap:wrap;gap:9px;margin:0 0 6px}
.chip{flex:1 1 76px;background:#fff;border:1px solid #e6e0d4;border-radius:10px;padding:9px 12px}
.chip .n{font-size:19px;font-weight:700;color:#2f6f6a;line-height:1.2}
.chip .t{font-size:11.5px;color:#8a8378}
.scroll{overflow-x:auto;-webkit-overflow-scrolling:touch}
table{width:100%;border-collapse:collapse;font-size:13px;white-space:nowrap}
th,td{padding:8px 7px;text-align:left;border-bottom:1px solid #efe9dd}
th{color:#8a8378;font-weight:600;font-size:11.5px;letter-spacing:.3px}
tr:last-child td{border-bottom:none}
td.mem{white-space:normal;min-width:90px;max-width:190px;color:#5d584f}
code{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;background:#f2eee4;
 padding:1px 5px;border-radius:4px;font-size:12.5px}
a{color:#2f6f6a;text-decoration:none}
a:hover{text-decoration:underline}
.big{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:clamp(28px,10vw,40px);
 letter-spacing:.18em;font-weight:700;background:#fff;border:1px solid #e6e0d4;border-radius:14px;
 padding:18px 10px 18px 18px;text-align:center;margin:0 0 14px;
 user-select:all;-webkit-user-select:all;cursor:copy}
.qrbox{background:#fff;border:1px solid #e6e0d4;border-radius:14px;padding:12px;text-align:center;margin:0 0 14px}
.qrbox img{width:100%;max-width:320px;height:auto;image-rendering:pixelated;display:block;margin:0 auto}
.hint{color:#5d584f;font-size:13.5px;text-align:center;margin:10px 0 0;line-height:1.7}
.hint b{color:#2c2a26}
.foot{color:#a09889;font-size:11.5px;text-align:center;margin:26px 0 0;line-height:1.8}
.empty{color:#8a8378;font-size:13.5px;text-align:center;padding:14px 0}
.bad{font-size:22px;text-align:center;margin:26px 0 10px}
.fb{background:#fff;border:1px solid #e6e0d4;border-radius:10px;padding:10px 13px;margin:0 0 9px}
.fbmeta{font-size:11.5px;color:#8a8378;margin-bottom:4px;word-break:break-all}
.fbtext{font-size:14px;color:#2c2a26;white-space:pre-wrap;break-word;word-break:break-word;max-height:196px;overflow:auto}
.charts{display:flex;flex-wrap:wrap;gap:12px;margin:0 0 14px}
.chartcard{flex:1 1 320px;background:#fff;border:1px solid #e6e0d4;border-radius:12px;padding:11px 13px 8px}
.chartcard h3{font-size:12.5px;color:#5d584f;font-weight:600;margin:0 0 2px}
.chartcard .sum{font-size:20px;font-weight:700;color:#2f6f6a;line-height:1.3}
.chartcard .sum small{font-size:11px;font-weight:400;color:#8a8378;margin-left:4px}
.chartcard svg{display:block;width:100%;height:auto;margin-top:4px}
.fbview{display:flex;align-items:center;gap:8px;margin:0 0 8px}
.fbtrack{display:flex;gap:10px;overflow-x:auto;scroll-snap-type:x mandatory;-webkit-overflow-scrolling:touch;
 padding:2px 2px 8px;scrollbar-width:thin}
.fbslide{flex:0 0 82%;max-width:640px;scroll-snap-align:start;background:#fff;border:1px solid #e6e0d4;
 border-radius:12px;padding:11px 13px;min-height:96px}
.fbslide .fbmeta{font-size:11.5px;color:#8a8378;margin-bottom:5px;break-word;word-break:break-word}
.fbslide .fbtext{font-size:14px;color:#2c2a26;white-space:pre-wrap;word-break:break-word}
.fbnav{border:1px solid #d6cfc0;background:#fff;color:#2f6f6a;border-radius:9px;min-width:38px;height:36px;
 font-size:17px;line-height:1;cursor:pointer;flex:0 0 auto}
.fbnav[disabled]{opacity:.35;cursor:default}
.fbpos{font-size:12px;color:#8a8378;flex:1;text-align:center;white-space:nowrap}
@media (max-width:520px){.fbslide{flex-basis:90%}.chartcard{flex-basis:100%}}
"""


def _e(v) -> str:
    return htmllib.escape("" if v is None else str(v), quote=True)


def _local_day(ts) -> str:
    return time.strftime("%Y-%m-%d", time.localtime(int(ts or 0)))


def _private_total(conn) -> int:
    """登录使用过应用的独立账号数 = 私人港湾座数（v15）。"""
    try:
        return int(conn.execute(
            "SELECT COUNT(DISTINCT TRIM(name)) AS n FROM app_users WHERE TRIM(name) != ''"
        ).fetchone()["n"])
    except sqlite3.Error:
        return 0


def daily_growth(conn, days: int = 14) -> dict:
    """近 N 天（含今天）每日新增用户与每日写入笔记。"""
    days = max(1, min(60, int(days or 14)))
    today = time.localtime()
    labels = []
    for i in range(days - 1, -1, -1):
        labels.append(time.strftime("%Y-%m-%d", time.localtime(
            time.mktime((today.tm_year, today.tm_mon, today.tm_mday,
                         12, 0, 0, 0, 0, -1)) - i * 86400)))
    pos = {d: i for i, d in enumerate(labels)}
    first_seen = {}

    def add_first(name, ts):
        nm = str(name or "").strip()
        ts = int(ts or 0)
        if not nm or ts <= 0:
            return
        old = first_seen.get(nm)
        if old is None or ts < old:
            first_seen[nm] = ts

    try:
        for r in conn.execute(
                "SELECT name, MIN(joined) AS t FROM members "
                "WHERE TRIM(name) != '' GROUP BY name"):
            add_first(r["name"], r["t"])
    except sqlite3.Error:
        pass
    try:
        for r in conn.execute(
                "SELECT COALESCE(NULLIF(TRIM(name), ''), TRIM(phone)) AS nm, "
                "MIN(created) AS t FROM cloud_accounts GROUP BY nm"):
            add_first(r["nm"], r["t"])
    except sqlite3.Error:
        pass
    # v15：只要登录使用过应用（哪怕没进过共建港湾）就算一位用户 / 一座私人港湾
    private = [0] * days
    private_total = 0
    try:
        for r in conn.execute(
                "SELECT TRIM(name) AS nm, MIN(first_ts) AS t FROM app_users "
                "WHERE TRIM(name) != '' GROUP BY TRIM(name)"):
            add_first(r["nm"], r["t"])
            private_total += 1
            d = _local_day(r["t"])
            if d in pos:
                private[pos[d]] += 1
    except sqlite3.Error:
        pass
    users = [0] * days
    for ts in first_seen.values():
        d = _local_day(ts)
        if d in pos:
            users[pos[d]] += 1
    notes = [0] * days
    try:
        for r in conn.execute("SELECT ts FROM notes WHERE deleted = 0"):
            d = _local_day(r["ts"])
            if d in pos:
                notes[pos[d]] += 1
    except sqlite3.Error:
        pass
    return {"days": labels, "users": users, "notes": notes, "private": private,
            "users_total": sum(users), "notes_total": sum(notes),
            "private_total": private_total,
            "note": "新增用户=首次登录使用应用 / 首次进入共建港湾 / 绑定云账号的独立账号；"
                    "私人港湾=登录使用过应用的独立账号（每人一座）；写入笔记=当日新建或修改且未删除的心事"}


def _svg_growth_svg(labels: list, values: list, color: str) -> str:
    """把每日序列画成内联 SVG 折线图（占位面积 + 折线 + 点 + 轴标签）。"""
    vmax = max([int(v or 0) for v in values] + [1])
    w, h = 420, 156
    pl, pr, pt, pb = 34, 12, 12, 28
    iw, ih = w - pl - pr, h - pt - pb
    n = max(1, len(values))
    pts = []
    for i, v in enumerate(values):
        x = pl + (iw * i / max(1, n - 1))
        y = pt + ih * (1.0 - float(v) / float(vmax))
        pts.append((x, y, int(v)))
    line = " ".join("%.1f,%.1f" % (x, y) for x, y, _ in pts)
    area = ("%.1f,%.1f " % (pts[0][0], pt + ih) + line + " %.1f,%.1f" % (pts[-1][0], pt + ih)) if pts else ""
    grid = []
    for k in (0.0, 0.5, 1.0):
        gy = pt + ih * k
        gv = int(round(vmax * (1.0 - k)))
        grid.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="#e6e0d4" stroke-width="1"/>'
                    '<text x="%d" y="%.1f" font-size="9" fill="#8a8378" text-anchor="end">%d</text>'
                    % (pl, gy, w - pr, gy, pl - 5, gy + 3, gv))
    dots = "".join('<circle cx="%.1f" cy="%.1f" r="2.4" fill="%s"><title>%s：%d</title></circle>'
                   % (x, y, color, _e(labels[i] if i < len(labels) else ""), v)
                   for i, (x, y, v) in enumerate(pts))
    xlabels = []
    if labels:
        for idx in sorted({0, len(labels) // 2, len(labels) - 1}):
            x = pl + iw * idx / max(1, len(labels) - 1)
            anchor = "start" if idx == 0 else ("end" if idx == len(labels) - 1 else "middle")
            xlabels.append('<text x="%.1f" y="%d" font-size="9" fill="#8a8378" text-anchor="%s">%s</text>'
                           % (x, h - 8, anchor, _e(str(labels[idx])[5:])))
    return ('<svg viewBox="0 0 %d %d" role="img" aria-label="近 %d 天曲线">'
            '<polygon points="%s" fill="%s" fill-opacity="0.10"/>%s'
            '<polyline points="%s" fill="none" stroke="%s" stroke-width="2.4" stroke-linejoin="round" stroke-linecap="round"/>%s%s</svg>'
            % (w, h, n, area, color, "".join(grid), line, color, dots, "".join(xlabels)))


def page_shell(title: str, body: str, foot: str = "") -> str:
    foot_html = ('<p class="foot">%s</p>' % foot) if foot else ""
    return (
        '<!DOCTYPE html>\n<html lang="zh-CN">\n<head>\n'
        '<meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        "<title>%s</title>\n<style>%s</style>\n</head>\n<body>\n<main>\n%s\n%s\n</main>\n</body>\n</html>\n"
        % (_e(title), _PAGE_CSS, body, foot_html)
    )


def gate_page(wrong: bool = False, sharecode: str = "") -> str:
    """没有口令访问 `/` 时的说明页。

    以前这里回 404（"装不存在"），玩家点看板链接看到 404，会以为是自己把云服务关了。
    看板仍然不泄露任何数据 —— 只是把"需要口令"说清楚，并告诉玩家：
    游戏同步不看这一页，/health 能通就说明云端在线。
    """
    tip = ("刚才的口令不对。看板链接里 <code>k=</code> 后面要跟这台服务器的访问口令。"
           if wrong else
           "这一页是服务器看板，受访问口令保护 —— 链接里少了 <code>k=口令</code>。")
    hidden = ('<input type="hidden" name="sharecode" value="%s">' % _e(sharecode)) \
        if sharecode else ""
    health_href = "/health" + (("?sharecode=" + _e(sharecode)) if sharecode else "")
    body = """
<h1>记忆港湾 · 需要访问口令</h1>
<p class="sub">这台服务器在线 —— 看到这一页（或 404）<b>不代表云服务没开</b>。</p>

<div class="card">
<p style="margin:0 0 10px">%s</p>
<form method="get" action="/" style="display:flex;gap:8px;flex-wrap:wrap;margin:10px 0 4px">
%s
<input name="k" type="password" placeholder="访问口令" autocomplete="off"
 style="flex:1 1 150px;min-height:40px;padding:0 10px;border:1px solid #d6cfc0;border-radius:9px;font-size:15px">
<button type="submit" style="min-height:40px;padding:0 16px;border:0;border-radius:9px;background:#2f6f6a;color:#fff;font-size:15px">查看看板</button>
</form>
<p class="hint" style="text-align:left;margin-top:8px">也可以直接在浏览器地址栏的链接后面加上
<code>&amp;k=口令</code> 再回车。</p>
</div>

<div class="card">
<p style="margin:0 0 6px"><b>只是来同步心事的玩家？</b></p>
<p style="margin:0;color:#5d584f">游戏里填服务器地址时<b>不用带口令</b> —— 能不能连上，打开
<a href="%s">/health</a> 看：返回 <code>{"ok": true ...}</code> 就说明云端在线。
看板口令只用来在浏览器里看服务器状态，和游戏同步是两回事。</p>
</div>

<p class="foot">看板里只有服务器状态和城市的数量 / 代号，没有任何心事原文。</p>
""" % (tip, hidden, health_href)
    return page_shell("记忆港湾 · 需要访问口令", body)


def dashboard_page(cities: list, totals: dict, host: str, feedback=None,
                   growth=None) -> str:
    """看板：服务器状态 + 城市表 + 近 14 天增长曲线 + 可滑动反馈区。"""
    up = human_uptime(time.time() - START_TIME)
    size = db_size()
    growth = growth or {"days": [], "users": [], "notes": [], "private": [],
                        "users_total": 0, "notes_total": 0, "private_total": 0}
    rows = []
    for c in cities:
        members = c["members"]
        names = "、".join(members[:3]) + ("…" if len(members) > 3 else "")
        rows.append(
            "<tr>"
            '<td><a href="/j?c=%s"><code>%s</code></a></td>'
            "<td>%s</td>"
            '<td class="mem">%s</td>'
            "<td>%d</td><td>%d</td><td>%s</td>"
            '<td><a href="/j?c=%s">看这座城 ›</a></td>'
            "</tr>" % (
                _e(c["code"]), _e(c["code"]), _e(c["name"]),
                (_e(names) if names else "—"),
                c["notes"], c["cells"], _e(human_time(c["last"])),
                _e(c["code"]),
            )
        )
    table = (
        '<div class="card scroll"><table>\n'
        "<thead><tr><th>代号</th><th>城名</th><th>成员</th>"
        "<th>心事</th><th>占用格</th><th>最后活动</th><th></th></tr></thead>\n"
        "<tbody>\n%s\n</tbody></table></div>" % "\n".join(rows)
    )
    if not cities:
        table = ('<div class="card empty">还没有港湾。打开游戏「共建港湾 → 新建一座」，'
                 "或者 <code>POST /create</code> 开一座。</div>")

    charts_html = (
        '<div class="charts">'
        '<div class="chartcard"><h3>每日新增用户（近 %d 天）</h3>'
        '<div class="sum">%d<small>人</small></div>%s</div>'
        '<div class="chartcard"><h3>每日新增私人港湾（登录使用应用，近 %d 天）</h3>'
        '<div class="sum">%d<small>座</small></div>%s</div>'
        '<div class="chartcard"><h3>每日写入笔记（近 %d 天）</h3>'
        '<div class="sum">%d<small>条</small></div>%s</div>'
        '</div>'
        '<p class="hint" style="text-align:left;margin:-8px 0 12px;font-size:11.5px;color:#8a8378">%s</p>'
        % (len(growth.get("days", [])), int(growth.get("users_total", 0)),
           _svg_growth_svg(growth.get("days", []), growth.get("users", []), "#2f6f6a"),
           len(growth.get("days", [])), int(growth.get("private_total", 0)),
           _svg_growth_svg(growth.get("days", []), growth.get("private", []), "#5f7fbf"),
           len(growth.get("days", [])), int(growth.get("notes_total", 0)),
           _svg_growth_svg(growth.get("days", []), growth.get("notes", []), "#c9822e"),
           _e(growth.get("note", "")))
    )

    fb_list = feedback or []
    fb_slides = []
    for f in fb_list:
        who = f.get("name") or "匿名"
        hb = ("　·　港湾「%s」" % _e(f.get("harbor"))) if f.get("harbor") else ""
        fc = ("（%s）" % _e(f.get("code"))) if f.get("code") else ""
        ct = ("　·　联系：%s" % _e(f.get("contact"))) if f.get("contact") else ""
        pf = ("　·　%s v%s" % (_e(f.get("platform", "")), _e(f.get("version", "")))) \
            if f.get("platform") else ""
        km = {"profile": "个人页·给作者反馈", "leave": "离开港湾",
              "leave_private": "离开私人港湾", "leave_shared": "离开共建港湾",
              "roadshow": "路演体验反馈", "demo": "体验版反馈", "self-test": "自测"}
        kk = km.get(str(f.get("kind", "")), str(f.get("kind", "")))
        ktag = ("　·　【%s】" % _e(kk)) if kk else ""
        fb_slides.append(
            '<div class="fbslide"><div class="fbmeta">#%d · %s · %s%s%s%s%s%s</div>'
            '<div class="fbtext">%s</div></div>' % (
                int(f.get("id", 0)), _e(human_time(int(f.get("ts", 0)))),
                _e(who), ktag, hb, fc, ct, pf, _e(f.get("text", ""))))
    if fb_slides:
        fb_html = (
            '<div class="fbview">'
            '<button class="fbnav" id="fbPrev" type="button" aria-label="上一条">‹</button>'
            '<div class="fbtrack" id="fbTrack">%s</div>'
            '<button class="fbnav" id="fbNext" type="button" aria-label="下一条">›</button>'
            '</div>'
            '<div class="fbpos" id="fbPos">第 1 / %d 条 · 左右滑动查看</div>'
            '<script>(function(){var t=document.getElementById("fbTrack");'
            'if(!t)return;var slides=t.querySelectorAll(".fbslide");'
            'var prev=document.getElementById("fbPrev"),next=document.getElementById("fbNext"),'
            'pos=document.getElementById("fbPos");if(!slides.length)return;'
            'function idx(){var l=t.scrollLeft,w=slides[0].offsetWidth+10;return Math.max(0,Math.min(slides.length-1,Math.round(l/w)));}'
            'function upd(){var i=idx();if(pos)pos.textContent="第 "+(i+1)+" / "+slides.length+" 条 · 左右滑动查看";'
            'if(prev)prev.disabled=i<=0;if(next)next.disabled=i>=slides.length-1;}'
            'function go(d){var i=Math.max(0,Math.min(slides.length-1,idx()+d));'
            't.scrollTo({left:i*(slides[0].offsetWidth+10),behavior:"smooth"});}'
            'if(prev)prev.onclick=function(){go(-1)};if(next)next.onclick=function(){go(1)};'
            't.addEventListener("scroll",function(){window.clearTimeout(t._t);t._t=setTimeout(upd,60)},{passive:true});'
            'window.addEventListener("resize",upd);upd();})();</script>' % ("".join(fb_slides), len(fb_slides))
        )
    else:
        fb_html = '<div class="card empty">还没有收到反馈。</div>'

    body = """
<h1>记忆港湾 · 服务器看板</h1>
<p class="sub">这台机器上跑着的服务，以及它里面的东西。</p>

<div class="card"><div class="row">
  <div class="kv">版本<b>v%s（%s）</b></div>
  <div class="kv">监听地址<b>%s:%d</b></div>
  <div class="kv">你在用<b>http://%s</b></div>
  <div class="kv">已运行<b>%s</b></div>
  <div class="kv">数据文件<b>%s</b></div>
  <div class="kv">文件大小<b>%s</b></div>
  <div class="kv">现在<b>%s</b></div>
</div></div>

<div class="chips">
  <div class="chip"><div class="n">%d</div><div class="t">共建港湾</div></div>
  <div class="chip"><div class="n">%d</div><div class="t">成员</div></div>
  <div class="chip"><div class="n">%d</div><div class="t">心事</div></div>
  <div class="chip"><div class="n">%d</div><div class="t">占用格</div></div>
  <div class="chip"><div class="n">%d</div><div class="t">私人港湾（登录用户）</div></div>
</div>

<h2>增长趋势</h2>
%s

<h2>港湾一览</h2>
%s

<h2>用户反馈（%d）</h2>
%s

<p class="foot">数据就在 harbor.db：备份 = 停掉服务后拷它（不关服务就把它和 harbor.db-wal 一起拷）<br>
<a href="/stats.json">/stats.json</a> · <a href="/health">/health</a> ·
刷新本页看最新状态</p>
""" % (
        _e(VERSION), _e(APP), _e(LISTEN_HOST), LISTEN_PORT, _e(host), _e(up),
        _e(DB_PATH), _e(human_bytes(size)), _e(human_time(now())),
        totals["cities"], totals["members"], totals["notes"], totals["cells"],
        int(growth.get("private_total", 0)),
        charts_html, table, len(fb_list), fb_html,
    )
    return body

SHOWCASE_MOOD_NAMES = ["平静", "喜悦", "期待", "忧伤", "愤怒", "孤独", "思念", "中性"]
SHOWCASE_MOOD_COLORS = ["#a8cfc2", "#f7c96b", "#93c7ec", "#8b9bc0",
                        "#d98b78", "#aeb3ba", "#c0a3d0", "#e3d5b8"]
SHOWCASE_WARM = {
    0: "有些日子没发生什么大事，你安安静静坐了一会儿，这本身就值得记下来。",
    1: "开心的时候写得快，像手也急着把这份好日子按住不让它溜走。",
    2: "期待是最轻的一种重量，事情还没来，心里已经先亮了一下。",
    3: "忧伤的日子不用写得漂亮，你把它放在这里，它就有地方待了。",
    4: "生气是实在的力气，说明有东西对你很重要。它值得被认真写上几行。",
    5: "写下的字不会陪你说话，但它们记得你来过，这就不是完全一个人。",
    6: "想念一个人，是把他从很远的地方轻轻叫回来，在心里坐一会儿。",
    7: "有些笔记说不清是什么心情，只是那天想写点什么。这也算一种诚实。",
}


def showcase_missing_page() -> str:
    return page_shell("分享链接失效了", '<div class="card empty" style="text-align:center">'
                      "没有找到这份港湾年报分享 —— 链接可能抄漏了，或者服务器已经换过数据。<br>"
                      "回游戏里让好友重新点一次「分享 3D 城」吧。</div>")


def showcase_page(d: dict) -> str:
    """年报 3D 城观赏页（v21）：把一整年的统计 + 一座能转着看的 3D 小城装进一张网页。
    · 顶上是全年统计：多少篇心事、几种心情颜色、最早 / 最晚几点写下；
    · 中间是 canvas 画的立体小城：房子有墙 / 窗 / 屋顶、道路、湖水、树，拖动旋转、缩放；
    · 下面是每种心情颜色多少篇 + 一句暖心的话。纯内联、不引任何外部资源。"""
    notes = d.get("notes") or []
    paints = d.get("paints") or []
    water = d.get("water") or []
    stats = d.get("stats") if isinstance(d.get("stats"), dict) else {}
    cityn = str(d.get("city") or "港湾")
    owner = str(d.get("owner") or "")
    yr = int(d.get("year") or 0)
    total = int(stats.get("total") or len(notes))
    colors_n = int(stats.get("colors") or len({int(it.get("m", 7)) for it in notes
                                                if isinstance(it, dict)}))
    e_hm = str(stats.get("earliest_hm") or "")
    l_hm = str(stats.get("latest_hm") or "")
    moods_raw = stats.get("moods") if isinstance(stats.get("moods"), list) else []
    moods = []
    if moods_raw:
        for it in moods_raw:
            if isinstance(it, dict):
                moods.append((int(it.get("m") or 0) % 8, int(it.get("c") or 0)))
    else:
        cnt = {}
        for it in notes:
            if isinstance(it, dict):
                mm = int(it.get("m") or 0) % 8
                cnt[mm] = cnt.get(mm, 0) + 1
        moods = sorted(cnt.items(), key=lambda kv: (-kv[1], kv[0]))
    title = ("%s 的 %s 年报" % (owner, str(yr))) if yr else ("%s 的 3D 港湾" % (owner or cityn))
    if owner:
        head_line = "%s 的 3D 港湾" % owner
    else:
        head_line = "%s 的 3D 港湾" % cityn
    kicker = "记忆港湾 · %s年报" % ((str(yr) + " ") if yr else "")
    sub_bits = [cityn, "共 %d 篇心事" % total, "%d 种心情颜色" % colors_n]
    if e_hm and l_hm:
        sub_bits.append("最早 %s 写下 · 最晚 %s 写下" % (e_hm, l_hm))
    sub_line = " · ".join(sub_bits)

    mood_cards = []
    for mm, cc in moods:
        nm = SHOWCASE_MOOD_NAMES[mm]
        col = SHOWCASE_MOOD_COLORS[mm]
        warm = SHOWCASE_WARM.get(mm, "这一年辛苦了。")
        mood_cards.append(
            '<div class="mcard" style="border-left-color:%s">'
            '<div class="mhead"><span class="mdot" style="background:%s"></span>'
            '<b>%s</b><span class="mcnt">%d 篇</span></div>'
            '<p class="mwarm">%s</p></div>' % (
                _e(col), _e(col), _e(nm), cc, _e(warm)))
    moods_html = "\n".join(mood_cards) if mood_cards else \
        '<div class="mcard"><p class="mwarm">这一年还没有写下心事。</p></div>'

    raw_notes = []
    for it in notes:
        if isinstance(it, dict):
            raw_notes.append([int(it.get("x", 0)), int(it.get("z", 0)),
                              int(it.get("m", 7)) % 8, int(it.get("p", 0))])
    raw_paints = []
    for it in paints:
        if isinstance(it, (list, tuple)) and len(it) >= 3:
            raw_paints.append([int(it[0]), int(it[1]), str(it[2])])
    raw_water = []
    for it in water:
        if isinstance(it, (list, tuple)) and len(it) >= 2:
            raw_water.append([int(it[0]), int(it[1])])
    payload = json.dumps({"notes": raw_notes, "paints": raw_paints, "water": raw_water,
                          "names": SHOWCASE_MOOD_NAMES, "colors": SHOWCASE_MOOD_COLORS},
                         ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")

    html = r'''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>__TITLE__</title>
<style>
*{box-sizing:border-box}
html,body{margin:0;padding:0}
body{background:linear-gradient(180deg,#eef4f6 0%,#f8f3e7 46%,#f6f0e2 100%);min-height:100vh;
  color:#2f3a35;font-family:"LXGW WenKai","PingFang SC","Hiragino Sans GB","Microsoft YaHei",sans-serif;
  -webkit-font-smoothing:antialiased}
.wrap{max-width:860px;margin:0 auto;padding:18px 14px 34px}
.kicker{text-align:center;font-size:12px;letter-spacing:2px;color:#8a7f68;margin-bottom:6px}
h1{text-align:center;font-size:26px;margin:0 0 6px;font-weight:700;color:#2c3832}
.sub{text-align:center;font-size:13px;color:#7a7568;margin:0 0 14px;line-height:1.6}
.stage{position:relative;width:100%;height:min(66vh,560px);min-height:340px;border-radius:16px;
  overflow:hidden;background:linear-gradient(#e6f0f4 0%,#eef3ea 55%,#f4ecd9 100%);
  box-shadow:0 14px 36px rgba(60,48,28,.18);touch-action:none;cursor:grab}
.stage.drag{cursor:grabbing}
#cv{display:block;width:100%;height:100%}
.hint{position:absolute;left:0;right:0;bottom:8px;text-align:center;font-size:12px;color:#6f6a5c;
  pointer-events:none;text-shadow:0 1px 0 rgba(255,255,255,.7)}
.panel{margin-top:18px;background:rgba(255,253,247,.86);border:1px solid #e7dfcd;border-radius:16px;
  padding:16px 16px 10px;box-shadow:0 8px 22px rgba(70,55,30,.08)}
.panel h2{font-size:16px;margin:0 0 12px;color:#3a443d;font-weight:700}
.mgr{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:10px}
.mcard{border-left:5px solid #a8cfc2;background:#fffdf8;border-radius:10px;padding:10px 12px}
.mhead{display:flex;align-items:center;gap:8px;margin-bottom:6px}
.mdot{width:14px;height:14px;border-radius:4px;display:inline-block}
.mhead b{font-size:16px}
.mcnt{margin-left:auto;font-size:13px;color:#6f6a5c}
.mwarm{margin:0;font-size:13.5px;line-height:1.7;color:#5d584c}
.foot{text-align:center;color:#8a8378;font-size:12.5px;line-height:1.8;margin-top:18px}
.foot b{color:#5f6f64}
@media (max-width:520px){h1{font-size:22px}.stage{height:56vh;min-height:300px}.wrap{padding:14px 10px 26px}}
</style>
</head>
<body>
<div class="wrap">
  <div class="kicker">__KICKER__</div>
  <h1>__HEAD__</h1>
  <p class="sub">__SUB__</p>
  <div class="stage" id="stage">
    <canvas id="cv"></canvas>
    <div class="hint" id="hint">按住拖动旋转 · 双指 / 滚轮缩放</div>
  </div>
  <section class="panel">
    <h2>这一年的心情颜色</h2>
    <div class="mgr">__MOODS__</div>
  </section>
  <p class="foot">这座城由 <b>__TOTAL__</b> 条心事组成，每一栋是一段被认真写下来的日子。<br>
  想写下自己的？在「记忆港湾」里登录，就能拥有一座只属于你的港湾。</p>
</div>
<script>window.__SHOW__ = __DATA__;</script>
<script>
(function(){
  var D = window.__SHOW__ || {notes:[], paints:[], water:[]};
  var notes = D.notes || [], paints = D.paints || [], water = D.water || [];
  var COLORS = D.colors || ["#a8cfc2","#f7c96b","#93c7ec","#8b9bc0","#d98b78","#aeb3ba","#c0a3d0","#e3d5b8"];
  var cv = document.getElementById("cv"), stage = document.getElementById("stage");
  var hint = document.getElementById("hint");
  var ctx = cv.getContext("2d");
  var W = 0, H = 0, DPR = 1;
  // ---------- 城市数据整理 ----------
  var cells = {};            // "x,z" -> {x,z,m,layers,p}
  var i, k;
  var minx = 1e9, maxx = -1e9, minz = 1e9, maxz = -1e9;
  function ext(x, z) {
    if (x < minx) minx = x; if (x > maxx) maxx = x;
    if (z < minz) minz = z; if (z > maxz) maxz = z;
  }
  for (i = 0; i < notes.length; i++) {
    var q = notes[i];
    k = q[0] + "," + q[1];
    if (!cells[k]) { cells[k] = {x: q[0], z: q[1], m: q[2], layers: 1}; }
    else { cells[k].layers += 1; }
    ext(q[0], q[1]);
  }
  for (i = 0; i < paints.length; i++) { ext(paints[i][0], paints[i][1]); }
  for (i = 0; i < water.length; i++) { ext(water[i][0], water[i][1]); }
  if (minx > maxx) { minx = -6; maxx = 6; minz = -6; maxz = 6; }
  var cx = (minx + maxx) / 2, cz = (minz + maxz) / 2;
  var span = Math.max(maxx - minx, maxz - minz) + 8;
  var R = Math.max(6, Math.min(15, Math.ceil(span / 2) + 1));
  var paintMap = {}, waterMap = {};
  for (i = 0; i < paints.length; i++) { paintMap[paints[i][0] + "," + paints[i][1]] = paints[i][2]; }
  for (i = 0; i < water.length; i++) { waterMap[water[i][0] + "," + water[i][1]] = 1; }
  var boxes = [];
  for (k in cells) {
    if (!cells.hasOwnProperty(k)) continue;
    var it = cells[k];
    boxes.push({x: it.x - cx + 0.5, z: it.z - cz + 0.5, layers: it.layers, m: it.m,
      h: 0.78 + 0.5 * (it.layers - 1) + seed(it.x, it.z) * 0.14});
  }
  // 树 / 灌木（空地上按坐标哈希决定，和房子、路、水错开）
  var greens = [];
  var greenCols = ["#7fae72", "#6f9f64", "#8ebd7e", "#5f8f58"];
  for (var gx = -R; gx <= R; gx++) {
    for (var gz = -R; gz <= R; gz++) {
      if (gx * gx + gz * gz > (R + 0.4) * (R + 0.4)) continue;
      var kk = gx + "," + gz;
      if (cells[kk] || paintMap[kk] || waterMap[kk]) continue;
      var hs = seed(gx * 3 + 1, gz * 5 + 2);
      if (hs < 0.10) {
        greens.push({x: gx - cx + 0.5, z: gz - cz + 0.5, kind: 2, h: 0.62 + seed(gx, gz + 9) * 0.42,
          c: greenCols[(gx * 7 + gz * 11 + 400) % greenCols.length]});
      } else if (hs < 0.17) {
        greens.push({x: gx - cx + 0.5 + (seed(gx + 4, gz) - 0.5) * 0.3,
          z: gz - cz + 0.5 + (seed(gx, gz + 4) - 0.5) * 0.3, kind: 1,
          h: 0.26 + seed(gx + 2, gz + 2) * 0.12, c: greenCols[(gx + gz + 40) % greenCols.length]});
      }
    }
  }
  // ---------- 相机 ----------
  var yaw = -0.62, pitch = 0.92, zoom = 1.0, autoRot = true, lastAct = 0;
  var focal = 700, camDist = 20;
  function seed(a, b) {
    var s = Math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
    return s - Math.floor(s);
  }
  function resize() {
    var r = stage.getBoundingClientRect();
    DPR = Math.min(2, window.devicePixelRatio || 1);
    W = Math.max(2, r.width); H = Math.max(2, r.height);
    cv.width = Math.round(W * DPR); cv.height = Math.round(H * DPR);
    ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
  }
  function tint(hex, f, mixR, mixG, mixB, mixA) {
    var r = parseInt(hex.substr(1, 2), 16), g = parseInt(hex.substr(3, 2), 16), b = parseInt(hex.substr(5, 2), 16);
    r *= f; g *= f; b *= f;
    if (mixA) { r = r * (1 - mixA) + mixR * mixA; g = g * (1 - mixA) + mixG * mixA; b = b * (1 - mixA) + mixB * mixA; }
    r = Math.max(0, Math.min(255, Math.round(r)));
    g = Math.max(0, Math.min(255, Math.round(g)));
    b = Math.max(0, Math.min(255, Math.round(b)));
    return "rgb(" + r + "," + g + "," + b + ")";
  }
  function cam(p) {
    var cyv = Math.cos(yaw), syv = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch);
    var x1 = p[0] * cyv - p[2] * syv;
    var z1 = p[0] * syv + p[2] * cyv;
    var up = p[1] * cp - z1 * sp;
    var dep = p[1] * sp + z1 * cp + camDist;
    var zc = Math.max(0.6, dep);
    var sc = focal * zoom / zc;
    return [W * 0.5 + x1 * sc, H * 0.54 - (up - 0.2) * sc, dep, sc];
  }
  function depthKey(x, z) {
    var cyv = Math.cos(yaw), syv = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch);
    var z1 = x * syv + z * cyv;
    return z1 * cp;
  }
  function poly(pts, fill, stroke, lw) {
    ctx.beginPath();
    ctx.moveTo(pts[0][0], pts[0][1]);
    for (var j = 1; j < pts.length; j++) ctx.lineTo(pts[j][0], pts[j][1]);
    ctx.closePath();
    if (fill) { ctx.fillStyle = fill; ctx.fill(); }
    if (stroke) { ctx.strokeStyle = stroke; ctx.lineWidth = lw || 1; ctx.stroke(); }
  }
  function quad3(a, b, c, d, fill, stroke, lw) {
    poly([cam(a), cam(b), cam(c), cam(d)], fill, stroke, lw);
  }
  // 在墙面（O + U*u + V*v）上画一小块窗
  function win3(O, U, V, u0, u1, v0, v1, fill) {
    var a = [O[0]+U[0]*u0+V[0]*v0, O[1]+U[1]*u0+V[1]*v0, O[2]+U[2]*u0+V[2]*v0];
    var b = [O[0]+U[0]*u1+V[0]*v0, O[1]+U[1]*u1+V[1]*v0, O[2]+U[2]*u1+V[2]*v0];
    var c = [O[0]+U[0]*u1+V[0]*v1, O[1]+U[1]*u1+V[1]*v1, O[2]+U[2]*u1+V[2]*v1];
    var d = [O[0]+U[0]*u0+V[0]*v1, O[1]+U[1]*u0+V[1]*v1, O[2]+U[2]*u0+V[1]*v1];
    quad3(a, b, c, d, fill, null, 0);
  }
  function drawHouse(o) {
    var x0 = o.x - 0.36, x1 = o.x + 0.36, z0 = o.z - 0.36, z1 = o.z + 0.36;
    var h = o.h, base = COLORS[o.m % 8];
    // 影子
    var sh = [cam([x0 - 0.1, 0.005, z0 - 0.12]), cam([x1 + 0.22, 0.005, z0 - 0.08]),
              cam([x1 + 0.30, 0.005, z1 + 0.18]), cam([x0 - 0.02, 0.005, z1 + 0.14])];
    poly(sh, "rgba(60,52,38,.16)", null, 0);
    // 四面墙（前后左右都画、深浅区分朝向）
    var walls = [
      {O:[x0,0,z1], U:[0,0,-0.72], V:[0,h,0], f:0.86, sh:0.02},   // 南面（朝 +z）
      {O:[x1,0,z0], U:[0,0,0.72], V:[0,h,0], f:0.78, sh:0.05},    // 东
      {O:[x1,0,z1], U:[-0.72,0,0], V:[0,h,0], f:0.72, sh:0.06},   // 北
      {O:[x0,0,z0], U:[0,0,0.72], V:[0,h,0], f:0.92, sh:0.01}     // 西
    ];
    walls.sort(function(A, B){
      return depthKey((A.O[0] + A.O[0] + A.U[0]) / 2, (A.O[2] + A.O[2] + A.U[2]) / 2) -
             depthKey((B.O[0] + B.O[0] + B.U[0]) / 2, (B.O[2] + B.O[2] + B.U[2]) / 2);
    });
    for (var wi = 0; wi < walls.length; wi++) {
      var wl = walls[wi];
      var P0 = wl.O, P1 = [wl.O[0]+wl.U[0], wl.O[1], wl.O[2]+wl.U[2]];
      var P2 = [P1[0], h, P1[2]], P3 = [P0[0], h, P0[2]];
      var wcol = tint(base, wl.f, 226, 212, 190, 0.22);
      quad3(P0, P1, P2, P3, wcol, "rgba(70,58,42,.18)", 1);
      // 窗：每层 2 扇；最底层中间留门的位置
      for (var fl = 0; fl < Math.min(o.layers, 6); fl++) {
        var v0 = (fl + 0.30) / Math.max(1, Math.min(o.layers, 6));
        var v1 = (fl + 0.72) / Math.max(1, Math.min(o.layers, 6));
        var uc = [[0.16, 0.40], [0.60, 0.84]];
        for (var wj = 0; wj < 2; wj++) {
          var u0 = uc[wj][0], u1 = uc[wj][1];
          if (fl === 0 && wj === 1 && (wi === 0 || wi === 3)) {
            // 门（暖色小门）
            win3(P0, wl.U, wl.V, 0.40, 0.60, 0.0, 0.55, tint("#b9814f", 1.0, 0, 0, 0, 0));
          } else {
            win3(P0, wl.U, wl.V, u0, u1, v0, v1, "rgba(255,238,176,.95)");
          }
        }
      }
      // 楼层线
      for (var fj = 1; fj < o.layers; fj++) {
        var vv = fj / o.layers;
        var la = [P0[0], h * vv, P0[2]], lb = [P1[0], h * vv, P1[2]];
        var pa = cam(la), pb = cam(lb);
        ctx.beginPath(); ctx.moveTo(pa[0], pa[1]); ctx.lineTo(pb[0], pb[1]);
        ctx.strokeStyle = "rgba(60,48,32,.16)"; ctx.lineWidth = 1; ctx.stroke();
      }
    }
    // 屋顶
    var roofCol = tint(base, 0.74, 196, 96, 70, 0.42);
    var ry = h, rh = 0.34 + 0.16 * Math.min(3, o.layers - 1);
    if (o.layers >= 3) {
      // 高楼：四坡尖顶
      var apex = [o.x, ry + rh + 0.12, o.z];
      var cs = [[x0, ry, z0], [x1, ry, z0], [x1, ry, z1], [x0, ry, z1]];
      for (var fi = 0; fi < 4; fi++) {
        var A = cs[fi], B = cs[(fi + 1) % 4];
        var tri = [cam(A), cam(B), cam(apex)];
        poly(tri, tint(roofCol, 0.9 + fi * 0.04, 0, 0, 0, 0), "rgba(60,40,30,.22)", 1);
      }
    } else {
      // 人字屋顶：屋脊沿 x 方向
      var r1 = [x0 - 0.06, ry + rh * 0.55, o.z], r2 = [x1 + 0.06, ry + rh * 0.55, o.z];
      // 两个坡面
      quad3([x0 - 0.05, ry, z1 + 0.05], [x1 + 0.05, ry, z1 + 0.05], r2, r1,
            tint(roofCol, 1.0, 0, 0, 0, 0), "rgba(60,40,30,.22)", 1);
      quad3([x1 + 0.05, ry, z0 - 0.05], [x0 - 0.05, ry, z0 - 0.05], r1, r2,
            tint(roofCol, 0.84, 0, 0, 0, 0), "rgba(60,40,30,.22)", 1);
      // 山墙三角
      poly([cam([x1 + 0.05, ry, z1 + 0.05]), cam([x1 + 0.05, ry, z0 - 0.05]), cam(r2)],
           tint(base, 0.80, 226, 212, 190, 0.22), "rgba(60,40,30,.16)", 1);
      poly([cam([x0 - 0.05, ry, z0 - 0.05]), cam([x0 - 0.05, ry, z1 + 0.05]), cam(r1)],
           tint(base, 0.88, 226, 212, 190, 0.22), "rgba(60,40,30,.16)", 1);
    }
  }
  function drawTree(o) {
    var x = o.x, z = o.z;
    // 影子
    poly([cam([x - 0.22, 0.004, z - 0.18]), cam([x + 0.24, 0.004, z - 0.14]),
          cam([x + 0.22, 0.004, z + 0.20]), cam([x - 0.20, 0.004, z + 0.18])],
         "rgba(50,60,40,.13)", null, 0);
    if (o.kind === 1) {
      // 灌木：两三层圆团
      var bs = [[0.19, 0.15, "#6f9f64"], [0.13, 0.24, "#8ebd7e"], [0.09, 0.31, "#7fae72"]];
      for (var bi = 0; bi < bs.length; bi++) {
        var bx = bs[bi][0], by = bs[bi][1];
        var ring = [];
        for (var ai = 0; ai < 8; ai++) {
          var ang = ai * Math.PI / 4;
          ring.push(cam([x + Math.cos(ang) * bx, by, z + Math.sin(ang) * bx]));
        }
        poly(ring, bs[bi][2], "rgba(40,60,35,.20)", 1);
      }
      return;
    }
    // 树：树干 + 三层锥形树冠
    var trunk = 0.28;
    quad3([x - 0.05, 0, z - 0.05], [x + 0.05, 0, z - 0.05], [x + 0.05, trunk, z - 0.05], [x - 0.05, trunk, z - 0.05], "#8a6a4b", null, 0);
    quad3([x - 0.05, 0, z + 0.05], [x + 0.05, 0, z + 0.05], [x + 0.05, trunk, z + 0.05], [x - 0.05, trunk, z + 0.05], "#7b5c42", null, 0);
    var h = o.h;
    var layers = [[0.34, 0.42, 0.44, "#6f9f64"], [0.28, 0.46, 0.60, "#7fae72"], [0.21, 0.46, 0.78, "#8ebd7e"]];
    for (var li = layers.length - 1; li >= 0; li--) {
      var lr = layers[li][0], lb = layers[li][1] * h * 1.6 + trunk * 0.55, lt = layers[li][2] * h * 1.6 + trunk * 0.55;
      var top = cam([x, lb + (lt - lb), z]);
      var pts = [];
      for (var ai2 = 0; ai2 < 6; ai2++) {
        var a2 = ai2 * Math.PI / 3 + yaw * 0.0;
        pts.push(cam([x + Math.cos(a2) * lr * (0.8 + 0.3 * h), lb, z + Math.sin(a2) * lr * (0.8 + 0.3 * h)]));
      }
      for (var si = 0; si < 6; si++) {
        var pA = pts[si], pB = pts[(si + 1) % 6];
        poly([pA, pB, top], li % 2 === 0 ? layers[li][3] : tint(layers[li][3], 0.9, 0, 0, 0, 0),
             "rgba(40,60,35,.16)", 1);
      }
    }
  }
  function render(now) {
    if (!W || !H) resize();
    camDist = R * 2.65 / Math.max(0.55, zoom);
    focal = Math.min(W, H * 1.35) * 1.15;
    if (autoRot && now - lastAct > 2600) yaw += 0.0035;
    // 背景
    var bg = ctx.createLinearGradient(0, 0, 0, H);
    bg.addColorStop(0, "#e3eef3"); bg.addColorStop(0.52, "#edf2e7"); bg.addColorStop(1, "#f6eedc");
    ctx.fillStyle = bg; ctx.fillRect(0, 0, W, H);
    // 云（固定，纯装饰）
    ctx.fillStyle = "rgba(255,255,255,.55)";
    cloud(W * 0.16, H * 0.13, 1.0); cloud(W * 0.78, H * 0.20, 0.8); cloud(W * 0.52, H * 0.08, 0.65);
    // 岛屿底座（比格子大一圈的纸色台面）
    var rr = R + 1.15;
    quad3([-rr, -0.12, -rr], [rr, -0.12, -rr], [rr, -0.12, rr], [-rr, -0.12, rr], "#e9dfc7", "rgba(150,130,95,.35)", 1);
    // 地砖 + 水 + 路
    var tiles = [];
    for (var gx = -R; gx <= R; gx++) {
      for (var gz = -R; gz <= R; gz++) {
        var kk = gx + "," + gz;
        var distc = Math.sqrt((gx) * (gx) + (gz) * (gz));
        if (distc > R + 0.4) continue;
        tiles.push([gx, gz, depthKey(gx, gz)]);
      }
    }
    tiles.sort(function(A, B){ return A[2] - B[2]; });
    for (var ti = 0; ti < tiles.length; ti++) {
      var gx2 = tiles[ti][0], gz2 = tiles[ti][1];
      var wx = gx2 - Math.round(cx) - 0.5, wz = gz2 - 0 + 0.0;
      // 世界坐标直接用 gx - cx：为与房子 (it.x - cx + 0.5) 对齐，格子中心 = gx - cx + 0.5
      var x0 = gx2 - cx + 0.0, z0 = gz2 - cz + 0.0;
      var kk2 = gx2 + "," + gz2;
      var fill;
      if (waterMap[kk2]) {
        fill = ((gx2 + gz2) & 1) ? "#8ec6d6" : "#84bdd0";
      } else if (paintMap[kk2]) {
        var pt = paintMap[kk2];
        fill = pt === "road" ? "#cdc6b8" : (pt === "dirt" ? "#d9c2a1" : "#eadfc5");
      } else {
        fill = ((gx2 + gz2) & 1) ? "#e7efd9" : "#dfe9d0";
      }
      quad3([x0, 0, z0], [x0 + 1, 0, z0], [x0 + 1, 0, z0 + 1], [x0, 0, z0 + 1],
            fill, "rgba(120,130,105,.13)", 0.7);
    }
    // 水面反光
    for (var wi2 = 0; wi2 < water.length; wi2++) {
      var wxx = water[wi2][0] - cx, wzz = water[wi2][1] - cz;
      var gp = cam([wxx + 0.3, 0.01, wzz + 0.35]);
      ctx.fillStyle = "rgba(255,255,255,.35)";
      ctx.fillRect(gp[0], gp[1], Math.max(1, 7 * gp[3] / 40), Math.max(1, 1.6 * gp[3] / 40));
    }
    // 所有立体物：房子 + 树，远 → 近
    var items = [];
    for (var bi2 = 0; bi2 < boxes.length; bi2++) {
      var bb = boxes[bi2];
      items.push({t: 0, o: bb, key: depthKey(bb.x, bb.z)});
    }
    for (var gi = 0; gi < greens.length; gi++) {
      var gg = greens[gi];
      items.push({t: 1, o: gg, key: depthKey(gg.x, gg.z)});
    }
    items.sort(function(A, B){ return B.key - A.key; });
    for (var ii = 0; ii < items.length; ii++) {
      if (items[ii].t === 0) drawHouse(items[ii].o); else drawTree(items[ii].o);
    }
    // 没写满的日子：提示文字
    if (!boxes.length && hint) hint.textContent = "这一年还没有房子落成 —— 但每一篇心事都在别处亮着";
  }
  function cloud(x, y, s) {
    ctx.beginPath();
    ctx.ellipse(x, y, 34 * s, 12 * s, 0, 0, Math.PI * 2);
    ctx.ellipse(x - 22 * s, y + 3 * s, 20 * s, 9 * s, 0, 0, Math.PI * 2);
    ctx.ellipse(x + 24 * s, y + 3 * s, 22 * s, 9 * s, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  // ---------- 交互：拖动旋转 / 双指缩放 / 滚轮 ----------
  var pts = {}, drag = null, pinchD = 0, pointers = 0;
  function pdist() {
    var ks = Object.keys(pts); if (ks.length < 2) return 0;
    var a = pts[ks[0]], b = pts[ks[1]];
    return Math.hypot(a.x - b.x, a.y - b.y);
  }
  stage.addEventListener("pointerdown", function(e){
    if (stage.setPointerCapture) { try { stage.setPointerCapture(e.pointerId); } catch (err) {} }
    pts[e.pointerId] = {x: e.clientX, y: e.clientY};
    pointers = Object.keys(pts).length;
    if (pointers === 1) { drag = {x: e.clientX, y: e.clientY}; stage.classList.add("drag"); }
    else if (pointers === 2) { pinchD = pdist(); }
    autoRot = false; lastAct = performance.now();
    e.preventDefault();
  });
  stage.addEventListener("pointermove", function(e){
    if (!pts[e.pointerId]) return;
    pts[e.pointerId].x = e.clientX; pts[e.pointerId].y = e.clientY;
    pointers = Object.keys(pts).length;
    if (pointers === 2) {
      var dd = pdist();
      if (pinchD > 0 && dd > 0) zoom = Math.max(0.55, Math.min(2.4, zoom * dd / pinchD));
      pinchD = dd; lastAct = performance.now(); e.preventDefault(); return;
    }
    if (drag && e.pointerType !== "touch" || drag) {
      if (drag) {
        yaw += (e.clientX - drag.x) * 0.0085;
        pitch = Math.max(0.28, Math.min(1.32, pitch + (e.clientY - drag.y) * 0.0065));
        drag.x = e.clientX; drag.y = e.clientY; lastAct = performance.now();
      }
    }
  });
  function pUp(e) {
    delete pts[e.pointerId];
    pointers = Object.keys(pts).length;
    if (!pointers) { drag = null; stage.classList.remove("drag"); }
    autoRot = true; lastAct = performance.now();
  }
  stage.addEventListener("pointerup", pUp);
  stage.addEventListener("pointercancel", pUp);
  stage.addEventListener("pointerleave", function(e){ if (pts[e.pointerId]) pUp(e); });
  stage.addEventListener("wheel", function(e){
    e.preventDefault();
    zoom = Math.max(0.55, Math.min(2.4, zoom * (e.deltaY > 0 ? 0.92 : 1.08)));
    autoRot = false; lastAct = performance.now();
  }, {passive: false});
  window.addEventListener("resize", function(){ resize(); });
  resize();
  function loop(t) { render(t || performance.now()); requestAnimationFrame(loop); }
  requestAnimationFrame(loop);
})();
</script>
</body>
</html>
'''
    html = (html.replace("__TITLE__", _e(title))
            .replace("__KICKER__", _e(kicker))
            .replace("__HEAD__", _e(head_line))
            .replace("__SUB__", _e(sub_line))
            .replace("__MOODS__", moods_html)
            .replace("__TOTAL__", str(total))
            .replace("__DATA__", payload))
    return html


def landing_page(info: dict) -> str:
    """扫码落地页：代号放大到一眼能抄，配二维码方便转给别人。"""
    code = info["code"]
    members = info["members"]
    names = "、".join(members) if members else "还没有人进来"
    body = """
<h1>%s</h1>
<p class="sub">这座港湾的代号</p>

<div class="big">%s</div>

<div class="qrbox"><img src="/qr?code=%s&size=320" alt="这座港湾的二维码"></div>

<p class="hint">把这行代号输到游戏里：<b>共建港湾 → 进入港湾</b><br>
也可以让别人扫上面的二维码</p>

<div class="card" style="margin-top:18px"><div class="row">
  <div class="kv">成员（%d）<b>%s</b></div>
  <div class="kv">心事<b>%d 条</b></div>
  <div class="kv">建城<b>%s</b></div>
  <div class="kv">最后活动<b>%s</b></div>
</div></div>

<p class="foot"><a href="/">← 回看板</a></p>
""" % (_e(info["name"]), _e(code), _e(code),
       len(members), _e(names), info["notes"],
       _e(human_time(info["created"])), _e(human_time(info["last"])))
    return body


def unknown_page(msg: str) -> str:
    return ('<h1 class="bad">没有这座城</h1>'
            '<p class="hint">%s</p>'
            '<p class="foot"><a href="/">← 看看服务器上都有什么</a></p>' % _e(msg))


# ---------------------------------------------------------------------------
# HTTP 处理
# ---------------------------------------------------------------------------
class HarborHandler(BaseHTTPRequestHandler):
    server_version = "Harbor/" + VERSION
    protocol_version = "HTTP/1.1"

    # -------------------------------------------------- 基础工具
    def _cors(self):
        # 允许任何来源来问（网页版也能连）；真正的边界是访问口令（见 _gate）。
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Harbor-Token")
        self.send_header("Access-Control-Max-Age", "86400")

    def _send(self, status: int, payload):
        body = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self._cors()
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass    # 对方先挂了（手机切后台），不是我们的错

    def _fail(self, status: int, msg: str):
        self._send(status, {"ok": False, "error": msg})

    def _send_raw(self, status: int, ctype: str, body: bytes, cache: str = "no-store"):
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache)
        self._cors()
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _send_html(self, status: int, text: str):
        self._send_raw(status, "text/html; charset=utf-8", text.encode("utf-8"))

    def _send_page(self, status: int, title: str, body: str):
        """所有 HTML 页共用的外壳：UTF-8、手机可看、内联样式、不引任何外部资源。"""
        self._send_html(status, page_shell(title, body))

    def _body(self) -> dict:
        length = num(self.headers.get("Content-Length"), 0)
        if length <= 0:
            return {}
        if length > MAX_BODY:
            raise ValueError("body too large")
        raw = self.rfile.read(length)
        if not raw.strip():
            return {}
        data = json.loads(raw.decode("utf-8"))
        if not isinstance(data, dict):
            raise ValueError("body must be a JSON object")
        return data

    def log_message(self, fmt, *args):
        # 默认的日志太吵，改成一行一眼能看懂的
        sys.stdout.write("[%s] %s %s\n" % (
            time.strftime("%H:%M:%S"), self.client_address[0], fmt % args))
        sys.stdout.flush()

    # -------------------------------------------------- 访问口令（公网保护）
    # 开了口令（TOKEN 非空）之后：除了 /health 以外，所有接口都要带口令 ——
    # 放在请求头 X-Harbor-Token，或者查询参数 ?k=...（老设备 / 后台轮询 / 二维码链接用）。
    # 开了口令之后：/stats.json 没口令直接当"不存在"（404）；
    # 看板 `/` 没口令给一张"需要访问口令"的说明页（不含任何城的数据），
    # 不再回 404 —— 玩家点链接看到 404 会以为是自己把云服务关了。
    def _given_token(self, query) -> str:
        t = (self.headers.get("X-Harbor-Token") or "").strip()
        if not t:
            vals = query.get("k") or []
            if vals:
                t = str(vals[0]).strip()
        return t

    def _auth_ok(self, query) -> bool:
        if not TOKEN:
            return True
        got = self._given_token(query)
        if not got:
            return False
        return hmac.compare_digest(got.encode("utf-8"), TOKEN.encode("utf-8"))

    def _too_many_fails(self) -> bool:
        ip = self.client_address[0] if self.client_address else ""
        rec = _AUTH_FAILS.get(ip)
        if not rec:
            return False
        if time.time() - rec[1] > AUTH_FAIL_WINDOW:
            _AUTH_FAILS.pop(ip, None)
            return False
        return rec[0] >= AUTH_FAIL_MAX

    def _note_auth_fail(self) -> None:
        ip = self.client_address[0] if self.client_address else ""
        rec = _AUTH_FAILS.get(ip)
        if not rec or time.time() - rec[1] > AUTH_FAIL_WINDOW:
            _AUTH_FAILS[ip] = [1, time.time()]
        else:
            rec[0] += 1
        if len(_AUTH_FAILS) > 5000:      # 别让这张表无限长
            _AUTH_FAILS.clear()

    def _deny(self, path: str, query):
        given = self._given_token(query)
        if given:
            self._note_auth_fail()
        if path in HIDDEN_PATHS:
            if path == "/":
                # 无口令看板：给一张"需要访问口令"的说明页（200，不含任何城的数据），
                # 不再回 404 让玩家误以为云服务被关了。/stats.json 仍然装不存在。
                share = str((query.get("sharecode") or [""])[0])
                return self._send_page(200, "记忆港湾 · 需要访问口令",
                    gate_page(bool(given), share))
            return self._fail(404, "not_found")
        return self._fail(401, "need_token" if not given else "bad_token")

    def _admin_ok(self, query) -> bool:
        """看板 / 用户反馈的管理口令：ADMIN_KEY 单独一把。没设 ADMIN_KEY 时退回访问口令。"""
        if not ADMIN_KEY:
            return self._auth_ok(query)
        got = self._given_token(query)
        if not got:
            return False
        return hmac.compare_digest(got.encode("utf-8"), ADMIN_KEY.encode("utf-8"))

    def _gate(self, path: str, query) -> bool:
        """True = 放行；False = 已经回过响应（401 / 404 / 429）。"""
        if path in OPEN_PATHS:
            return True
        if path in HIDDEN_PATHS:
            # 看板（城市一览 + 用户反馈）：只认管理口令
            if not TOKEN and not ADMIN_KEY:
                return True
            if self._too_many_fails():
                self._fail(429, "too_many_tries")
                return False
            if self._admin_ok(query):
                return True
            self._deny(path, query)
            return False
        if not TOKEN:
            return True
        if self._too_many_fails():
            self._fail(429, "too_many_tries")
            return False
        if self._auth_ok(query):
            return True
        self._deny(path, query)
        return False

    # -------------------------------------------------- 路由
    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Content-Length", "0")
        self._cors()
        self.end_headers()

    def do_GET(self):
        try:
            parsed = urlparse(self.path)
            path = parsed.path.rstrip("/") or "/"
            query = parse_qs(parsed.query)
            if path == "/favicon.ico":
                self.send_response(204)
                self.send_header("Content-Length", "0")
                self._cors()
                self.end_headers()
                return
            if path == "/health":
                return self.api_health()
            if not self._gate(path, query):
                return
            if path == "/pull":
                return self.api_pull(query)
            if path == "/state":
                return self.api_state(query)
            if path == "/updates":
                return self.api_updates(query)
            if path == "/weekly":
                return self.api_weekly(query)
            if path == "/stats.json":
                return self.api_stats()
            if path == "/harbor":
                return self.api_harbor(query)
            if path == "/search":
                return self.api_search(query)
            if path == "/qr":
                return self.api_qr(query)
            if path == "/j":
                return self.api_landing(query)
            if path == "/acct/restore":
                return self.api_acct_restore(query)
            if path == "/s":
                return self.api_showcase_page(query)
            if path == "/":
                return self.api_dashboard()
            return self._fail(404, "no such endpoint: " + path)
        except Exception as exc:
            traceback.print_exc()
            return self._fail(500, "%s: %s" % (type(exc).__name__, exc))

    def do_POST(self):
        try:
            parsed = urlparse(self.path)
            path = parsed.path.rstrip("/") or "/"
            query = parse_qs(parsed.query)
            if not self._gate(path, query):
                return
            if path == "/create":
                return self.api_create()
            if path == "/join":
                return self.api_join()
            if path == "/push":
                return self.api_push()
            if path == "/leave":
                return self.api_leave()
            if path == "/delete":
                return self.api_delete()
            if path == "/chat":
                return self.api_chat()
            if path == "/points":
                return self.api_points()
            if path == "/avatar":
                return self.api_avatar()
            if path == "/feedback":
                return self.api_feedback()
            if path == "/acct/login":
                return self.api_acct_login()
            if path == "/visit":
                return self.api_visit()
            if path == "/showcase":
                return self.api_showcase()
            if path == "/acct/backup":
                return self.api_acct_backup()
            if path == "/like":
                return self.api_like()
            if path == "/comment":
                return self.api_comment()
            if path == "/gift":
                return self.api_gift()
            if path == "/gift_claim":
                return self.api_gift_claim()
            if path == "/react":
                return self.api_react()
            if path == "/mention_ack":
                return self.api_mention_ack()
            return self._fail(404, "no such endpoint: " + path)
        except ValueError as exc:
            return self._fail(400, str(exc))
        except Exception as exc:
            traceback.print_exc()
            return self._fail(500, "%s: %s" % (type(exc).__name__, exc))

    # -------------------------------------------------- 接口实现
    def _host(self) -> str:
        """二维码 / 分享链接里的主机名：客户端从哪个地址连进来就用哪个（手机才打得开）。
        v20：云托管网关把 Host 改写成 127.0.0.1，同时用 x-wb-base-url 带上真实公网地址
        （https://<域名>/?sharecode=…）—— 优先取它，不然分享出去的链接好友打不开。"""
        base = (self.headers.get("x-wb-base-url") or "").strip()
        if base:
            try:
                hp = urlparse(base).netloc
                if hp:
                    return hp
            except Exception:
                pass
        host = (self.headers.get("Host") or "").strip()
        return host or fallback_host()

    def api_create(self):
        """新建一座港湾：服务端发代号，返回给人拿去邀请别人。"""
        try:
            data = self._body()
        except ValueError:
            return self._fail(400, "bad_request")
        name = clean_name(data.get("name")) or DEFAULT_HARBOR_NAME
        nick = clean_name(data.get("nick"))
        conn = db()
        code, created = new_harbor(conn, name, nick)
        if not code:
            return self._fail(500, "code_collision")
        print("  [新建] %s  %s  by %s" % (code, name, nick or "-"))
        sys.stdout.flush()
        self._send(200, {"ok": True, "code": code, "name": name, "created": created,
                         "by": nick})

    def api_search(self, query):
        """v15：共建港湾搜索引擎 —— 按港湾名称 / 成员昵称 / 代号找城。
        GET /search?q=xxx → {ok, q, total, harbors:[{code,name,members,by,notes,cells,last}]}
        只返回能公开的概况，不返回心事正文。"""
        raw = (query.get("q") or [""])[0]
        qq = q(raw, 40).strip()
        if not qq:
            return self._send(200, {"ok": True, "q": "", "total": 0, "harbors": []})
        needle = qq.lower()
        code_up = qq.upper()
        conn = db()
        hits = []
        total = 0
        for c in all_harbors(conn):
            total += 1
            names = [str(m).lower() for m in c.get("members", [])]
            hit = (needle in str(c.get("name", "")).lower()
                   or needle in str(c.get("code", "")).lower()
                   or code_up == str(c.get("code", "")).upper()
                   or any(needle in m for m in names))
            if not hit:
                continue
            hits.append({
                "code": c["code"], "name": c["name"], "by": c.get("by", ""),
                "members": c.get("members", []), "notes": int(c.get("notes", 0)),
                "cells": int(c.get("cells", 0)), "last": int(c.get("last", 0)),
                "created": int(c.get("created", 0)),
            })
            if len(hits) >= 40:
                break
        self._send(200, {"ok": True, "q": qq, "total": len(hits), "harbors": hits,
                         "searched": total})

    def api_visit(self):
        """v15：登录使用应用上报 —— 只要登录使用过应用就算一位用户 / 一座私人港湾。
        POST /visit {name, platform, version, notes}"""
        data = self._body()
        name = clean_name(data.get("name"))
        if not name:
            return self._fail(400, "name is required")
        platform = q(data.get("platform"), 24)
        ver = q(data.get("version"), 24)
        notes_n = max(0, min(99999, num(data.get("notes"), 0)))
        ts = now()
        conn = db()
        with conn:
            conn.execute(
                "INSERT INTO app_users (name, first_ts, last_ts, platform, version, opens, notes) "
                "VALUES (?, ?, ?, ?, ?, 1, ?) "
                "ON CONFLICT(name) DO UPDATE SET last_ts = excluded.last_ts, "
                "platform = CASE WHEN excluded.platform != '' THEN excluded.platform ELSE app_users.platform END, "
                "version = CASE WHEN excluded.version != '' THEN excluded.version ELSE app_users.version END, "
                "opens = app_users.opens + 1, notes = excluded.notes",
                (name, ts, ts, platform, ver, notes_n),
            )
        self._send(200, {"ok": True, "private_total": _private_total(conn)})

    def _scheme(self) -> str:
        raw = (self.headers.get("X-Forwarded-Proto") or "").split(",")[0].strip().lower()
        return raw if raw in ("http", "https") else "http"

    def api_showcase(self):
        """v20：年报里「这座城市的 3D 城」—— 存一份轻量城市快照，返回好友能打开分享链接。
        POST /showcase {name, city, year, notes:[{x,z,m,p}]} → {ok, id, url}"""
        data = self._body()
        notes_raw = data.get("notes")
        if not isinstance(notes_raw, list):
            return self._fail(400, "bad_notes")
        clean = []
        for it in notes_raw[:1200]:
            # 兼容两种形状：{x,z,m,p} 与 [x,z,m,p]（v21 客户端发的是紧凑数组）
            if isinstance(it, dict):
                nx, nz = it.get("x"), it.get("z")
                nm_, np_ = it.get("m"), it.get("p")
            elif isinstance(it, (list, tuple)) and len(it) >= 4:
                nx, nz, nm_, np_ = it[0], it[1], it[2], it[3]
            else:
                continue
            clean.append({
                "x": max(-40, min(40, num(nx, 0))),
                "z": max(-40, min(40, num(nz, 0))),
                "m": max(0, min(7, num(nm_, 7))),
                "p": max(0, min(30, num(np_, 0))),
            })
        owner = clean_name(data.get("name"))
        cityn = q(data.get("city"), 40) or DEFAULT_HARBOR_NAME
        yr = num(data.get("year"), 0)
        # v21：城市快照带上 道路/小径、湖面格 与 全年统计（分享页要连统计一起展示）
        paints = []
        raw_p = data.get("paints")
        if isinstance(raw_p, list):
            for it in raw_p[:1500]:
                if isinstance(it, (list, tuple)) and len(it) >= 3:
                    tp = str(it[2])
                    if tp in ("road", "walk", "dirt"):
                        paints.append([max(-40, min(40, num(it[0]))),
                                       max(-40, min(40, num(it[1]))), tp])
        water = []
        raw_w = data.get("water")
        if isinstance(raw_w, list):
            for it in raw_w[:1200]:
                if isinstance(it, (list, tuple)) and len(it) >= 2:
                    water.append([max(-40, min(40, num(it[0]))),
                                  max(-40, min(40, num(it[1])))])
        st_raw = data.get("stats") if isinstance(data.get("stats"), dict) else {}
        stats = {
            "total": max(0, min(99999, num(st_raw.get("total"), len(clean)))),
            "colors": max(0, min(8, num(st_raw.get("colors"), 0))),
            "earliest_hm": q(st_raw.get("earliest_hm"), 8),
            "latest_hm": q(st_raw.get("latest_hm"), 8),
            "moods": [],
        }
        raw_m = st_raw.get("moods")
        if isinstance(raw_m, list):
            for it in raw_m[:8]:
                if isinstance(it, dict):
                    stats["moods"].append({"m": max(0, min(7, num(it.get("m"), 0))),
                                           "c": max(0, min(99999, num(it.get("c"), 0)))})
        payload = json.dumps({"v": 2, "city": cityn, "owner": owner, "year": yr,
                              "notes": clean, "paints": paints, "water": water,
                              "stats": stats}, ensure_ascii=False, separators=(",", ":"))
        if len(payload.encode("utf-8")) > 320000:
            return self._fail(413, "too_large")
        sid = "".join(random.choice(CODE_ALPHABET) for _ in range(8)).lower()
        conn = db()
        with conn:
            conn.execute(
                "INSERT OR REPLACE INTO showcases (id, ts, owner, city, year, data, views) "
                "VALUES (?, ?, ?, ?, ?, ?, 0)",
                (sid, now(), owner, cityn, yr, payload),
            )
        url = "%s://%s/s?id=%s" % (self._scheme(), self._host(), sid)
        # 云托管网关要求每个请求都带 sharecode（没有就 403「链接不完整」）——
        # 网关会在请求头 x-wb-share-code / x-wb-base-url 里告诉我们；自建服务看 query。
        sc = (self.headers.get("x-wb-share-code") or "").strip()
        if not sc:
            try:
                sc = (parse_qs(urlparse(self.path).query).get("sharecode") or [""])[0]
            except Exception:
                sc = ""
        if sc:
            url += "&sharecode=" + sc
        print("  [年报分享] %s  %s  %d 条心事 → %s" % (sid, cityn, len(clean), url))
        self._send(200, {"ok": True, "id": sid, "url": url})

    def api_showcase_page(self, query):
        """好友打开的年报 3D 观赏页（免口令、只读）：拖动旋转 / 缩放一座心事之城。"""
        sid = q((query.get("id") or [""])[0], 24).lower()
        conn = db()
        row = None
        if sid:
            row = conn.execute("SELECT * FROM showcases WHERE id = ?", (sid,)).fetchone()
        if row is None:
            return self._send_html(404, showcase_missing_page())
        try:
            with conn:
                conn.execute("UPDATE showcases SET views = views + 1 WHERE id = ?", (sid,))
        except sqlite3.Error:
            pass
        try:
            data = json.loads(row["data"])
        except Exception:
            return self._send_html(404, showcase_missing_page())
        self._send_html(200, showcase_page(data))

    def api_harbor(self, query):
        code = (query.get("code") or [""])[0]
        if not is_code(code):
            return self._fail(400, "bad_code")
        info = harbor_summary(db(), code)
        if info is None:
            return self._fail(404, "no_such_harbor")
        info["ok"] = True
        self._send(200, info)

    def api_qr(self, query):
        code = (query.get("code") or [""])[0]
        if not is_code(code):
            return self._fail(400, "bad_code")
        if harbor_summary(db(), code) is None:
            return self._fail(404, "no_such_harbor")
        size = (query.get("size") or ["240"])[0]
        size = max(MIN_QR_SIZE, min(MAX_QR_SIZE, num(size, 240)))
        try:
            qr = QRCode(qr_content_for(self._host(), code))
        except ValueError as exc:
            return self._fail(400, str(exc))
        png = qr_png(qr, size)
        # 二维码内容会随 Host 变，但同一分钟内同一台机器扫到的东西是一样的；
        # 这里干脆不缓存，免得用户换了地址还看到旧码。
        self._send_raw(200, "image/png", png)

    def api_landing(self, query):
        """手机扫码落地页：把代号做大，让人照着手抄进游戏。"""
        code = (query.get("c") or query.get("code") or [""])[0]
        if not is_code(code):
            return self._send_page(404, "没有这座城", unknown_page("代号格式不对（应该是 6 位大写字母/数字）"))
        info = harbor_summary(db(), code)
        if info is None:
            return self._send_page(404, "没有这座城", unknown_page("服务器上没有这座城（代号 %s）" % code))
        self._send_page(200, "%s · %s" % (info["name"], info["code"]), landing_page(info))

    def api_dashboard(self):
        """浏览器看板：服务器里到底有什么，一眼看全。"""
        conn = db()
        cities = all_harbors(conn)
        totals = {
            "cities": len(cities),
            "members": conn.execute("SELECT COUNT(*) AS n FROM members").fetchone()["n"],
            "notes": conn.execute("SELECT COUNT(*) AS n FROM notes WHERE deleted = 0").fetchone()["n"],
            "cells": conn.execute("SELECT COUNT(*) AS n FROM cells WHERE deleted = 0").fetchone()["n"],
        }
        fb = [dict(r) for r in conn.execute(
            "SELECT id, ts, kind, name, harbor, code, text, contact, platform, version"
            " FROM feedback ORDER BY id DESC LIMIT 300").fetchall()]
        growth = daily_growth(conn, 14)
        self._send_page(200, "记忆港湾 · 服务器看板",
                        dashboard_page(cities, totals, self._host(), fb, growth))

    def api_stats(self):
        conn = db()
        cities = all_harbors(conn)
        size = db_size()
        self._send(200, {
            "ok": True,
            "app": APP,
            "version": VERSION,
            "server_time": now(),
            "uptime": int(time.time() - START_TIME),
            "listen": {"host": LISTEN_HOST, "port": LISTEN_PORT, "url": "http://" + self._host()},
            "db": {"path": DB_PATH, "bytes": size, "human": human_bytes(size)},
            "totals": {
                "cities": len(cities),
                "members": conn.execute("SELECT COUNT(*) AS n FROM members").fetchone()["n"],
                "notes": conn.execute("SELECT COUNT(*) AS n FROM notes WHERE deleted = 0").fetchone()["n"],
                "cells": conn.execute("SELECT COUNT(*) AS n FROM cells WHERE deleted = 0").fetchone()["n"],
                "private_harbors": _private_total(conn),
            },
            "harbors": cities,
            "daily": daily_growth(conn, 14),
            "endpoints": {
                "GET /": "浏览器看板（HTML）",
                "GET /stats.json": "看板数据（JSON）",
                "POST /create": '{"name":"...","nick":"..."} → code',
                "GET /harbor?code=": "一座城的概况",
                "GET /qr?code=&size=": "这座城的二维码（PNG）",
                "GET /j?c=": "扫码落地页",
                "GET /health": "服务状态",
                "POST /join": '{"city":"<代号>","name":"..."}',
                "GET /pull?city=&since=&name=": "只拿 since 之后的增量（带 name = 顺便报到，返回谁在线）",
                "GET /updates?city=&name=": "有没有别人写的新心事（给没进港湾的人发通知用）",
                "POST /push": '{"city":"","name":"","notes":[],"cells":[]}',
                "POST /leave": '{"city":"","name":""} 退出港湾（发起人退出由下一位接手）',
                "POST /delete": '{"city":"","name":""} 删掉整座港湾（只有发起人能删）',
                "POST /chat": '{"city":"","name":"","text":"","kind":"chat|gift|flower","to":""} 聊天 / 送礼物',
                "POST /points": '{"city":"","name":"","points":0} 共建港湾共用货币',
                "POST /avatar": '{"name":"","avatar":{"kind":"icon|image",...}} 头像（跟着名字走，全城可见）',
                "POST /like": '{"city":"","name":"","note":"","on":true} 给心事点赞 / 取消（不传 on = 切换）',
                "POST /comment": '{"city":"","name":"","note":"","text":"..."} 给心事留言',
                "POST /gift": '{"city":"","from":"","to":"","decor":"windmill"} 送装饰给城里好友',
                "POST /gift_claim": '{"city":"","name":"","ids":[1]} 收礼人确认已收到',
                "GET /search?q=": "按港湾名称 / 成员昵称 / 代号搜共建港湾（v15）",
                "POST /visit": '{"name":"...","platform":"","version":"","notes":0} 登录使用应用上报（v15：私人港湾口径）',
                "POST /showcase": '{"name":"","city":"","year":2026,"notes":[{"x":0,"z":0,"m":0}]} 年报 3D 城分享',
                "GET /s?id=": "年报 3D 城观赏页（可拖动旋转，免口令）",
            },
        })

    # -------------------------------------------------- 用户反馈（v11）
    def api_feedback(self):
        """POST /feedback：退出港湾时玩家主动填的反馈（跳过时客户端不会发）。
        字段：text（必填，≤4000 字）、contact（可选）、kind、name、harbor、code、
        platform、version。存进 feedback 表，管理看板里直接能看。"""
        data = self._body()
        text = str(data.get("text") or "").strip()[:4000]
        if not text:
            return self._fail(400, "empty_feedback")
        row = {
            "ts": now(),
            "kind": q(data.get("kind"), 16) or "leave",
            "name": clean_name(data.get("name")),
            "harbor": q(data.get("harbor"), 48),
            "code": q(data.get("code"), 16).upper(),
            "text": text,
            "contact": q(data.get("contact"), 120),
            "platform": q(data.get("platform"), 24),
            "version": q(data.get("version"), 24),
            "ip": (self.client_address[0] if self.client_address else ""),
        }
        conn = db()
        with conn:
            cur = conn.execute(
                "INSERT INTO feedback (ts, kind, name, harbor, code, text, contact, platform, version, ip)"
                " VALUES (:ts, :kind, :name, :harbor, :code, :text, :contact, :platform, :version, :ip)", row)
            fid = cur.lastrowid
        self._send(200, {"ok": True, "id": int(fid), "ts": row["ts"]})

    # -------------------------------------------------- 手机号云账号（v11）
    #   一个手机号 = 一个云账号（账号名 name 和客户端码头里那个名字一致，用于跨设备恢复港湾）。
    #   密码只存 PBKDF2-SHA256（盐 16 字节 / 6 万轮），不存明文；登录发随机 token，
    #   备份 / 恢复只认 token。备份是客户端打的 JSON 字符串（≤ 3MB）。
    def _pbkdf2(self, pw: str, salt: str) -> str:
        dk = hashlib.pbkdf2_hmac("sha256", pw.encode("utf-8"), bytes.fromhex(salt), 60000)
        return dk.hex()

    def _acct_by_token(self, token):
        t = str(token or "").strip()
        if len(t) < 16:
            return None
        return db().execute("SELECT * FROM cloud_accounts WHERE token = ?", (t,)).fetchone()

    @staticmethod
    def _clean_phone(raw) -> str:
        s = re.sub(r"\D", "", str(raw or ""))
        return s if (len(s) == 11 and s.startswith("1")) else ""

    def api_acct_login(self):
        """POST /acct/login {phone, pw, name}
        手机号没注册 → 新建云账号（name = 当前港湾账号名），返回 token；
        已注册 → 校验密码，返回 token 与该账号的 name（name 以服务器为准）。"""
        data = self._body()
        phone = self._clean_phone(data.get("phone"))
        pw = str(data.get("pw") or "")
        if not phone:
            return self._fail(400, "bad_phone")
        if len(pw) < 6:
            return self._fail(400, "weak_pw")
        name = clean_name(data.get("name")) or "港湾主人"
        conn = db()
        row = conn.execute("SELECT * FROM cloud_accounts WHERE phone = ?", (phone,)).fetchone()
        if row is None:
            salt = os.urandom(16).hex()
            token = os.urandom(16).hex()
            with conn:
                conn.execute(
                    "INSERT INTO cloud_accounts (phone, pw_hash, salt, name, token, created, seen)"
                    " VALUES (?, ?, ?, ?, ?, ?, ?)",
                    (phone, self._pbkdf2(pw, salt), salt, name, token, now(), now()))
            self._send(200, {"ok": True, "token": token, "name": name, "created": True,
                             "has_backup": False, "backup_ts": 0})
            return
        if not hmac.compare_digest(self._pbkdf2(pw, row["salt"]), row["pw_hash"]):
            return self._fail(403, "bad_credentials")
        token = os.urandom(16).hex()
        with conn:
            conn.execute("UPDATE cloud_accounts SET token = ?, seen = ? WHERE phone = ?",
                         (token, now(), phone))
        bk = conn.execute("SELECT ts FROM cloud_backups WHERE phone = ?", (phone,)).fetchone()
        self._send(200, {"ok": True, "token": token, "name": row["name"], "created": False,
                         "has_backup": bk is not None, "backup_ts": int(bk["ts"]) if bk else 0})

    def api_acct_backup(self):
        """POST /acct/backup {token, data}：把客户端的港湾存档包存到云端（≤ 3MB）。"""
        data = self._body()
        row = self._acct_by_token(data.get("token"))
        if row is None:
            return self._fail(401, "bad_token")
        blob = data.get("data")
        if not isinstance(blob, str) or not blob:
            return self._fail(400, "empty_backup")
        raw = blob.encode("utf-8")
        if len(raw) > 3 * 1024 * 1024:
            return self._fail(413, "blob_too_large")
        ts = now()
        conn = db()
        with conn:
            conn.execute(
                "INSERT INTO cloud_backups (phone, ts, size, blob) VALUES (?, ?, ?, ?)"
                " ON CONFLICT(phone) DO UPDATE SET ts = excluded.ts, size = excluded.size, blob = excluded.blob",
                (row["phone"], ts, len(raw), blob))
            conn.execute("UPDATE cloud_accounts SET seen = ? WHERE phone = ?", (ts, row["phone"]))
        self._send(200, {"ok": True, "ts": ts, "size": len(raw)})

    def api_acct_restore(self, query):
        """GET /acct/restore?token=... → {ok, name, ts, size, data}"""
        row = self._acct_by_token((query.get("token") or [""])[0])
        if row is None:
            return self._fail(401, "bad_token")
        bk = db().execute("SELECT ts, size, blob FROM cloud_backups WHERE phone = ?",
                          (row["phone"],)).fetchone()
        meta = q((query.get("meta") or [""])[0], 8) == "1"
        if bk is None:
            return self._send(200, {"ok": True, "name": row["name"], "ts": 0, "size": 0,
                                    "data": "", "meta": meta})
        self._send(200, {"ok": True, "name": row["name"], "ts": int(bk["ts"]),
                         "size": int(bk["size"]),
                         "data": "" if meta else bk["blob"], "meta": meta})

    def api_health(self):
        conn = db()
        cities = conn.execute("SELECT COUNT(*) AS n FROM cities").fetchone()["n"]
        notes = conn.execute("SELECT COUNT(*) AS n FROM notes WHERE deleted = 0").fetchone()["n"]
        self._send(200, {
            "ok": True,
            "server_time": now(),
            "cities": int(cities),
            "notes": int(notes),
            "version": VERSION,
            "lan": LAN_IPS[0] if LAN_IPS else "",
            "port": LISTEN_PORT,
        })

    def api_join(self):
        """进城。代号必须已经存在 —— 城只能由 /create 开，别人进不来空城。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        if not cid:
            return self._fail(400, "city is required")
        if not name:
            return self._fail(400, "name is required")
        conn = db()
        info = harbor_summary(conn, cid)
        if info is None:
            return self._fail(404, "no_such_harbor")
        with conn:
            # 刚进城的人：水位直接对齐此刻 —— 没看过的"新心事"从进城之后算起
            # （以前的老心事他自己 pull 一下就都有了，不用拿通知去敲门）
            row0 = conn.execute('SELECT seq FROM cities WHERE id = ?', (cid,)).fetchone()
            top0 = int(row0["seq"]) if row0 else 0
            conn.execute(
                "INSERT INTO members (city, name, joined, seen, seen_seq) VALUES (?, ?, ?, ?, ?) "
                "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen, "
                "seen_seq = MAX(members.seen_seq, excluded.seen_seq)",
                (cid, name, now(), now(), top0),
            )
            members = [
                r["name"] for r in conn.execute(
                    "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))
            ]
            row = conn.execute("SELECT seq FROM cities WHERE id = ?", (cid,)).fetchone()
            since = int(row["seq"]) if row else 0
        self._send(200, {
            "ok": True, "since": since, "members": members, "name": info["name"],
            "by": info.get("by", ""),
            # 刚进城就能知道谁已经在里面了（头像纸条上的小点靠它亮起来）
            "online": online_in(conn, cid),
            "avatars": avatars_for(conn, members),
        })

    def api_avatar(self):
        """保存某个名字的头像（v7）。POST {name, avatar}；avatar 为空 = 清掉头像。"""
        data = self._body()
        name = clean_name(data.get("name"))
        if not name:
            return self._fail(400, "name is required")
        av = clean_avatar(data.get("avatar")) if data.get("avatar") else None
        if data.get("avatar") and av is None:
            return self._fail(400, "bad_avatar")
        conn = db()
        with conn:
            if av is None:
                conn.execute("DELETE FROM profiles WHERE name = ?", (name,))
            else:
                conn.execute(
                    "INSERT INTO profiles (name, avatar) VALUES (?, ?) "
                    "ON CONFLICT(name) DO UPDATE SET avatar = excluded.avatar",
                    (name, json.dumps(av, ensure_ascii=False)),
                )
        self._send(200, {"ok": True, "name": name, "avatar": av or {}})

    def api_points(self):
        """共建港湾货币：同一座城的人共用一份（v6）。POST {city, name, points}。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        pts = num(data.get("points"), -1)
        if not cid or not name:
            return self._fail(400, "city and name are required")
        if pts < 0:
            return self._fail(400, "points must be >= 0")
        pts = min(pts, 1000000)
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        with conn:
            conn.execute("UPDATE cities SET points = ? WHERE id = ?", (pts, cid))
            conn.execute(
                "INSERT INTO members (city, name, joined, seen) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen",
                (cid, name, now(), now()),
            )
        self._send(200, {"ok": True, "points": pts})

    def api_pull(self, query):
        cid = q((query.get("city") or [""])[0], MAX_CITY)
        since = num((query.get("since") or ["0"])[0], 0)
        name = clean_name((query.get("name") or [""])[0])
        if not cid:
            return self._fail(400, "city is required")
        conn = db()
        row = conn.execute("SELECT id, seq, points FROM cities WHERE id = ?", (cid,)).fetchone()
        if row is None:
            # 还没人 join 过这座城：空城也是合法的（客户端先 pull 后 join 不会报错）
            return self._send(200, {"ok": True, "since": 0, "notes": [], "cells": [],
                                    "chat": [], "likes": [], "comments": [], "gifts": [],
                                    "reactions": [], "mentions": [], "titles": {},
                                    "more": False, "online": [], "members": [],
                                    "points": 0, "avatars": {}, "full": True})
        # 带 name 来 pull = 顺便报个到。前端每 4 秒一次，这就是"谁还在城里"的
        # 全部依据 —— 不用再另开一个心跳接口。
        touch_member(conn, cid, name)
        # v10：since <= 0 = 全量对账（不看 seq 水位，把这一城整份交出去，墓碑也在里面）。
        # 返回里带 full: true，客户端据此知道"手上那份可以直接换掉"。
        # 以前 since=0 走的是 `seq > 0`，正常情况下也能拿到全部（seq 从 1 起），
        # 可万一有 seq=0 的老行就永远漏掉 —— 现在直接不加 seq 条件，不留这个缝。
        full = since <= 0
        if full:
            notes = [
                row_to_note(r) for r in conn.execute(
                    "SELECT * FROM notes WHERE city = ? ORDER BY seq ASC, id ASC LIMIT ?",
                    (cid, PULL_LIMIT))
            ]
            cells = [
                row_to_cell(r) for r in conn.execute(
                    "SELECT * FROM cells WHERE city = ? ORDER BY seq ASC, page ASC, gx ASC, gz ASC "
                    "LIMIT ?", (cid, PULL_LIMIT))
            ]
            # v18（服务端脚本配套改动）：全量对账时聊天也要给**最近** 200 条（以前
            # ORDER BY seq ASC LIMIT 200 给的是最旧 200 条 —— 城里聊过 200 句以上，后进城的
            # 成员只看得到老消息，最近别人说的反而永远不下发；增量又从 top 往后，补不回来）。
            chat = [
                row_to_chat(r) for r in conn.execute(
                    "SELECT * FROM (SELECT * FROM chat WHERE city = ? "
                    "ORDER BY seq DESC, id DESC LIMIT ?) "
                    "ORDER BY seq ASC, id ASC",
                    (cid, 200))
            ]
        else:
            notes = [
                row_to_note(r) for r in conn.execute(
                    "SELECT * FROM notes WHERE city = ? AND seq > ? ORDER BY seq ASC LIMIT ?",
                    (cid, since, PULL_LIMIT))
            ]
            cells = [
                row_to_cell(r) for r in conn.execute(
                    "SELECT * FROM cells WHERE city = ? AND seq > ? ORDER BY seq ASC LIMIT ?",
                    (cid, since, PULL_LIMIT))
            ]
            chat = [
                row_to_chat(r) for r in conn.execute(
                    "SELECT * FROM chat WHERE city = ? AND seq > ? ORDER BY seq ASC LIMIT ?",
                    (cid, since, 200))
            ]
        top = int(row["seq"])
        if name:
            # 他拉到这儿了：水位推上来，/updates 就不再把这批算成"没看过"
            with conn:
                conn.execute(
                    "UPDATE members SET seen_seq = MAX(seen_seq, ?) "
                    "WHERE city = ? AND name = ?", (top, cid, name))
        members = [r["name"] for r in conn.execute(
            "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))]
        # v12：点赞 / 留言整城量很小（几百条以内），每次 pull 都随带全量，客户端整表替换。
        likes = [{"note": r["note"], "by": r["name"], "ts": int(r["ts"] or 0)}
                 for r in conn.execute(
                     "SELECT note, name, ts FROM note_likes WHERE city = ? "
                     "ORDER BY ts ASC, name ASC LIMIT 4000", (cid,))]
        comments = [{"id": int(r["id"]), "note": r["note"], "by": r["name"],
                     "text": r["text"], "ts": int(r["ts"] or 0)}
                    for r in conn.execute(
                        "SELECT id, note, name, text, ts FROM note_comments "
                        "WHERE city = ? ORDER BY ts ASC, id ASC LIMIT 4000", (cid,))]
        gifts = []
        if name:
            gifts = [{"id": int(r["id"]), "from": r["from_n"], "to": r["to_n"],
                      "decor": r["decor"], "ts": int(r["ts"] or 0)}
                     for r in conn.execute(
                         "SELECT id, from_n, to_n, decor, ts FROM decor_gifts "
                         "WHERE city = ? AND to_n = ? AND claimed = 0 "
                         "ORDER BY ts ASC, id ASC LIMIT 100", (cid, name))]
        # v13：表情回应（按 note+emoji 汇总，带 mine 标记自己点没点）
        mine = set()
        if name:
            mine = set((r["note"], r["emoji"]) for r in conn.execute(
                "SELECT note, emoji FROM note_reactions WHERE city = ? AND name = ?", (cid, name)))
        reactions = [
            {"note": r["note"], "emoji": r["emoji"], "count": int(r["n"] or 0),
             "mine": (r["note"], r["emoji"]) in mine}
            for r in conn.execute(
                "SELECT note, emoji, COUNT(*) AS n FROM note_reactions WHERE city = ? "
                "GROUP BY note, emoji ORDER BY note ASC, emoji ASC LIMIT 4000", (cid,))]
        mentions = []
        if name:
            mentions = [{"id": int(r["id"]), "note": r["note"], "from": r["from_n"],
                         "text": r["text"], "ts": int(r["ts"] or 0)}
                        for r in conn.execute(
                            "SELECT id, note, from_n, text, ts FROM note_mentions "
                            "WHERE city = ? AND to_n = ? AND seen = 0 "
                            "ORDER BY ts ASC, id ASC LIMIT 100", (cid, name))]
        self._send(200, {
            "ok": True,
            "since": top,
            "full": full,
            "notes": notes,
            "cells": cells,
            "chat": chat,
            "likes": likes,
            "comments": comments,
            "gifts": gifts,
            "reactions": reactions,
            "mentions": mentions,
            "titles": titles_for(conn, cid),
            "more": len(notes) >= PULL_LIMIT or len(cells) >= PULL_LIMIT,
            "members": members,
            "online": online_in(conn, cid),
            "points": int(row["points"] or 0),
            "avatars": avatars_for(conn, members),
        })

    def api_state(self, query):
        """v10：整座城的**全量快照**（对账专用，只读）。

        `GET /state?city=<代号>` →
          {ok, code, name, seq, full:true, notes:[...], cells:[...], members:[...],
           online:[...], points, avatars:{...}}

        跟 `/pull?city=..&since=0` 的区别只有两点：这里不过 `more` 分页（一次给全，
        2010 条以内；超了就别用对账接口，走两次 pull），而且语义上写死了"全量"。
        心里那份对不上（比如两台设备看到的房子位置不一样）时调它，把本地那份整个
        换成服务器这份 —— 服务器上的坐标就是唯一正本（v10 之后别人的笔记也推不动了）。

        口令：不在 OPEN_PATHS 里，所以开了 TOKEN 就跟其它接口一样要口令（头 / ?k=）。
        """
        cid = q((query.get("city") or [""])[0], MAX_CITY)
        if not cid:
            return self._fail(400, "city is required")
        conn = db()
        row = conn.execute(
            'SELECT id, name, seq, points FROM cities WHERE id = ?', (cid,)).fetchone()
        if row is None:
            return self._fail(404, "no_such_harbor")
        notes = [
            row_to_note(r) for r in conn.execute(
                "SELECT * FROM notes WHERE city = ? ORDER BY seq ASC, id ASC", (cid,))
        ]
        cells = [
            row_to_cell(r) for r in conn.execute(
                "SELECT * FROM cells WHERE city = ? ORDER BY seq ASC, page ASC, gx ASC, gz ASC",
                (cid,))
        ]
        members = [r["name"] for r in conn.execute(
            "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))]
        self._send(200, {
            "ok": True,
            "code": cid,
            "name": row["name"] or "",
            "seq": int(row["seq"] or 0),
            "full": True,
            "notes": notes,
            "cells": cells,
            "members": members,
            "online": online_in(conn, cid),
            "points": int(row["points"] or 0),
            "avatars": avatars_for(conn, members),
        })

    def api_updates(self, query):
        """有没有别人写的新心事：给"还没进港湾 / 不在线"的人一个通知依据。

        带 name 就按这个人的水位算（服务器记着他上次拉到哪儿）。
        """
        cid = q((query.get("city") or [""])[0], MAX_CITY)
        name = clean_name((query.get("name") or [""])[0])
        if not cid:
            return self._fail(400, "city is required")
        info = updates_for(db(), cid, name)
        if info is None:
            return self._fail(404, "no_such_harbor")
        info["ok"] = True
        self._send(200, info)

    def api_leave(self):
        """退出港湾：把自己从成员里拿掉。

        发起人走了 → 顺位把港湾交给下一个成员；最后一个人也走了 → 连城一起删掉
        （不留空城让看板长草）。返回 remaining 成员与新的 owner。
        """
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        if not cid or not name:
            return self._fail(400, "city and name are required")
        conn = db()
        city = conn.execute(
            'SELECT id, name, seq, "by" FROM cities WHERE id = ?', (cid,)).fetchone()
        if city is None:
            return self._fail(404, "no_such_harbor")
        with conn:
            conn.execute("DELETE FROM members WHERE city = ? AND name = ?", (cid, name))
            left = [r["name"] for r in conn.execute(
                "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))]
            owner = city["by"] or ""
            deleted = False
            if not left:
                conn.execute("DELETE FROM notes WHERE city = ?", (cid,))
                conn.execute("DELETE FROM cells WHERE city = ?", (cid,))
                conn.execute("DELETE FROM chat WHERE city = ?", (cid,))
                conn.execute("DELETE FROM note_likes WHERE city = ?", (cid,))
                conn.execute("DELETE FROM note_comments WHERE city = ?", (cid,))
                conn.execute("DELETE FROM decor_gifts WHERE city = ?", (cid,))
                conn.execute("DELETE FROM note_reactions WHERE city = ?", (cid,))
                conn.execute("DELETE FROM note_mentions WHERE city = ?", (cid,))
                conn.execute("DELETE FROM members WHERE city = ?", (cid,))
                conn.execute("DELETE FROM cities WHERE id = ?", (cid,))
                deleted = True
                owner = ""
            elif name == owner:
                owner = left[0]
                conn.execute('UPDATE cities SET "by" = ? WHERE id = ?', (owner, cid))
        print("  [退出] %s  %s  → 剩 %s" % (cid, name, "无（城已删）" if deleted else ",".join(left)))
        sys.stdout.flush()
        self._send(200, {"ok": True, "code": cid, "members": left,
                         "owner": owner, "deleted": deleted})

    def api_delete(self):
        """删掉整座港湾（所有人都会在下一次拉取时收到 404）。只有发起人能删。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        if not cid or not name:
            return self._fail(400, "city and name are required")
        conn = db()
        city = conn.execute('SELECT "by" FROM cities WHERE id = ?', (cid,)).fetchone()
        if city is None:
            return self._fail(404, "no_such_harbor")
        owner = city["by"] or ""
        if owner and owner != name:
            return self._fail(403, "not_owner")
        with conn:
            conn.execute("DELETE FROM notes WHERE city = ?", (cid,))
            conn.execute("DELETE FROM cells WHERE city = ?", (cid,))
            conn.execute("DELETE FROM chat WHERE city = ?", (cid,))
            conn.execute("DELETE FROM note_likes WHERE city = ?", (cid,))
            conn.execute("DELETE FROM note_comments WHERE city = ?", (cid,))
            conn.execute("DELETE FROM decor_gifts WHERE city = ?", (cid,))
            conn.execute("DELETE FROM note_reactions WHERE city = ?", (cid,))
            conn.execute("DELETE FROM note_mentions WHERE city = ?", (cid,))
            conn.execute("DELETE FROM members WHERE city = ?", (cid,))
            conn.execute("DELETE FROM cities WHERE id = ?", (cid,))
        print("  [删除] %s  by %s" % (cid, name))
        sys.stdout.flush()
        self._send(200, {"ok": True, "code": cid, "deleted": True})

    def api_like(self):
        """v12：给一条心事点赞 / 取消点赞（像微信朋友圈）。
        body: {city, name, note, on}；不传 on = 切换。返回最新点赞数与状态。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        note = str(data.get("note") or "").strip()[:96]
        if not cid or not name or not note:
            return self._fail(400, "city, name and note are required")
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        if conn.execute(
                "SELECT 1 FROM notes WHERE city = ? AND id = ? AND deleted = 0",
                (cid, note)).fetchone() is None:
            return self._fail(404, "no_such_note")
        have = conn.execute(
            "SELECT 1 FROM note_likes WHERE city = ? AND note = ? AND name = ?",
            (cid, note, name)).fetchone() is not None
        if "on" in data and data.get("on") is not None:
            want = bool(data.get("on"))
        else:
            want = not have
        with conn:
            conn.execute(
                "INSERT INTO members (city, name, joined, seen) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen",
                (cid, name, now(), now()))
            if want:
                conn.execute(
                    "INSERT INTO note_likes (city, note, name, ts) VALUES (?, ?, ?, ?) "
                    "ON CONFLICT(city, note, name) DO UPDATE SET ts = excluded.ts",
                    (cid, note, name, now()))
            else:
                conn.execute(
                    "DELETE FROM note_likes WHERE city = ? AND note = ? AND name = ?",
                    (cid, note, name))
        n = conn.execute(
            "SELECT COUNT(*) AS n FROM note_likes WHERE city = ? AND note = ?",
            (cid, note)).fetchone()["n"]
        self._send(200, {"ok": True, "note": note, "name": name,
                         "liked": want, "count": int(n)})

    def api_comment(self):
        """v12：给一条心事留言。body: {city, name, note, text}（text ≤ 300 字）。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        note = str(data.get("note") or "").strip()[:96]
        text = str(data.get("text") or "").strip()
        text = "".join(ch for ch in text if ord(ch) >= 32 or ch == "\n").strip()[:300]
        if not cid or not name or not note or not text:
            return self._fail(400, "city, name, note and text are required")
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        if conn.execute(
                "SELECT 1 FROM notes WHERE city = ? AND id = ? AND deleted = 0",
                (cid, note)).fetchone() is None:
            return self._fail(404, "no_such_note")
        ts = now()
        with conn:
            conn.execute(
                "INSERT INTO members (city, name, joined, seen) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen",
                (cid, name, ts, ts))
            cur = conn.execute(
                "INSERT INTO note_comments (city, note, name, text, ts) VALUES (?, ?, ?, ?, ?)",
                (cid, note, name, text, ts))
            cid_row = cur.lastrowid
            mention_names = extract_mentions(conn, cid, text, name)
            for mn in mention_names:
                conn.execute(
                    "INSERT INTO note_mentions (city, note, comment_id, from_n, to_n, text, ts, seen) "
                    "VALUES (?, ?, ?, ?, ?, ?, ?, 0)",
                    (cid, note, int(cid_row), name, mn, text[:200], ts))
        self._send(200, {"ok": True, "comment": {
            "id": int(cid_row), "note": note, "by": name, "text": text, "ts": ts},
            "mentions": mention_names})

    def api_gift(self):
        """v12：把兑换好的装饰送给城里某位好友。body: {city, from, to, decor}。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        frm = clean_name(data.get("from"))
        to = clean_name(data.get("to"))
        decor = str(data.get("decor") or "").strip()
        if not cid or not frm or not to or not decor:
            return self._fail(400, "city, from, to and decor are required")
        if frm == to:
            return self._fail(400, "cannot_gift_self")
        if not re.fullmatch(r"[a-z0-9_]{1,24}", decor):
            return self._fail(400, "bad_decor")
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        ts = now()
        with conn:
            cur = conn.execute(
                "INSERT INTO decor_gifts (city, from_n, to_n, decor, ts, claimed) "
                "VALUES (?, ?, ?, ?, ?, 0)", (cid, frm, to, decor, ts))
            gid = cur.lastrowid
        self._send(200, {"ok": True, "gift": {
            "id": int(gid), "from": frm, "to": to, "decor": decor, "ts": ts}})

    def api_gift_claim(self):
        """v12：收礼人确认收到（之后 /pull 不再重复下发）。body: {city, name, ids:[...]}。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        raw_ids = data.get("ids") or []
        if not cid or not name or not isinstance(raw_ids, list):
            return self._fail(400, "city, name and ids are required")
        ids = [num(x, -1) for x in raw_ids[:100]]
        ids = [x for x in ids if x > 0]
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        n = 0
        if ids:
            with conn:
                marks = ",".join("?" * len(ids))
                cur = conn.execute(
                    "UPDATE decor_gifts SET claimed = 1 "
                    "WHERE city = ? AND to_n = ? AND claimed = 0 AND id IN (%s)" % marks,
                    [cid, name] + ids)
                n = cur.rowcount
        self._send(200, {"ok": True, "claimed": int(n)})

    def api_react(self):
        """v13：给一条心事点表情回应（🌸☕💡😢🎉❤️，可多选，再点取消）。
        body: {city, name, note, emoji, on?}；不传 on = 切换。返回该表情最新回应数。"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        note = str(data.get("note") or "").strip()[:96]
        emoji = str(data.get("emoji") or "").strip()
        if emoji not in REACTION_EMOJIS:
            return self._fail(400, "bad_emoji")
        if not cid or not name or not note:
            return self._fail(400, "city, name and note are required")
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        if conn.execute(
                "SELECT 1 FROM notes WHERE city = ? AND id = ? AND deleted = 0",
                (cid, note)).fetchone() is None:
            return self._fail(404, "no_such_note")
        have = conn.execute(
            "SELECT 1 FROM note_reactions WHERE city = ? AND note = ? AND name = ? AND emoji = ?",
            (cid, note, name, emoji)).fetchone() is not None
        if "on" in data and data.get("on") is not None:
            want = bool(data.get("on"))
        else:
            want = not have
        ts = now()
        with conn:
            conn.execute(
                "INSERT INTO members (city, name, joined, seen) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen",
                (cid, name, ts, ts))
            if want:
                conn.execute(
                    "INSERT INTO note_reactions (city, note, name, emoji, ts) VALUES (?, ?, ?, ?, ?) "
                    "ON CONFLICT(city, note, name, emoji) DO UPDATE SET ts = excluded.ts",
                    (cid, note, name, emoji, ts))
            else:
                conn.execute(
                    "DELETE FROM note_reactions WHERE city = ? AND note = ? AND name = ? AND emoji = ?",
                    (cid, note, name, emoji))
        n = conn.execute(
            "SELECT COUNT(*) AS n FROM note_reactions WHERE city = ? AND note = ? AND emoji = ?",
            (cid, note, emoji)).fetchone()["n"]
        self._send(200, {"ok": True, "note": note, "emoji": emoji, "name": name,
                         "reacted": want, "count": int(n)})

    def api_mention_ack(self):
        """v13：被 @ 的人确认看到了（之后 /pull 与 /updates 不再重复提醒）。
        body: {city, name, ids:[...]}"""
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        raw_ids = data.get("ids") or []
        if not cid or not name or not isinstance(raw_ids, list):
            return self._fail(400, "city, name and ids are required")
        ids = [num(x, -1) for x in raw_ids[:100]]
        ids = [x for x in ids if x > 0]
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        n = 0
        if ids:
            with conn:
                marks = ",".join("?" * len(ids))
                cur = conn.execute(
                    "UPDATE note_mentions SET seen = 1 "
                    "WHERE city = ? AND to_n = ? AND seen = 0 AND id IN (%s)" % marks,
                    [cid, name] + ids)
                n = cur.rowcount
        self._send(200, {"ok": True, "acked": int(n)})

    def api_weekly(self, query):
        """v13：城市周报明信片 —— 近 7 天的新心事 / 新留言 / 新点赞 / 表情回应 / 礼物、
        最受喜欢的一条、最新留言、最活跃的人。GET /weekly?city=<代号>&name=<我>"""
        cid = q((query.get("city") or [""])[0], MAX_CITY)
        name = clean_name((query.get("name") or [""])[0])
        if not cid:
            return self._fail(400, "city is required")
        conn = db()
        city = conn.execute(
            'SELECT id, name, seq, created, "by", points FROM cities WHERE id = ?', (cid,)).fetchone()
        if city is None:
            return self._fail(404, "no_such_harbor")
        end = now()
        start = end - 7 * 86400

        def one(sql, args=()):
            return int(conn.execute(sql, args).fetchone()[0] or 0)

        new_notes = one('SELECT COUNT(*) FROM notes WHERE city = ? AND deleted = 0 AND ts >= ? AND ts <= ?', (cid, start, end))
        new_comments = one("SELECT COUNT(*) FROM note_comments WHERE city = ? AND ts >= ? AND ts <= ?", (cid, start, end))
        new_likes = one("SELECT COUNT(*) FROM note_likes WHERE city = ? AND ts >= ? AND ts <= ?", (cid, start, end))
        new_reactions = one("SELECT COUNT(*) FROM note_reactions WHERE city = ? AND ts >= ? AND ts <= ?", (cid, start, end))
        new_gifts = one("SELECT COUNT(*) FROM decor_gifts WHERE city = ? AND ts >= ? AND ts <= ?", (cid, start, end))
        total_notes = one('SELECT COUNT(*) FROM notes WHERE city = ? AND deleted = 0', (cid,))
        members = [r["name"] for r in conn.execute(
            "SELECT name FROM members WHERE city = ? ORDER BY joined, name", (cid,))]
        top_note = None
        for where, args in ((" AND n.ts >= ? AND n.ts <= ?", (start, end)), ("", ())):
            r = conn.execute(
                'SELECT n.id, n.text, n."by" AS by, n.ts, COUNT(l.name) AS likes '
                "FROM notes n LEFT JOIN note_likes l ON l.city = n.city AND l.note = n.id "
                "WHERE n.city = ? AND n.deleted = 0" + where +
                " GROUP BY n.id ORDER BY likes DESC, n.ts DESC LIMIT 1",
                (cid,) + args).fetchone()
            if r is not None and (True if where else int(r["likes"] or 0) > 0):
                top_note = {"id": r["id"], "text": r["text"][:120], "by": r["by"] or "",
                            "likes": int(r["likes"] or 0), "ts": int(r["ts"] or 0)}
                break
        rc = conn.execute(
            "SELECT c.name, c.text, c.note, c.ts FROM note_comments c "
            "WHERE c.city = ? AND c.ts >= ? AND c.ts <= ? ORDER BY c.ts DESC, c.id DESC LIMIT 1",
            (cid, start, end)).fetchone()
        top_comment = None
        if rc is not None:
            top_comment = {"by": rc["name"], "text": rc["text"][:120],
                           "note": rc["note"], "ts": int(rc["ts"] or 0)}
        active = {}
        for sql in (
            'SELECT "by" AS k, COUNT(*) AS n FROM notes WHERE city = ? AND deleted = 0 AND ts >= ? AND ts <= ? GROUP BY "by"',
            "SELECT name AS k, COUNT(*) AS n FROM note_comments WHERE city = ? AND ts >= ? AND ts <= ? GROUP BY name",
            "SELECT name AS k, COUNT(*) AS n FROM note_likes WHERE city = ? AND ts >= ? AND ts <= ? GROUP BY name",
            "SELECT name AS k, COUNT(*) AS n FROM note_reactions WHERE city = ? AND ts >= ? AND ts <= ? GROUP BY name",
            "SELECT name AS k, COUNT(*) AS n FROM chat WHERE city = ? AND ts >= ? AND ts <= ? GROUP BY name",
        ):
            for r in conn.execute(sql, (cid, start, end)):
                if r["k"]:
                    active[r["k"]] = active.get(r["k"], 0) + int(r["n"] or 0)
        most_active = None
        if active:
            top_name = sorted(active.items(), key=lambda kv: (-kv[1], kv[0]))[0]
            most_active = {"name": top_name[0], "count": int(top_name[1])}
        self._send(200, {
            "ok": True, "code": cid, "name": city["name"] or cid,
            "owner": city["by"] or "", "start": start, "end": end,
            "new_notes": new_notes, "new_comments": new_comments, "new_likes": new_likes,
            "new_reactions": new_reactions, "new_gifts": new_gifts,
            "total_notes": total_notes, "members": members,
            "points": int(city["points"] or 0),
            "top_note": top_note, "top_comment": top_comment, "most_active": most_active,
            "titles": titles_for(conn, cid),
        })

    def api_chat(self):
        """共建港湾里的小聊天 / 礼物：写一条消息，挂上这座城的下一个序号。

        body: {city, name, text, kind:"chat"|"gift"|"flower", to:"收礼人"}
        kind = gift/flower 时 text 是礼物盒里的 emoji，to 是收礼人；
        客户端把"收礼人点击后才揭晓"放在本地做（服务器只负责存和转发）。
        """
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        name = clean_name(data.get("name"))
        text = q(data.get("text"), 240)
        kind = q(data.get("kind"), 16) or "chat"
        to_name = clean_name(data.get("to"))
        if not cid or not name or not text:
            return self._fail(400, "city, name and text are required")
        conn = db()
        if conn.execute("SELECT 1 FROM cities WHERE id = ?", (cid,)).fetchone() is None:
            return self._fail(404, "no_such_harbor")
        with conn:
            conn.execute(
                "INSERT INTO members (city, name, joined, seen) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen",
                (cid, name, now(), now()),
            )
            seq = bump_seq(conn, cid)
            cur = conn.execute(
                'INSERT INTO chat (city, name, text, ts, seq, kind, to_name) '
                "VALUES (?, ?, ?, ?, ?, ?, ?)",
                (cid, name, text, now(), seq, kind, to_name),
            )
            row = conn.execute("SELECT * FROM chat WHERE id = ?", (cur.lastrowid,)).fetchone()
        self._send(200, {"ok": True, "msg": row_to_chat(row), "since": seq})

    def api_push(self):
        data = self._body()
        cid = q(data.get("city"), MAX_CITY)
        # v10：用 clean_name（跟 by 同一套规整），作者保护要靠 name == by 比出来，
        # 两边规整方式不一样的话，带控制字符的昵称会把自己写的笔记判成"别人的"
        name = clean_name(data.get("name"))
        if not cid:
            return self._fail(400, "city is required")
        if not name:
            return self._fail(400, "name is required")
        raw_notes = data.get("notes") or []
        raw_cells = data.get("cells") or []
        if not isinstance(raw_notes, list) or not isinstance(raw_cells, list):
            return self._fail(400, "notes/cells must be arrays")

        conflicts = []
        accepted = 0
        skipped = 0         # v10：别人的笔记（整条忽略、原样不动）计了几条
        conn = db()
        # 城只能由 /create 开：代号不存在就拒，免得手抖推错把空城建到看板上
        city_row = conn.execute('SELECT "by" FROM cities WHERE id = ?', (cid,)).fetchone()
        if city_row is None:
            return self._fail(404, "no_such_harbor")
        city_owner = clean_name(city_row["by"])
        with conn:
            conn.execute(
                "INSERT INTO members (city, name, joined, seen) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(city, name) DO UPDATE SET seen = excluded.seen",
                (cid, name, now(), now()),
            )

            # ---- 1) 先落"格子归属"：一格只能被一个人占，后来的人拿 conflict
            for raw in raw_cells[:2000]:
                if not isinstance(raw, dict):
                    continue
                page = max(0, num(raw.get("page")))
                gx, gz = num(raw.get("gx")), num(raw.get("gz"))
                deleted = flag(raw.get("deleted"))
                owner = cell_owner(conn, cid, page, gx, gz)
                if owner is not None and owner != name:
                    # 别人占着的格：不写，回报给客户端去挑别的地方
                    conflicts.append({"gx": gx, "gz": gz, "page": page, "by": owner})
                    continue
                if owner is None:
                    # v10：这格上要是已经有别人的**活笔记**（cells 行丢了 / 被误释放），
                    # 也不能让后来的人凭一句 cells 就抢走 —— 归属以活笔记为准。
                    other = conn.execute(
                        'SELECT "by" FROM notes WHERE city = ? AND page = ? AND gx = ? AND gz = ? '
                        'AND deleted = 0 AND "by" != ? AND "by" != \'\' LIMIT 1',
                        (cid, page, gx, gz, name)).fetchone()
                    if other is not None:
                        conflicts.append({"gx": gx, "gz": gz, "page": page,
                                          "by": other["by"]})
                        continue
                put_cell(conn, cid, page, gx, gz, name, deleted)
                accepted += 1

            # ---- 2) 再落笔记：同 id 覆盖（最新 ts 胜），跨人占格要冲突，
            #        而且 v10 起**只能动自己署名的笔记**（见下面的作者保护）
            for raw in raw_notes[:2000]:
                if not isinstance(raw, dict):
                    continue
                note = norm_note(raw, name)
                if not note["text"] and not note["deleted"]:
                    continue
                # ---- v10 作者保护（12-19 两台设备"文字一样、房子位置不一样"的事故）
                #    客户端 `_push_shared` 每次把整份本地笔记推上来（main.gd: push(_notes, [])），
                #    里面混着别人的心事，而那份副本可能是别的设备上的旧坐标 / 旧副本。
                #    以前服务器照单全收（同 id 覆盖，只比 ts；搬家又不改 ts），于是谁的副本新
                #    就谁说了算，两台设备的房子位置来回翻。现在的规矩：
                #      · 服务器上已有这条、署的是别人 → **整条跳过**：不改 gx/gz/text/mood/ts/
                #        deleted，不动格子，不算 accepted，也不进 conflicts（不是"抢占冲突"，
                #        客户端不需要为它挪房子）。
                #      · 服务器上还没有这条 → 只有署名 = 推送者 才允许建房（不能替别人盖房、
                #        也不能给自己不认识的 id 冒个别人的名字塞进来）。
                #      · 老库里署名是空的（v3 之前的数据）→ 归给推送者，别让这些笔记永远动不了。
                existing = conn.execute(
                    'SELECT "by", ts, seq, gx, gz, page FROM notes WHERE city = ? AND id = ?',
                    (cid, note["id"])).fetchone()
                if existing is None:
                    if note["by"] != name:
                        skipped += 1
                        continue
                else:
                    owner_by = clean_name(existing["by"])
                    if owner_by and owner_by != name:
                        # v14：共建城发起人（cities.by == 推送者）可以修改本城已有旧昵称/成员署名的笔记，
                        # 但保留原作者署名（不改 by），也不放行普通成员改别人的笔记。
                        if city_owner != name:
                            skipped += 1
                            continue
                        note["by"] = owner_by
                    else:
                        # 服务器说了算：自己的笔记只能署自己的名（推送里写别人的名字也改不动它）
                        note["by"] = name
                # ---- 0) 同内容的幽灵副本（v8）：同一个人、同一页、同一秒、同一句话
                #    只可能是同一条心事 —— 以前搬家会按新坐标另算一个 id，服务器把
                #    旧坐标那条也留着，于是同一栋楼变成两栋，不同设备各留一份、
                #    看到的房子位置还不一样（12-18 好友画面不一致事故）。
                #    统一规则：id 大的当正本，id 小的副本直接丢掉；所有端算出来一样，不会来回翻。
                dup_cells = []
                if note["text"] and not note["deleted"]:
                    dups = conn.execute(
                        'SELECT id, gx, gz, page FROM notes WHERE city = ? AND "by" = ? '
                        "AND page = ? AND ts = ? AND text = ? AND id != ? AND deleted = 0 "
                        "ORDER BY id DESC",
                        (cid, note["by"], note["page"], note["ts"], note["text"],
                         note["id"])).fetchall()
                    if dups:
                        if str(dups[0]["id"]) > note["id"]:
                            continue          # 手里这条是旧副本，正本已经在服务器上
                        for d in dups:
                            dup_cells.append((int(d["gx"]), int(d["gz"]), int(d["page"])))
                owner = cell_owner(conn, cid, note["page"], note["gx"], note["gz"])
                if owner is not None and owner != note["by"]:
                    # v21：共建港湾里其他成员可以在别人的**住宅**上加一层 ——
                    # 同格已有活笔记、颜色相同、双方都是住宅（home / 空 kind）就放行；
                    # 格子归属仍留在原房主名下（不抢格），别的冲突照旧。
                    floor_ok = False
                    if not note["deleted"] and note["kind"] in ("", "home"):
                        ex = conn.execute(
                            'SELECT mood, kind FROM notes WHERE city = ? AND page = ? '
                            'AND gx = ? AND gz = ? AND deleted = 0 LIMIT 1',
                            (cid, note["page"], note["gx"], note["gz"])).fetchone()
                        if ex is not None and int(ex["mood"]) == int(note["mood"]) \
                                and (str(ex["kind"] or "home") in ("", "home")):
                            floor_ok = True
                    if not floor_ok:
                        conflicts.append({"gx": note["gx"], "gz": note["gz"],
                                           "page": note["page"], "by": owner,
                                           "id": note["id"]})
                        continue
                old = existing        # 上面作者保护那步已经查过了，直接用
                if old is not None and note["ts"] < int(old["ts"]):
                    continue          # 旧版本，让已经写下的"最新 ts"留着
                # 正本到了：把同内容的旧副本删掉（它们占的旧格下面统一释放）
                for d in dup_cells:
                    conn.execute(
                        'DELETE FROM notes WHERE city = ? AND "by" = ? AND page = ? AND ts = ? '
                        "AND text = ? AND id != ?",
                        (cid, note["by"], note["page"], note["ts"], note["text"], note["id"]))
                seq = bump_seq(conn, cid)
                conn.execute(
                    'INSERT INTO notes (city, id, text, ts, mood, gx, gz, kind, page, face, "by", seq, deleted) '
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) "
                    'ON CONFLICT(city, id) DO UPDATE SET text = excluded.text, ts = excluded.ts, '
                    "mood = excluded.mood, gx = excluded.gx, gz = excluded.gz, kind = excluded.kind, "
                    'page = excluded.page, face = excluded.face, "by" = excluded."by", '
                    "seq = excluded.seq, deleted = excluded.deleted",
                    (cid, note["id"], note["text"], note["ts"], note["mood"], note["gx"],
                     note["gz"], note["kind"], note["page"], note["face"], note["by"],
                     seq, note["deleted"]),
                )
                # 搬过家 / 删了副本：旧坐标的格子如果没人住了就释放
                if old is not None and (int(old["gx"]) != note["gx"]
                                        or int(old["gz"]) != note["gz"]
                                        or int(old["page"]) != note["page"]):
                    cell_release_if_empty(conn, cid, int(old["page"]), int(old["gx"]),
                                          int(old["gz"]), note["by"])
                for (ogx, ogz, opg) in dup_cells:
                    cell_release_if_empty(conn, cid, opg, ogx, ogz, note["by"])
                # 笔记本身占一格（同格同人 = 同一栋楼的另一层，允许）。
                # v8：原点 (0,0) 也算 —— 以前写 `if gx or gz or page`，原点那格
                # 永远不登记归属，谁都能往上面盖，两边的房子就叠在一起各画各的。
                if note["deleted"]:
                    cell_release_if_empty(conn, cid, note["page"], note["gx"],
                                          note["gz"], note["by"])
                elif cell_owner(conn, cid, note["page"], note["gx"], note["gz"]) is None:
                    put_cell(conn, cid, note["page"], note["gx"], note["gz"],
                             note["by"], 0)
                accepted += 1

            top = conn.execute("SELECT seq FROM cities WHERE id = ?", (cid,)).fetchone()["seq"]
        self._send(200, {
            "ok": True,
            "since": int(top),
            "accepted": accepted,
            "conflicts": conflicts,
            "skipped": skipped,      # v10：别人的笔记（忽略掉、服务器上一个字都不改）
        })


# ---------------------------------------------------------------------------
# 启动
# ---------------------------------------------------------------------------
# 虚拟网卡（装了 VirtualBox / Hyper-V / WSL / VMware / 各种 VPN 就会有）：
# 这些地址只有本机能连，好友拿着它永远都"没找到服务器"。
# 12-17 真事故：服务器窗口把 192.168.56.1（VirtualBox Host-Only）和真实
# WiFi 地址 10.2.74.85 并排印出来，好友填了前者，请求根本到不了这台电脑。
_VIRT_RE = re.compile(
    r"virtualbox|vbox|hyper-v|vmware|virtual|vethernet|wsl|docker|"
    r"tap-|tun\b|wintun|tailscale|zerotier|hamachi|radmin|npcap|loopback|"
    r"bluetooth|蓝牙|vmnet|host-only",
    re.I,
)


def _default_route_ip() -> str:
    """问系统一句"出网走哪块网卡"——得到的那个是本机真实的局域网地址。"""
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.settimeout(0.5)
        try:
            sock.connect(("8.8.8.8", 80))      # 不会真的发包，只为问一句"我在哪个网段"
            return sock.getsockname()[0]
        finally:
            sock.close()
    except Exception:
        return ""


def _socket_ips():
    """兜底：UDP 探路由 + 主机名解析。"""
    ips = set()
    ip = _default_route_ip()
    if ip:
        ips.add(ip)
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ips.add(info[4][0])
    except Exception:
        pass
    return sorted(ip for ip in ips
                  if not ip.startswith("127.") and not ip.startswith("0.")
                  and not ip.startswith("169.254."))


_IPV4_RE = re.compile(r"\b(\d{1,3}(?:\.\d{1,3}){3})\b")


def _win_adapters():
    """Windows：解析 `ipconfig /all` 拿每块网卡的 IP + 描述。
    不用 PowerShell（Get-NetAdapter 在有些机器上要十几秒，启动会卡住）；
    ipconfig 几十毫秒就回来，且中英文系统都能认（按「IPv4」/「描述|Description」字段抓）。
    失败返回 []，上层用 socket 兜底。"""
    if os.name != "nt":
        return []
    try:
        r = subprocess.run(["ipconfig", "/all"], capture_output=True, timeout=6)
    except Exception:
        return []
    raw = r.stdout or b""
    text = ""
    for enc in ("mbcs", "gbk", "utf-8"):
        try:
            text = raw.decode(enc)
            break
        except Exception:
            continue
    if not text:
        text = raw.decode("utf-8", errors="replace")

    out = []
    cur = None
    for line in text.splitlines():
        if not line.strip():
            continue
        # 网卡标题行：顶格、不是以空白开头、以冒号结尾（"以太网适配器 以太网 2:" / "Ethernet adapter Ethernet:"）
        if not line[:1].isspace() and line.rstrip().endswith(":") and "适配器" in line or \
                (not line[:1].isspace() and line.rstrip().endswith(":") and "adapter" in line.lower()):
            cur = {"alias": "", "desc": "", "ip": "", "status": "", "up": True}
            title = line.rstrip()[:-1].strip()
            for sep in ("适配器", "adapter"):
                if sep in title:
                    title = title.split(sep, 1)[1].strip()
                    break
            cur["alias"] = title
            out.append(cur)
            continue
        if cur is None:
            continue
        s = line.strip()
        low = s.lower()
        lowkey = s.split(":")[0] if ":" in s else s
        # 中文字段带点（"描述. . . ."），先去掉点再看关键字
        key = s.split(":")[0].replace(".", "").strip() if ":" in s else ""
        val = s.split(":", 1)[1].strip() if ":" in s else ""
        if key.startswith("描述") or key.lower().startswith("description"):
            cur["desc"] = val
        elif "ipv4" in low and "地址" in key or low.startswith("ipv4 address") or ("ipv4" in key.lower()):
            m = _IPV4_RE.search(val)
            if m:
                cur["ip"] = m.group(1)
        elif key.startswith("媒体状态") or key.lower().startswith("media state"):
            cur["status"] = val
            if "断开" in val or "disconnected" in val.lower():
                cur["up"] = False
        elif key.startswith("自动配置已启用") or key.lower().startswith("autoconfiguration enabled"):
            cur["auto"] = val
    return [a for a in out if a.get("ip")]


def lan_adapters():
    """本机内网 IPv4，带网卡信息，排好序：出网那块物理网卡第一，其余物理网卡其次，
    虚拟网卡（VirtualBox / Hyper-V / 蓝牙…）垫底。每项：
    {ip, alias, desc, virtual, up}"""
    route_ip = _default_route_ip()
    found = {}
    for d in _win_adapters():
        ip = str(d.get("ip") or "").strip()
        if not ip:
            continue
        alias = str(d.get("alias") or "").strip()
        desc = str(d.get("desc") or "").strip()
        virt = bool(_VIRT_RE.search(desc) or _VIRT_RE.search(alias))
        found[ip] = {"ip": ip, "alias": alias, "desc": desc, "virtual": virt,
                     "up": bool(d.get("up", True))}
    for ip in _socket_ips():
        if ip not in found:
            found[ip] = {"ip": ip, "alias": "", "desc": "", "virtual": False, "up": True}
    out = list(found.values())
    out.sort(key=lambda a: (a["ip"] != route_ip, a["virtual"], not a["up"], a["ip"]))
    return out


def local_ips():
    """本机所有内网 IPv4（字符串列表，已按"物理网卡在前"排好）。"""
    return [a["ip"] for a in lan_adapters()]


def banner(host: str, port: int):
    ad = lan_adapters()
    real = [a for a in ad if not a["virtual"] and a["up"]]
    virt = [a for a in ad if a["virtual"] or not a["up"]]
    line = "=" * 62
    print(line)
    print(" 记忆港湾 · 局域网共建服务器  v%s" % VERSION)
    print(line)
    print(" 数据文件：%s" % DB_PATH)
    print(" 监听地址：%s:%d%s" % (host, port, "（所有网卡）" if host in ("0.0.0.0", "") else "（只本机能连）"))
    print("")
    if host == "127.0.0.1":
        print(" 你指定了 --host 127.0.0.1：只有本机能连，好友连不进来！")
        print(" 想给好友连，去掉 --host 127.0.0.1 重新启动。")
    elif real:
        print(" ★ 给好友填这个地址（只要和你在同一个 WiFi / 路由器下）：")
        for a in real:
            who = ("  ← %s" % a["alias"]) if a["alias"] else ""
            print("     http://%s:%d%s" % (a["ip"], port, who))
        print("   （好友端的「服务器地址」框里填整行 http://IP:端口，名字随便写，然后点「连上并同步」）")
    else:
        print("  ⚠ 没找到可用的物理网卡地址 —— 先确认电脑连上了 WiFi；也可以 ipconfig 自己看。")
    if virt:
        print("")
        print(" 下面这些是本机的虚拟网卡，只有这台电脑自己能连，千万别发给好友：")
        for a in virt:
            tag = a["desc"] or a["alias"] or "虚拟网卡"
            print("     http://%s:%d   （%s，好友填了会显示「没找到服务器」）" % (a["ip"], port, tag))
    print("")
    print(" 好友点了还显示「没找到服务器」？多半是 Windows 防火墙挡了：")
    print("     双击 server\\allow_firewall.bat（会弹管理员确认），放行端口 %d；" % port)
    print("     并确认两台设备连的是同一个 WiFi（校园网/公共 WiFi 可能禁止设备互访）。")
    print(" 也可以填这台机器自己的名字：http://%s:%d" % (socket.gethostname(), port))
    print("")
    print(" 浏览器打开  http://127.0.0.1:%d/  就能看见服务器里有什么（看板）" % port)
    print(" 新建一座港湾：游戏里「共建港湾 → 新建一座」，或 curl -X POST http://127.0.0.1:%d/create" % port)
    print(" 停止服务：Ctrl + C")
    print(line)
    sys.stdout.flush()


def run_self_check() -> int:
    """只跑二维码自检，不建库不监听（CI / 排错用）。"""
    print("记忆港湾 · 二维码编码器自检  v%s" % VERSION)
    ok = qr_self_check()
    return 0 if ok else 1


def resolve_token(arg_token: str) -> str:
    """口令来源优先级：--token > 环境变量 HARBOR_TOKEN > token.txt（脚本同目录 / 数据库同目录）。"""
    t = (arg_token or "").strip()
    if not t:
        t = (os.environ.get("HARBOR_TOKEN") or "").strip()
    if not t:
        for d in (os.path.dirname(os.path.abspath(__file__)), os.path.dirname(DB_PATH)):
            p = os.path.join(d, TOKEN_FILE_NAME)
            try:
                if os.path.isfile(p):
                    with open(p, "r", encoding="utf-8") as f:
                        t = f.read().strip()
                    if t:
                        break
            except OSError:
                pass
    return t


def resolve_admin_key(arg_key: str) -> str:
    """管理口令来源：--admin-key > 环境变量 HARBOR_ADMIN_KEY > admin_key.txt（脚本 / 数据库目录）。"""
    t = (arg_key or "").strip()
    if not t:
        t = (os.environ.get("HARBOR_ADMIN_KEY") or "").strip()
    if not t:
        for d in (os.path.dirname(os.path.abspath(__file__)), os.path.dirname(DB_PATH)):
            p = os.path.join(d, ADMIN_FILE_NAME)
            try:
                if os.path.isfile(p):
                    with open(p, "r", encoding="utf-8") as f:
                        t = f.read().strip()
                    if t:
                        break
            except OSError:
                pass
    return t


def main():
    global DB_PATH, LISTEN_HOST, LISTEN_PORT, LAN_IPS, TOKEN, ADMIN_KEY
    ap = argparse.ArgumentParser(
        description="记忆港湾 · 局域网共建服务器（零第三方依赖）")
    ap.add_argument("--host", default="0.0.0.0",
                    help="监听地址，默认 0.0.0.0（所有网卡，好友才连得上）；"
                         "只给本机用写 127.0.0.1")
    ap.add_argument("--port", type=int, default=8000, help="端口，默认 8000")
    ap.add_argument("--db", default=DB_PATH,
                    help="SQLite 文件路径，默认同目录 harbor.db；试玩/测试可以指到临时文件")
    ap.add_argument("--admin-key", default="",
                    help="管理口令（浏览器看板 / 用户反馈页用）；不传则看环境变量 "
                         "HARBOR_ADMIN_KEY、脚本同目录 / 数据库同目录下的 admin_key.txt")
    ap.add_argument("--token", default="",
                    help="访问口令（放到公网时务必设置）；不传则依次看环境变量 "
                         "HARBOR_TOKEN、脚本同目录 / 数据库同目录下的 token.txt")
    ap.add_argument("--self-check", action="store_true",
                    help="只跑二维码编码器自检，然后退出")
    args = ap.parse_args()

    if args.self_check:
        return run_self_check()

    DB_PATH = os.path.abspath(args.db)
    TOKEN = resolve_token(args.token)
    ADMIN_KEY = resolve_admin_key(args.admin_key)
    LISTEN_HOST, LISTEN_PORT = args.host, args.port
    LAN_IPS = local_ips()
    init_db()
    banner(args.host, args.port)
    if ADMIN_KEY:
        print(" 管理口令：已启用（看板 / 用户反馈：浏览器打开 /?k=管理口令）")
    if TOKEN:
        print(" 访问口令：已启用（看板需带 ?k=口令；接口需带 X-Harbor-Token 或 ?k=）")
    else:
        print(" 访问口令：未设置（谁连上都能读写 —— 只适合放在局域网；放公网请设 token.txt）")
    sys.stdout.flush()

    try:
        httpd = ThreadingHTTPServer((args.host, args.port), HarborHandler)
    except OSError as exc:
        print("端口 %d 起不来：%s" % (args.port, exc))
        print("可能是已经有服务在跑，或者被占用了 —— 换一个：python harbor_server.py --port 8001")
        return 1

    httpd.daemon_threads = True
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\n收工。数据已经写在 %s 里了。" % DB_PATH)
    finally:
        httpd.server_close()
        # 关服务时把 WAL 合并回主库：这样"停掉 → 拷 harbor.db"就是完整的一份，
        # 不会因为最近几条心事还躺在 -wal 里而丢。
        try:
            conn = db()
            conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
            conn.commit()
        except Exception as exc:
            print("收尾合并 WAL 失败（不影响已写入的数据）：%s" % exc)
    return 0


if __name__ == "__main__":
    sys.exit(main())
