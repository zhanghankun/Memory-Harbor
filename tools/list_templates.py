#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""列出远端 export_templates.tpz 的条目（只看顶层与压缩包类文件）。"""
import os
import struct
import sys
import urllib.request

URL = ("https://godot-releases.nbg1.your-objectstorage.com/"
       "4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz")

_p = os.environ.get("https_proxy") or os.environ.get("HTTPS_PROXY")
urllib.request.install_opener(urllib.request.build_opener(
    urllib.request.ProxyHandler({"https": _p, "http": _p}) if _p
    else urllib.request.ProxyHandler({})))


def rng(url, a, b):
    req = urllib.request.Request(url, headers={"Range": f"bytes={a}-{b}"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def main():
    req = urllib.request.Request(URL, method="HEAD")
    with urllib.request.urlopen(req, timeout=60) as r:
        total = int(r.headers["Content-Length"])

    tail = rng(URL, max(0, total - 131072), total - 1)
    eocd = max(i for i in range(len(tail) - 22, -1, -1)
               if tail[i:i + 4] == b"PK\x05\x06")
    cdsize, cdoff = struct.unpack("<II", tail[eocd + 12:eocd + 20])
    if cdoff == 0xFFFFFFFF or cdsize == 0xFFFFFFFF:
        for i in range(eocd - 20, -1, -1):
            if tail[i:i + 4] == b"PK\x06\x06":
                cdsize, cdoff = struct.unpack("<QQ", tail[i + 40:i + 56])
                break

    cd = rng(URL, cdoff, cdoff + cdsize - 1)
    p = 0
    rows = []
    while p + 46 <= len(cd) and cd[p:p + 4] == b"PK\x01\x02":
        usize = struct.unpack("<I", cd[p + 24:p + 28])[0]
        nlen, elen, clen = struct.unpack("<HHH", cd[p + 28:p + 34])
        name = cd[p + 46:p + 46 + nlen].decode("utf-8", "replace")
        rows.append((name, usize))
        p += 46 + nlen + elen + clen

    print(f"共 {len(rows)} 个条目，远端 {total/1048576:.0f} MB")
    for name, usize in sorted(rows, key=lambda x: -x[1])[:25]:
        print(f"  {usize/1048576:9.1f} MB  {name}")


if __name__ == "__main__":
    main()
