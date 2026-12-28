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
    focal = Math.min(W, H * 1.35) * 1.95;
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
