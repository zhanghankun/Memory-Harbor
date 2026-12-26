#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""云托管入口：读取平台注入的 PORT，把 harbor_server 的 SQLite 放在本目录。

平台要求：监听 $PORT、绑定 0.0.0.0。其余逻辑全部复用 harbor_server.py（零改动）。
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import harbor_server  # noqa: E402

if __name__ == "__main__":
    port = int(os.environ.get("PORT", "8000") or "8000")
    os.makedirs(HERE, exist_ok=True)
    sys.argv = ["harbor_server.py", "--host", "0.0.0.0", "--port", str(port),
                "--db", os.path.join(HERE, "harbor.db")]
    sys.exit(harbor_server.main())
