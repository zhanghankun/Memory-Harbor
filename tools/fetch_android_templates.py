#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从远端 Godot export_templates.tpz 里用 HTTP Range 只抠出 Android 模板 apk。

全量 tpz 约 1.28GB；Android 两个 apk 加起来约 120MB。
tpz 本身就是 zip，中央目录在文件末尾，可以分段读取。
"""
import os
import struct
import sys
import urllib.request
import zlib

URL = ("https://godot-releases.nbg1.your-objectstorage.com/"
       "4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz")
DEST = os.path.expanduser(
    r"~\AppData\Roaming\Godot\export_templates\4.7.2.stable")
WANT = tuple(sys.argv[1:]) or ("android_debug.apk", "android_release.apk")

# 走环境变量里的本地代理
_proxy = os.environ.get("https_proxy") or os.environ.get("HTTPS_PROXY")
_opener = urllib.request.build_opener(
    urllib.request.ProxyHandler({"https": _proxy, "http": _proxy})
    if _proxy else urllib.request.ProxyHandler({}))
urllib.request.install_opener(_opener)


def rng(url, start, end):
    """读取 [start, end] 闭区间字节。"""
    req = urllib.request.Request(url, headers={"Range": f"bytes={start}-{end}"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def size_of(url):
    req = urllib.request.Request(url, method="HEAD")
    with urllib.request.urlopen(req, timeout=60) as r:
        return int(r.headers["Content-Length"])


def parse_zip64_extra(extra, need):
    """need: dict 名 -> 是否待填 (0xFFFFFFFF)。返回补全后的 dict。"""
    i = 0
    while i + 4 <= len(extra):
        hid, hsz = struct.unpack("<HH", extra[i:i + 4])
        body = extra[i + 4:i + 4 + hsz]
        if hid == 0x0001:
            p = 0
            for k in ("usize", "csize", "lho"):
                if need.get(k) and p + 8 <= len(body):
                    need[k] = struct.unpack("<Q", body[p:p + 8])[0]
                    p += 8
        i += 4 + hsz
    return need


def main():
    total = size_of(URL)
    print(f"[i] 远端文件 {total/1048576:.0f} MB")
    tail_len = min(total, 128 * 1024)
    tail = rng(URL, total - tail_len, total - 1)

    # 找 EOCD（可能带注释，从后往前找）
    eocd = -1
    for i in range(len(tail) - 22, -1, -1):
        if tail[i:i + 4] == b"PK\x05\x06":
            eocd = i
            break
    if eocd < 0:
        print("[!] 找不到 EOCD"); sys.exit(1)

    cdsize, cdoff = struct.unpack("<II", tail[eocd + 12:eocd + 20])
    # zip64 EOCD
    if cdoff == 0xFFFFFFFF or cdsize == 0xFFFFFFFF:
        for i in range(eocd - 20, -1, -1):
            if tail[i:i + 4] == b"PK\x06\x06":
                cdsize, cdoff = struct.unpack("<QQ", tail[i + 40:i + 56])
                break
    print(f"[i] 中央目录 {cdsize/1024:.0f} KB @ {cdoff}")

    cd = rng(URL, cdoff, cdoff + cdsize - 1)

    entries = {}
    p = 0
    while p + 46 <= len(cd) and cd[p:p + 4] == b"PK\x01\x02":
        method = struct.unpack("<H", cd[p + 10:p + 12])[0]
        csize, usize = struct.unpack("<II", cd[p + 20:p + 28])
        nlen, elen, clen = struct.unpack("<HHH", cd[p + 28:p + 34])
        lho = struct.unpack("<I", cd[p + 42:p + 46])[0]
        name = cd[p + 46:p + 46 + nlen].decode("utf-8", "replace")
        extra = cd[p + 46 + nlen:p + 46 + nlen + elen]
        need = {"usize": usize, "csize": csize, "lho": lho}
        if 0xFFFFFFFF in (usize, csize, lho):
            need = parse_zip64_extra(extra, {k: (v == 0xFFFFFFFF)
                                            for k, v in need.items()})
            need = {k: (v if not isinstance(v, bool) else None)
                    for k, v in need.items()}
            # 重新取一次，bool 情况说明不需要 zip64
            need = parse_zip64_extra(extra, {
                "usize": usize == 0xFFFFFFFF,
                "csize": csize == 0xFFFFFFFF,
                "lho": lho == 0xFFFFFFFF})
            usize = need["usize"] if usize == 0xFFFFFFFF else usize
            csize = need["csize"] if csize == 0xFFFFFFFF else csize
            lho = need["lho"] if lho == 0xFFFFFFFF else lho
        base = name.rsplit("/", 1)[-1]
        if base in WANT:
            entries[base] = (lho, csize, usize, method)
        p += 46 + nlen + elen + clen

    print(f"[i] 命中 {len(entries)} 个: {sorted(entries)}")
    if len(entries) < len(WANT):
        print("[!] 模板不全"); sys.exit(2)

    os.makedirs(DEST, exist_ok=True)
    for base, (lho, csize, usize, method) in entries.items():
        hdr = rng(URL, lho, lho + 29)
        nlen, elen = struct.unpack("<HH", hdr[26:30])
        data_start = lho + 30 + nlen + elen
        out = os.path.join(DEST, base)
        print(f"[>] {base}: {usize/1048576:.1f} MB "
              f"({'store' if method == 0 else 'deflate'}) -> {out}")
        blob = rng(URL, data_start, data_start + csize - 1)
        if method == 8:
            blob = zlib.decompress(blob, -15)
        assert len(blob) == usize, f"大小不符 {len(blob)} != {usize}"
        with open(out, "wb") as f:
            f.write(blob)
        print(f"[ok] 写入 {len(blob)/1048576:.1f} MB")

    print("[done] Android 模板已就位")


if __name__ == "__main__":
    main()
