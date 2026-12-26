#!/usr/bin/env bash
# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 一键出三端：手机版 APK + 电脑版 EXE + 网页版（web/ 目录）
#
#   bash tools/build_all.sh
#   OUT_DIR="D:/memory-harbor/dist-user" bash tools/build_all.sh   # 用户版另打到独立目录，不覆盖 dist/ 开发版
#
# 说明：
#   · 手机版是 debug 签名，任何 Android 手机可直接装（不需要商店/开发者账号）
#   · 电脑版是 release，苹果用户/没安卓机的人用它测试
#   · 网页版给 iOS、纯血鸿蒙、以及装不上 APK 的人兜底（浏览器直接玩，无通知）
#   · 文件名固定，覆盖旧文件；用户数据不在这些文件里，见 docs/data-compatibility.md

set -uo pipefail

GODOT="/d/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64.exe"
PROJ="D:/memory-harbor/src"
# 输出目录可用环境变量覆盖：用户版打包到 dist-user/，不动 dist/ 里的开发版
OUT="${OUT_DIR:-D:/memory-harbor/dist}"

# Android 构建要 JDK + SDK；它们不在系统 PATH 里，这里显式指过去
export JAVA_HOME="D:/memory-harbor/tools/sdk/_jdk/jdk-17.0.21.1+2"
export ANDROID_HOME="D:/memory-harbor/tools/sdk/android-sdk"

# gradle 走系统代理会撞证书，直连反而通
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY

fail=0

echo "=== 1/2 手机版（Android / debug 签名）==="
if "$GODOT" --headless --path "$PROJ" \
     --export-debug "Android" "$OUT/记忆港湾-手机版.apk" 2>&1 | tail -4; then
	echo "  OK -> 记忆港湾-手机版.apk"
else
	echo "  !! 手机版导出失败"
	fail=1
fi

echo "=== 2/3 电脑版（Windows / release）==="
if "$GODOT" --headless --path "$PROJ" \
     --export-release "Windows Desktop" "$OUT/记忆港湾-电脑版.exe" 2>&1 | tail -4; then
	echo "  OK -> 记忆港湾-电脑版.exe"
else
	echo "  !! 电脑版导出失败"
	fail=1
fi

echo "=== 3/3 网页版（Web / release）==="
mkdir -p "$OUT/web"
if "$GODOT" --headless --path "$PROJ" \
     --export-release "Web" "$OUT/web/index.html" 2>&1 | tail -4; then
	# 访问统计标签（导出会重写 index.html，所以每次导出后补一次）
	python - "$OUT/web/index.html" <<'PY'
import io, sys
p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()
tag = ('<script async src="https://cdn.jsdelivr.net/npm/'
       '@tencent-ai/workbuddy-analytics@latest/lib/analytics.global.js"></script>')
_meta = ('<meta http-equiv="cache-control" content="no-cache, no-store, must-revalidate">'
         '<meta http-equiv="pragma" content="no-cache">')
if 'no-store' not in s and '<head>' in s:
    s = s.replace('<head>', '<head>' + _meta, 1)
if 'workbuddy-analytics' not in s and '</head>' in s:
    s = s.replace('</head>', tag + '</head>', 1)
    print('  统计标签已注入')
else:
    print('  统计标签已在')
# 手机浏览器 DPR 3~4：画布按物理像素渲染 = 像素多 9~16 倍，发热掉帧。
# 把 devicePixelRatio 封顶 1.5（逻辑尺寸/CSS 布局不变），像素少一半以上。
dpr = ('<script id="wb-dpr-cap">/* 手机网页版降分辨率：DPR 封顶 1.5 */'
       '(function(){try{var d=window.devicePixelRatio||1;if(d>1.5)'
       '{Object.defineProperty(window,"devicePixelRatio",{get:function(){return 1.5;}});}}'
       'catch(e){}})();</script>')
if 'wb-dpr-cap' not in s and '</head>' in s:
    s = s.replace('</head>', dpr + '</head>', 1)
    print('  DPR 封顶 1.5 已注入')
else:
    print('  DPR 封顶已在')
# v17 手机网页版不能输入：引擎的虚拟键盘桥只在 GODOT_CONFIG 带 "virtualKeyboard":true 时才启用
# （模板默认给的是 experimentalVK:false → 手机浏览器里 LineEdit 点了不弹键盘）。
# 预设已改 true；这里再补一道保险，缺了就写进去。
if '"virtualKeyboard":true' not in s:
    if '"virtualKeyboard":false' in s:
        s = s.replace('"virtualKeyboard":false', '"virtualKeyboard":true', 1)
    elif '"experimentalVK"' in s:
        s = s.replace('"experimentalVK"', '"virtualKeyboard":true,"experimentalVK"', 1)
    else:
        s = s.replace('const GODOT_CONFIG = {', 'const GODOT_CONFIG = {"virtualKeyboard":true,', 1)
    print('  virtualKeyboard 已启用')
else:
    print('  virtualKeyboard 已在')
# 无条件写回：上面那两条 meta 也得留住
io.open(p, 'w', encoding='utf-8', newline='\n').write(s)
PY
	# 缓存击穿：浏览器会一直用旧的 index.pck（文件名不变 = 一直吃缓存）。
	# 每次构建把 pck 复制成 pack-<版本>.pck，mainPack 指过去；
	# 文件名一变浏览器就必须重新下载 —— 用户"电脑上还是旧 UI"就是这个原因。
	python - "$OUT/web" <<'PY'
import io, os, sys, time, glob, shutil
d = sys.argv[1]
ver = time.strftime('%Y%m%d%H%M')
src = os.path.join(d, 'index.pck')
if not os.path.exists(src):
    print('  !! 没有 index.pck，跳过版本化')
    raise SystemExit(0)
name = 'pack-%s.pck' % ver
shutil.copyfile(src, os.path.join(d, name))
p = os.path.join(d, 'index.html')
s = io.open(p, encoding='utf-8').read()
key = '"executable":"index"'
if key in s and 'mainPack' not in s:
    s = s.replace(key, key + ',"mainPack":"%s"' % name, 1)
    # fileSizes 里补上这个新名字：引擎按它算下载进度，缺了会少一条进度信息
    import re
    m = re.search(r'"fileSizes":\{([^}]*)\}', s)
    if m:
        s = s[:m.start()] + '"fileSizes":{"%s":%d,%s}' % (
            name, os.path.getsize(src), m.group(1)) + s[m.end():]
    io.open(p, 'w', encoding='utf-8', newline='\n').write(s)
    print('  pck 版本化 ->', name)
else:
    print('  !! mainPack 未写入，线上可能仍吃缓存')
# 只留最近 3 个：删太狠的话，浏览器里缓存着旧 index.html 的人会白屏（旧包 404）
packs = sorted(glob.glob(os.path.join(d, 'pack-*.pck')))
for f in packs[:-3]:
    os.remove(f)
PY
	echo "  OK -> web/（index.html 等，整个目录一起上传）"
else
	echo "  !! 网页版导出失败"
	fail=1
fi

echo
echo "=== 产物 ==="
ls -la --time-style=+"%m-%d %H:%M" "$OUT"/记忆港湾-手机版.apk "$OUT"/记忆港湾-电脑版.exe 2>/dev/null |
	awk '{printf "  %-26s %7.1f MB  %s %s\n", $8, $5/1048576, $6, $7}'
du -sh "$OUT/web" 2>/dev/null | awk '{printf "  %-26s %s\n", "web/", $1}'

if [ "$fail" -ne 0 ]; then
	echo "有步骤失败，见上面的输出" >&2
	exit 1
fi
echo "两端都好了。用户数据不受影响（不在这两个文件里）。"
