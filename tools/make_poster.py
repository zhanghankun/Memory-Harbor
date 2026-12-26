# -*- coding: utf-8 -*-
"""生成《记忆港湾》宣传海报：淡彩插画背景 + 米色方格纸排版 + 六张带截图的特色卡。"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HERO = os.path.join(ROOT, "dist", "poster_assets", "harbor_poster_hero.png")
SHOTS = os.path.join(ROOT, "dist", "poster_assets", "shots")
OUT = os.path.join(ROOT, "dist", "记忆港湾-宣传海报.png")
FONT_CN = os.path.join(ROOT, "src", "assets", "fonts", "LXGWWenKaiLite-Regular.ttf")
FONT_EMOJI = os.path.join(ROOT, "src", "assets", "fonts", "NotoEmoji-Regular.ttf")

W, H = 1500, 3240
INK = (75, 58, 38)
INK_SOFT = (107, 87, 63)
INK_LIGHT = (138, 117, 88)
PAPER = (247, 240, 225)


def cn(size):
    return ImageFont.truetype(FONT_CN, size)


def emoji(size):
    return ImageFont.truetype(FONT_EMOJI, size)


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def draw_washi(size, base, dot):
    """一小条和纸胶带（带波点）。返回 RGBA 小图。"""
    w, h = size
    tile = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(tile)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=6, fill=rgba(base, 205))
    for yy in range(14, h - 8, 26):
        for xx in range(16 + (yy // 26 % 2) * 13, w - 10, 26):
            d.ellipse([xx - 5, yy - 5, xx + 5, yy + 5], fill=rgba(dot, 150))
    # 锯齿两端
    for xx in range(0, w, 10):
        d.polygon([(xx, 0), (xx + 5, 4), (xx + 10, 0)], fill=(0, 0, 0, 0))
        d.polygon([(xx, h - 1), (xx + 5, h - 5), (xx + 10, h - 1)], fill=(0, 0, 0, 0))
    return tile


def paste_washi(canvas, pos, angle, size, base, dot):
    t = draw_washi(size, base, dot)
    t = t.rotate(angle, expand=True, resample=Image.BICUBIC)
    canvas.alpha_composite(t, (int(pos[0] - t.width / 2), int(pos[1] - t.height / 2)))


def rounded_mask(w, h, r):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=255)
    return m


def shadow_round(canvas, box, radius, blur=18, alpha=52, off=(0, 10), color=(96, 78, 52)):
    x0, y0, x1, y1 = [int(round(v)) for v in box]
    radius = int(round(radius))
    pad = int(blur) * 2 + 20
    w, h = x1 - x0, y1 - y0
    sh = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.rounded_rectangle([pad, pad, pad + w, pad + h], radius=radius,
                        fill=(color[0], color[1], color[2], alpha))
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    canvas.alpha_composite(sh, (int(x0 - pad + off[0]), int(y0 - pad + off[1])))


def wrap_text(draw, text, font, maxw):
    out = []
    for para in text.split("\n"):
        line = ""
        for ch in para:
            if draw.textlength(line + ch, font=font) <= maxw:
                line += ch
            else:
                out.append(line)
                line = ch
        out.append(line)
    return out


def paste_scene_bg(canvas, path, cx, y, w, strength=0.55, feather=82):
    """把主视觉插画缩小、淡化，羽化边缘融进纸色，当整页背景。"""
    im = Image.open(path).convert("RGB")
    nh = int(round(w * im.height / im.width))
    im = im.resize((w, nh), Image.LANCZOS)
    paper = Image.new("RGB", (w, nh), PAPER)
    mix = Image.blend(paper, im, strength)
    m = Image.new("L", (w, nh), 0)
    md = ImageDraw.Draw(m)
    md.rounded_rectangle([feather // 2, feather // 2, w - 1 - feather // 2,
                          nh - 1 - feather // 2], radius=140, fill=255)
    m = m.filter(ImageFilter.GaussianBlur(feather))
    canvas.paste(mix, (int(round(cx - w / 2)), int(y)), m)


def paste_shot(canvas, path, x, y, w, h, radius=12, label=""):
    """贴一张游戏截图：投影 + 白边圆角相框 + 可选小标签。"""
    shadow_round(canvas, (x - 4, y - 4, x + w + 4, y + h + 4), radius + 4, blur=12,
                 alpha=48, off=(0, 7), color=(92, 74, 48))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([x - 5, y - 5, x + w + 5, y + h + 5], radius=radius + 5,
                        fill=(255, 253, 248, 255), outline=(214, 196, 164, 255), width=2)
    im = Image.open(path).convert("RGB")
    scale = max(w / im.width, h / im.height)
    nw, nh = int(round(im.width * scale)), int(round(im.height * scale))
    im = im.resize((nw, nh), Image.LANCZOS)
    left = (nw - w) // 2
    top = (nh - h) // 2
    im = im.crop((left, top, left + w, top + h))
    canvas.paste(im, (int(x), int(y)), rounded_mask(w, h, radius))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([x, y, x + w, y + h], radius=radius,
                        outline=(190, 168, 132, 255), width=2)
    if label:
        d.text((x + w / 2, y + h + 6 + 11), label, font=cn(23),
               fill=INK_LIGHT, anchor="mm")


def make_paper_bg():
    canvas = Image.new("RGBA", (W, H), rgba(PAPER, 255))
    import random
    random.seed(20261217)
    noise = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    nd = ImageDraw.Draw(noise)
    for _ in range(9000):
        x = random.randrange(W)
        y = random.randrange(H)
        a = random.randrange(4, 16)
        c = random.choice([(255, 255, 255), (190, 172, 140), (255, 247, 230)])
        nd.point((x, y), fill=(c[0], c[1], c[2], a))
    canvas = Image.alpha_composite(canvas, noise)
    d = ImageDraw.Draw(canvas)
    step = 50
    for x in range(0, W + 1, step):
        d.line([(x, 0), (x, H)], fill=(188, 174, 149, 42), width=1)
    for y in range(0, H + 1, step):
        d.line([(0, y), (W, y)], fill=(188, 174, 149, 42), width=1)
    d.line([(W // 2, 0), (W // 2, H)], fill=(196, 160, 140, 34), width=2)
    vig = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    vd = ImageDraw.Draw(vig)
    for i in range(90):
        a = int(30 * (i / 90) ** 2)
        vd.rectangle([i, i, W - 1 - i, H - 1 - i], outline=(120, 100, 72, a))
    return Image.alpha_composite(canvas, vig)


def draw_header(canvas):
    d = ImageDraw.Draw(canvas)
    # 顶部两条和纸胶带
    paste_washi(canvas, (W * 0.16, 40), 12, (230, 44), (196, 216, 231), (255, 255, 255))
    paste_washi(canvas, (W * 0.84, 40), -12, (230, 44), (244, 214, 209), (255, 255, 255))

    d.text((W // 2, 40), "温柔的心情记事小游戏", font=cn(30), fill=INK_LIGHT, anchor="mm")
    tw = d.textlength("温柔的心情记事小游戏", font=cn(30))
    for sx in (W // 2 - tw / 2 - 42, W // 2 + tw / 2 + 42):
        star(d, sx, 40, 8, (201, 158, 94), (255, 252, 240))

    title_f = cn(168)
    d.text((W // 2 + 5, 150 + 7), "记忆港湾", font=title_f, fill=(218, 201, 171, 190), anchor="mm",
           stroke_width=3, stroke_fill=(218, 201, 171, 190))
    d.text((W // 2, 150), "记忆港湾", font=title_f, fill=INK, anchor="mm",
           stroke_width=2, stroke_fill=INK)
    d.text((W // 2 - 360, 118), "♪", font=cn(58), fill=(205, 152, 116), anchor="mm")
    d.text((W // 2 + 362, 172), "♫", font=cn(52), fill=(144, 172, 142), anchor="mm")

    d.text((W // 2, 248), "M E M O R Y   H A R B O R", font=cn(25), fill=(162, 132, 96), anchor="mm")
    d.text((W // 2, 306), "把心事写在作文纸上，它就落成一栋房子", font=cn(42), fill=INK_SOFT, anchor="mm")

    wave_y = 348
    pts = []
    for xx in range(W // 2 - 235, W // 2 + 236, 6):
        yy = wave_y + math.sin((xx - (W // 2 - 235)) / 22.0) * 4.0
        pts.append((xx, yy))
    d.line(pts, fill=(201, 160, 104), width=4)
    star(d, W // 2 - 266, wave_y, 9, (220, 178, 114), (255, 250, 236))
    star(d, W // 2 + 266, wave_y, 9, (220, 178, 114), (255, 250, 236))


def draw_section_ribbon(canvas, cy):
    d = ImageDraw.Draw(canvas)
    txt = "在港湾里，你可以　·　六件温柔的小事，等你来发现"
    f = cn(30)
    tw = d.textlength(txt, font=f)
    bw, bh = tw + 72, 58
    x0 = int((W - bw) / 2)
    y0 = int(cy - bh / 2)
    shadow_round(canvas, (x0, y0, x0 + bw, y0 + bh), 29, blur=10, alpha=36,
                 off=(0, 5), color=(104, 86, 60))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([x0, y0, x0 + bw, y0 + bh], radius=29,
                        fill=(255, 251, 241, 244), outline=(218, 196, 158, 255), width=2)
    d.text((W // 2, cy - 1), txt, font=f, fill=INK, anchor="mm")


def draw_big_card(canvas, y, ico, title, desc, bg, bd, light, shots):
    """带截图的特色大卡片（前四块）。
    shots: [(path, label), ...] 1 张或 2 张。
    """
    x0, cw, ch = 70, 1360, 330
    shadow_round(canvas, (x0, y, x0 + cw, y + ch), 26, blur=14, alpha=42,
                 off=(0, 9), color=(104, 86, 60))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([x0, y, x0 + cw, y + ch], radius=26,
                        fill=rgba(bg, 255), outline=rgba(bd, 255), width=3)
    d.rounded_rectangle([x0 + 10, y + 10, x0 + cw - 10, y + ch - 10], radius=19,
                        outline=rgba(bd, 90), width=2)

    # 左侧图标圆
    icx, icy = x0 + 82, y + ch // 2
    d.ellipse([icx - 48, icy - 48, icx + 48, icy + 48], fill=rgba(light, 246),
              outline=rgba(bd, 255), width=3)
    d.text((icx, icy - 2), ico, font=emoji(62), fill=INK, anchor="mm")

    # 文字块（垂直居中）
    tx = x0 + 158
    title_f = cn(50)
    desc_f = cn(37)
    lines = wrap_text(d, desc, desc_f, 812)
    lines = lines[:2]
    gap_td = 18
    gap_line = 48
    total_h = 52 + gap_td + (len(lines) - 1) * gap_line + 38
    ty = int(y + (ch - total_h) / 2)
    d.text((tx, ty), title, font=title_f, fill=INK)
    for li, line in enumerate(lines):
        d.text((tx, ty + 52 + gap_td + li * gap_line), line, font=desc_f, fill=INK_SOFT)

    # 右侧截图
    if len(shots) == 1:
        img_w, img_h = 172, 258
        gx = x0 + cw - 28 - img_w
    else:
        img_w, img_h = 160, 240
        gx = x0 + cw - 28 - (img_w * 2 + 14)
    top = y + (ch - img_h) / 2 - 14
    for k, (path, label) in enumerate(shots):
        px = gx + k * (img_w + 14)
        paste_shot(canvas, path, px, top, img_w, img_h, radius=11, label=label)


def draw_small_card(canvas, y, ico, title, desc, bg, bd, light, tag=""):
    """无截图的特色卡片（居民 / 故事卡片）。"""
    x0, cw, ch = 70, 1360, 200
    shadow_round(canvas, (x0, y, x0 + cw, y + ch), 26, blur=14, alpha=42,
                 off=(0, 9), color=(104, 86, 60))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([x0, y, x0 + cw, y + ch], radius=26,
                        fill=rgba(bg, 255), outline=rgba(bd, 255), width=3)
    d.rounded_rectangle([x0 + 10, y + 10, x0 + cw - 10, y + ch - 10], radius=19,
                        outline=rgba(bd, 90), width=2)

    icx, icy = x0 + 82, y + ch // 2
    d.ellipse([icx - 48, icy - 48, icx + 48, icy + 48], fill=rgba(light, 246),
              outline=rgba(bd, 255), width=3)
    d.text((icx, icy - 2), ico, font=emoji(62), fill=INK, anchor="mm")

    tx = x0 + 158
    title_f = cn(48)
    desc_f = cn(36)
    lines = wrap_text(d, desc, desc_f, cw - 158 - 130)
    lines = lines[:2]
    gap_td = 14
    gap_line = 46
    total_h = 50 + gap_td + (len(lines) - 1) * gap_line + 36
    ty = int(y + (ch - total_h) / 2)
    d.text((tx, ty), title, font=title_f, fill=INK)
    for li, line in enumerate(lines):
        d.text((tx, ty + 50 + gap_td + li * gap_line), line, font=desc_f, fill=INK_SOFT)

    if tag:
        tf = cn(24)
        twd = d.textlength(tag, font=tf)
        px0 = x0 + cw - twd - 76
        py0 = y + 24
        d.rounded_rectangle([px0, py0, px0 + twd + 40, py0 + 42], radius=21,
                            fill=(224, 132, 105, 255))
        d.text((px0 + (twd + 40) / 2, py0 + 20), tag, font=tf,
               fill=(255, 250, 242), anchor="mm")

    for k in range(3):
        d.ellipse([x0 + cw - 40 + k * 9 - 2, y + ch - 28,
                   x0 + cw - 40 + k * 9 + 2, y + ch - 24],
                  fill=rgba(bd, 150))


def main():
    canvas = make_paper_bg()
    draw_header(canvas)

    # ---------- 主视觉：缩小淡化，当整页背景（不挡住卡片） ----------
    paste_scene_bg(canvas, HERO, W // 2, 388, 1120, strength=0.58, feather=80)

    # ---------- 分区小纸条 ----------
    draw_section_ribbon(canvas, 1100)

    # ---------- 六张特色卡片 ----------
    big_cards = [
        ("📝", "写心事 · 落成一栋房子",
         "每写一条心事，纸上就长出一栋小楼；\n楼越盖越高，装下更多心情。",
         (222, 235, 247), (176, 203, 224), (244, 249, 255),
         [(os.path.join(SHOTS, "shot_note.png"), "写一条心事")]),
        ("👥", "分享 · 共建港湾",
         "邀请好友进同一座城，笔记互看、积分共用，\n还能互送花束和小礼物。",
         (251, 243, 222), (225, 203, 160), (255, 252, 240),
         [(os.path.join(SHOTS, "shot_shared.png"), "多人笔记本")]),
        ("🏡", "装饰 · 小镇烟火",
         "风车、花园、音乐厅和各式小店，\n用港湾货币把空地装点成喜欢的样子。",
         (229, 241, 222), (181, 207, 170), (247, 252, 243),
         [(os.path.join(SHOTS, "shot_pigs.png"), "圆桌会议"),
          (os.path.join(SHOTS, "shot_cow.png"), "气球奶牛")]),
        ("🧩", "小谜题 · 小游戏",
         "消消乐、推箱子、五子棋、记忆回响、\n合作拼图、邮车大冒险……",
         (246, 228, 224), (219, 181, 172), (254, 244, 241),
         [(os.path.join(SHOTS, "shot_match3.png"), "花店消消乐"),
          (os.path.join(SHOTS, "shot_gomoku.png"), "学校五子棋")]),
    ]

    y = 1156
    for (ico, title, desc, bg, bd, light, shots) in big_cards:
        draw_big_card(canvas, y, ico, title, desc, bg, bd, light, shots)
        y += 330 + 24

    y += 2
    small_cards = [
        ("🎁", "居民 · 陪伴与收藏",
         "居民会记住你的心事、念出收藏里的开心事；\n天气、日夜与四季慢慢流转。",
         (236, 229, 243), (193, 177, 211), (249, 246, 252), ""),
        ("📖", "故事卡片",
         "一张张故事卡，把散落的日常串成属于你的篇章。一起期待吧！",
         (253, 239, 205), (228, 192, 118), (255, 250, 235), "即将加入"),
    ]
    for (ico, title, desc, bg, bd, light, tag) in small_cards:
        draw_small_card(canvas, y, ico, title, desc, bg, bd, light, tag)
        y += 200 + 22

    # ---------- 底部 CTA + 页脚 ----------
    d = ImageDraw.Draw(canvas)
    cta_y = y + 46
    cta_t = "现在进港，写下第一件心事  →"
    cta_f = cn(38)
    ctw = d.textlength(cta_t, font=cta_f)
    pad_x = 62
    cta_x0 = int((W - (ctw + pad_x * 2)) / 2)
    shadow_round(canvas, (cta_x0, cta_y, cta_x0 + ctw + pad_x * 2, cta_y + 72), 36,
                 blur=14, alpha=50, off=(0, 8), color=(114, 92, 56))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([cta_x0, cta_y, cta_x0 + ctw + pad_x * 2, cta_y + 72], radius=36,
                        fill=(255, 247, 224, 255), outline=(214, 182, 127, 255), width=3)
    d.text((W // 2, cta_y + 35), cta_t, font=cta_f, fill=INK, anchor="mm")

    footer = "电脑版 · 手机版 · 网页版   |   记忆港湾  Memory Harbor"
    d.text((W // 2, cta_y + 130), footer, font=cn(24), fill=(154, 132, 100), anchor="mm")

    # 输出
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    canvas.convert("RGB").save(OUT, "PNG")
    prev = canvas.convert("RGB")
    prev.thumbnail((760, 1600), Image.LANCZOS)
    prev.save(os.path.join(ROOT, "dist", "poster_assets", "poster_preview.jpg"), quality=90)
    print("saved", OUT, canvas.size)


def star(d, cx, cy, r, color, fill=None, points=5):
    pts = []
    for i in range(points * 2):
        ang = -math.pi / 2 + i * math.pi / points
        rr = r if i % 2 == 0 else r * 0.44
        pts.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr))
    d.polygon(pts, fill=fill or color, outline=color)


if __name__ == "__main__":
    main()
