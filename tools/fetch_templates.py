"""只下载 Godot 导出模板包中的 Windows release 模板（HTTP Range 分段读取 zip）。"""
import io
import os
import subprocess
import sys
import zipfile

URL = ("https://ghfast.top/https://github.com/godotengine/godot/releases/download/"
       "4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz")
TOTAL = 1281349702
CHUNK = 4 * 1024 * 1024
OUT_DIR = os.path.expandvars(r"%APPDATA%\Godot\export_templates\4.7.2.stable")
TARGET_SUFFIX = "windows_release_x86_64.exe"


def fetch(start, end):
    for attempt in range(3):
        p = subprocess.run(
            ["curl", "-s", "-L", "--max-time", "180", "-r", f"{start}-{end}", URL],
            capture_output=True,
        )
        if p.returncode == 0 and len(p.stdout) == (end - start + 1):
            return p.stdout
        print(f"  retry range {start}-{end} (got {len(p.stdout)} bytes)", flush=True)
    raise IOError(f"range {start}-{end} failed")


class RemoteFile(io.RawIOBase):
    def __init__(self, size):
        self.size = size
        self.pos = 0
        self.cache = {}

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, off, whence=0):
        if whence == 0:
            self.pos = off
        elif whence == 1:
            self.pos += off
        else:
            self.pos = self.size + off
        return self.pos

    def _chunk(self, idx):
        if idx not in self.cache:
            start = idx * CHUNK
            end = min(start + CHUNK, self.size) - 1
            print(f"  fetch {start // 1048576}MB-{end // 1048576}MB", flush=True)
            self.cache[idx] = fetch(start, end)
        return self.cache[idx]

    def read(self, n=-1):
        if n is None or n < 0:
            n = self.size - self.pos
        n = min(n, self.size - self.pos)
        if n <= 0:
            return b""
        out = bytearray()
        while n > 0:
            idx = self.pos // CHUNK
            off = self.pos % CHUNK
            data = self._chunk(idx)
            take = min(n, len(data) - off)
            out += data[off:off + take]
            self.pos += take
            n -= take
        return bytes(out)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    rf = RemoteFile(TOTAL)
    zf = zipfile.ZipFile(rf)
    names = [i.filename for i in zf.infolist() if "windows" in i.filename.lower()]
    print("windows entries:", names, flush=True)
    match = [n for n in names if n.endswith(TARGET_SUFFIX)]
    if not match:
        print("target not found")
        return 1
    name = match[0]
    info = zf.getinfo(name)
    print(f"extracting {name} ({info.file_size / 1048576:.1f} MB raw)", flush=True)
    data = zf.read(name)
    dest = os.path.join(OUT_DIR, os.path.basename(name))
    with open(dest, "wb") as f:
        f.write(data)
    with open(os.path.join(OUT_DIR, "version.txt"), "w", encoding="utf-8") as f:
        f.write("4.7.2.stable")
    print("saved:", dest, len(data), "bytes", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
