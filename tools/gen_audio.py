#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成《记忆港湾》的两段音频（纯合成，无版权问题）。

    python tools/gen_audio.py                  # 重新生成两段 WAV
    python tools/gen_audio.py --analyze X.wav  # 只体检某个 WAV，不改任何文件

产出（44.1 kHz / 16-bit / 立体声）：
  src/assets/audio/bgm_calm.wav    48 秒无缝循环 · 轻柔宁静的垫底音乐（有主旋律，8 小节）
  src/assets/audio/fanfare.wav     3.2 秒 · 达成成就 / 赢一局时的彩头

只用标准库（wave / array / math / random），**不需要 numpy**。
想换成真人录的音乐：把同名 .wav 或 .ogg 覆盖上去即可，
`src/scripts/core/music.gd` 里只认这两个文件名（BGM / FANFARE 两个常量）。

设计要点（为什么这样就不会"嗡嗡"、也不会有杂音）
----------------------------------------------
1. 全部声部写进一个**环形缓冲区**（长度正好 48 秒，写到末尾自动绕回开头）。
   于是和弦尾巴、琶音衰减、混响尾巴在 loop 点上是"本来就在那里"的，
   不是靠事后交叉淡化去糊——首尾样本天生连续。
2. 滤波器（高通/低通）是 IIR，有状态。先用尾部 2 秒"预热"滤波器状态再处理，
   保证第 0 个样本处在稳态，而不是从零开始（那样开头会有一段错的值）。
3. 每根低频振荡器都用**相位累加**（phase += inc），不用 sin(2πft·(1+vib·sin…))
   ——后者会让频率偏移随时间线性放大，正是之前那种"低频打摆/嗡嗡"的来源。
4. 40 Hz 一阶高通去掉直流与隆隆声；正片峰值压在 -3 dBFS，永不削波。
5. **不放噪声底**：用户反馈"BGM 杂音很大"——之前的"空气/细雨"白噪底（无论多轻）
   在循环里一直"沙沙"响，听着就是杂音。现在只有乐音：暖 pad + 低音拨弦 +
   分解和弦 + 钟琴主旋律，全部是干净的谐波。
6. **更多样**：和声从 4 段扩到 8 段（Cmaj7 → Am7 → Fmaj7 → G6 → Em7 → Am7 →
   Dm7 → G7，48 秒）；每小节有自己的一句钟琴旋律（8 句一问一答），分解和弦的
   节奏型也按小节轮换（流动琶音 / 稀疏点音 / 上行跑动 / 下行收束），后半段
   低音多一记轻拍、pad 偶有高八度光环音 —— 听一遍不会两句就绕回原地。
"""
import math
import os
import random
import sys
import time
import wave
from array import array

SR = 44100                 # 采样率
DUR = 48.0                 # 循环长度（秒）
N = int(SR * DUR)          # 每声道样本数（正好 48 秒，方便环形处理）
PEAK_TARGET = 10.0 ** (-3.0 / 20.0)     # -3 dBFS
WET = 0.42                 # 混响湿声比例

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(HERE, "src", "assets", "audio")

# 和声进行：8 段 × 6 秒 = 48 秒，末段 G7 → 首段 Cmaj7 是属七回主的解决。
# 每项 = (低音, [上方和弦音])   Cmaj7 / Am7 / Fmaj7 / G6 / Em7 / Am7 / Dm7 / G7
CHORDS = [
    (130.81, [164.81, 196.00, 246.94]),   # C3 | E3  G3  B3
    (110.00, [164.81, 196.00, 261.63]),   # A2 | E3  G3  C4
    (174.61, [220.00, 261.63, 329.63]),   # F3 | A3  C4  E4
    (196.00, [246.94, 293.66, 329.63]),   # G3 | B3  D4  E4
    (164.81, [196.00, 246.94, 293.66]),   # E3 | G3  B3  D4
    (110.00, [164.81, 196.00, 261.63]),   # A2 | E3  G3  C4
    (146.83, [174.61, 220.00, 261.63]),   # D3 | F3  A3  C4
    (98.00,  [196.00, 246.94, 349.23]),   # G2 | G3  B3  F4
]
CHORD_SEC = DUR / len(CHORDS)             # 6.0 秒

# 钟琴主旋律：每小节一句小动机（音名都在 C 大调里）。
# 每项 = [(小节内秒数, 频率, 力度 0..1, 声像 -1..1), ...]
MELODY = [
    # 0 Cmaj7：缓缓上行
    [(0.75, 659.25, 0.92, 0.35), (1.50, 783.99, 0.86, 0.18), (2.25, 987.77, 0.80, -0.12),
     (3.75, 783.99, 0.55, 0.22), (4.50, 659.25, 0.50, 0.12)],
    # 1 Am7：高起回落
    [(0.75, 1046.50, 0.84, -0.20), (1.50, 880.00, 0.82, 0.10), (2.25, 783.99, 0.78, 0.28),
     (3.00, 659.25, 0.72, 0.05), (4.50, 587.33, 0.50, -0.18)],
    # 2 Fmaj7：一问
    [(0.75, 880.00, 0.86, 0.24), (1.50, 1046.50, 0.82, -0.08), (2.25, 880.00, 0.70, 0.14),
     (3.00, 783.99, 0.74, -0.22), (4.50, 659.25, 0.52, 0.10)],
    # 3 G6：一答
    [(0.75, 1174.66, 0.80, -0.28), (1.50, 987.77, 0.82, 0.04), (2.25, 880.00, 0.78, 0.22),
     (3.00, 783.99, 0.74, -0.10), (4.50, 587.33, 0.50, 0.16)],
    # 4 Em7：后半段换个调色，先扬
    [(0.75, 659.25, 0.86, 0.30), (1.50, 783.99, 0.84, 0.12), (2.25, 987.77, 0.86, -0.16),
     (3.75, 1174.66, 0.62, 0.20), (4.50, 987.77, 0.54, -0.12)],
    # 5 Am7：再落回来
    [(0.75, 1046.50, 0.84, -0.24), (1.50, 987.77, 0.70, -0.06), (2.25, 880.00, 0.82, 0.16),
     (3.00, 659.25, 0.76, -0.18), (4.50, 880.00, 0.50, 0.08)],
    # 6 Dm7：冲高
    [(0.75, 587.33, 0.82, 0.20), (1.50, 698.46, 0.84, 0.04), (2.25, 880.00, 0.84, -0.14),
     (3.00, 1046.50, 0.80, 0.16), (4.50, 880.00, 0.52, -0.20)],
    # 7 G7：属七下行，收在 D 上把耳朵交回第一小节
    [(0.75, 1174.66, 0.78, 0.26), (1.50, 987.77, 0.80, -0.04), (2.25, 783.99, 0.82, 0.14),
     (3.00, 698.46, 0.74, -0.22), (4.50, 587.33, 0.54, 0.10)],
]

# 分解和弦伴奏：8 小节轮换 4 种节奏型，免得听两遍就绕回原地。
# 每项 = [(小节内秒数, 和弦池里的第几颗（池子=上方三音各升八度 + 低音升两个八度，升序）,
#          力度 0..1, 声像), ...]
ARP_PATTERNS = [
    # 0 流动琶音
    [(0.0, 0, 0.90, -0.15), (0.75, 1, 0.62, 0.10), (1.5, 2, 0.66, -0.08),
     (2.25, 3, 0.70, 0.12), (3.0, 2, 0.55, -0.10), (3.75, 1, 0.52, 0.08),
     (4.5, 2, 0.58, -0.06), (5.25, 1, 0.48, 0.10)],
    # 1 稀疏点音
    [(0.0, 0, 0.85, 0.12), (1.5, 1, 0.62, -0.10), (3.0, 2, 0.66, 0.08),
     (4.5, 1, 0.55, -0.06)],
    # 2 上行跑动
    [(0.0, 0, 0.86, -0.10), (0.5, 1, 0.58, 0.06), (1.0, 2, 0.60, -0.06),
     (1.5, 3, 0.64, 0.08), (3.0, 0, 0.70, 0.10), (3.5, 1, 0.56, -0.06),
     (4.0, 2, 0.60, 0.06), (4.5, 3, 0.66, -0.08)],
    # 3 稀疏 + 暖
    [(0.0, 0, 0.85, -0.12), (0.75, 2, 0.55, 0.10), (1.5, 1, 0.60, -0.08),
     (3.0, 2, 0.60, 0.06), (4.5, 0, 0.52, -0.08)],
    # 4 流动琶音（反向一点）
    [(0.0, 0, 0.86, 0.10), (0.75, 1, 0.60, -0.10), (1.5, 2, 0.64, 0.08),
     (2.25, 3, 0.68, -0.06), (3.0, 3, 0.52, 0.10), (3.75, 2, 0.54, -0.08),
     (4.5, 1, 0.56, 0.08), (5.25, 0, 0.50, -0.10)],
    # 5 稀疏点音
    [(0.0, 0, 0.82, -0.10), (1.5, 2, 0.60, 0.10), (3.0, 1, 0.62, -0.06),
     (4.5, 3, 0.58, 0.08)],
    # 6 上行跑动（变体）
    [(0.0, 0, 0.86, 0.08), (0.5, 1, 0.56, -0.06), (1.0, 2, 0.60, 0.06),
     (1.5, 3, 0.64, -0.08), (3.0, 0, 0.68, -0.10), (3.5, 2, 0.58, 0.06),
     (4.0, 3, 0.62, -0.06), (4.5, 1, 0.56, 0.08)],
    # 7 下行收束
    [(0.0, 3, 0.84, -0.08), (0.75, 2, 0.62, 0.08), (1.5, 1, 0.64, -0.06),
     (2.25, 0, 0.66, 0.10), (3.0, 1, 0.56, -0.08), (3.75, 2, 0.56, 0.06),
     (4.5, 1, 0.52, -0.06)],
]

# 混响：几条延迟抽头（秒, 增益），衰减 + 逐渐变暗 = 小教堂而非空房间
REVERB_TAPS = ((0.037, 0.30), (0.053, 0.24), (0.079, 0.19),
               (0.113, 0.14), (0.157, 0.10), (0.223, 0.07))


# --------------------------------------------------------------------------- #
# 小工具
# --------------------------------------------------------------------------- #
def zeros(n):
    return array('d', [0.0]) * n


def smoothstep(x):
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0
    return x * x * (3.0 - 2.0 * x)


def pan_gains(pan):
    """等功率声像。pan: -1 全左 … +1 全右。"""
    th = (pan + 1.0) * 0.25 * math.pi
    return math.cos(th), math.sin(th)


# --------------------------------------------------------------------------- #
# 声部 1：柔和的 pad
# --------------------------------------------------------------------------- #
def add_pad_voice(buf_l, buf_r, start, freq, amp, pan,
                  dur, attack=1.4, release=1.9):
    """一个 pad 音：3 个谐波 + 1 个轻微失谐的孪生振荡器（产生很慢的合唱感）。

    相位全部用累加，绝不把 vib 乘在 time 上。
    """
    nb = len(buf_l)
    ln = int(dur * SR)
    na = max(1, int(attack * SR))
    nr = max(1, int(release * SR))
    nh = max(1, ln - na - nr)

    bright = min(1.0, 260.0 / freq)          # 越高的音越收敛高次谐波，免得发尖
    a2 = 0.34 * bright
    a3 = 0.13 * bright

    inc1 = 2.0 * math.pi * freq / SR
    inc2 = 2.0 * math.pi * freq * (1.0 + 0.0009) / SR     # ≈ +1.6 音分
    gl, gr = pan_gains(pan)
    g = amp

    ph1 = 0.0
    ph2 = 0.0
    idx = start % nb
    for k in range(ln):
        if k < na:
            e = smoothstep(k / na)
        elif k < na + nh:
            e = 1.0
        else:
            e = 1.0 - smoothstep((k - na - nh) / nr)
        s = (math.sin(ph1) + a2 * math.sin(ph1 + ph1)
             + a3 * math.sin(ph1 + ph1 + ph1) + 0.20 * math.sin(ph2))
        w = s * e * g
        buf_l[idx] += w * gl
        buf_r[idx] += w * gr
        ph1 += inc1
        ph2 += inc2
        idx += 1
        if idx >= nb:
            idx = 0


# --------------------------------------------------------------------------- #
# 声部 2：钟琴 / 钢琴式单音（指数衰减，多谐波各自衰减更快）
# --------------------------------------------------------------------------- #
def add_pluck(buf_l, buf_r, start, freq, amp, pan, tau=1.5, dur=3.4,
              bright=1.0, wrap=True, attack=0.006,
              ratios=(1.0, 2.0, 3.01, 4.16),
              tau_mul=(1.0, 0.62, 0.45, 0.30)):
    nb = len(buf_l)
    ln = int(dur * SR)
    upper = bright * 0.30
    amps = (1.0, upper, upper * 0.42, upper * 0.16)
    incs = [2.0 * math.pi * freq * r / SR for r in ratios]
    decs = [math.exp(-1.0 / max(1e-6, tau * m * SR)) for m in tau_mul]
    ph = [0.0, 0.0, 0.0, 0.0]
    env = [1.0, 1.0, 1.0, 1.0]
    na = max(1, int(attack * SR))
    gl, gr = pan_gains(pan)
    g = amp * 0.62                            # 谐波叠加后大致归一

    idx = start % nb
    for k in range(ln):
        if idx >= nb:
            if not wrap:
                break
            idx = 0
        r = k / na
        a = r if r < 1.0 else 1.0
        s = (amps[0] * env[0] * math.sin(ph[0])
             + amps[1] * env[1] * math.sin(ph[1])
             + amps[2] * env[2] * math.sin(ph[2])
             + amps[3] * env[3] * math.sin(ph[3]))
        w = s * a * g
        buf_l[idx] += w * gl
        buf_r[idx] += w * gr
        ph[0] += incs[0]
        ph[1] += incs[1]
        ph[2] += incs[2]
        ph[3] += incs[3]
        env[0] *= decs[0]
        env[1] *= decs[1]
        env[2] *= decs[2]
        env[3] *= decs[3]
        idx += 1


# --------------------------------------------------------------------------- #
# 滤波 & 混响（都是环形处理，loop 点保持连续）
# --------------------------------------------------------------------------- #
def hp_lp_circular(x, hp_hz, lp_hz, seed_sec=2.0):
    """一阶高通 + 一阶低通。先用尾部 seed_sec 秒预热状态，再正式处理全程。"""
    n = len(x)
    a_hp = 1.0 / (1.0 + 2.0 * math.pi * hp_hz / SR)
    a_lp = 1.0 - math.exp(-2.0 * math.pi * lp_hz / SR)
    y_hp = 0.0
    y_lp = 0.0
    x_prev = 0.0
    seed = min(n, int(seed_sec * SR))
    for i in range(n - seed, n):          # 预热
        v = x[i]
        y_hp = a_hp * (y_hp + v - x_prev)
        x_prev = v
        y_lp += a_lp * (y_hp - y_lp)
    out = zeros(n)
    for i in range(n):
        v = x[i]
        y_hp = a_hp * (y_hp + v - x_prev)
        x_prev = v
        y_lp += a_lp * (y_hp - y_lp)
        out[i] = y_lp
    return out


def reverb_wet(send):
    """前馈抽头混响：读环形 send，无需预热（没有反馈，源是完整的）。"""
    n = len(send)
    wet = zeros(n)
    for sec, g in REVERB_TAPS:
        d = int(sec * SR)
        if d <= 0 or d >= n:
            continue
        rot = send[n - d:] + send[:n - d]      # rot[i] = send[(i-d) mod n]
        for i in range(n):
            wet[i] += g * rot[i]
    return wet


def rotate(x, d):
    d %= len(x)
    return x[len(x) - d:] + x[:len(x) - d] if d else array('d', x)


# --------------------------------------------------------------------------- #
# 拼装 BGM
# --------------------------------------------------------------------------- #
def make_bgm():
    t0 = time.time()
    pad_l = zeros(N)
    pad_r = zeros(N)
    arp_l = zeros(N)
    arp_r = zeros(N)

    # ---- pad：每个和弦所有音一起缓慢起伏，尾巴绕回开头 ----
    for ci, (bass, tones) in enumerate(CHORDS):
        start = int(ci * CHORD_SEC * SR)
        voices = [(bass, 1.00, -0.10)]
        for vi, f in enumerate(tones):
            voices.append((f, (0.86, 0.76, 0.66)[vi],
                           (-0.30, 0.22, 0.34)[vi]))
        for f, wgt, pan in voices:
            add_pad_voice(pad_l, pad_r, start, f, 0.082 * wgt, pan,
                          dur=CHORD_SEC + 1.9)
        # 奇数小节在最高一根上再叠一道很轻的高八度"光环"：音色亮一点，区分前后半段
        if ci % 2 == 1:
            add_pad_voice(pad_l, pad_r, start, tones[2] * 2.0, 0.034, 0.16,
                          dur=CHORD_SEC + 1.6, attack=2.0, release=2.2)
    print("  pad    %.1fs" % (time.time() - t0), flush=True)

    # ---- 每小节一次柔和低音拨弦（心跳/落脚点）；后半段多加一记轻拍 ----
    t1 = time.time()
    for ci, (bass, _tones) in enumerate(CHORDS):
        start = ci * CHORD_SEC
        add_pluck(arp_l, arp_r, int(start * SR), bass,
                  0.075, 0.0, tau=1.5, dur=3.0, bright=0.22)
        if ci >= 4:
            add_pluck(arp_l, arp_r, int((start + 3.0) * SR), bass,
                      0.042, 0.0, tau=1.2, dur=2.5, bright=0.18)
    print("  bass   %.1fs" % (time.time() - t1), flush=True)

    # ---- 分解和弦：8 小节轮换 4 种节奏型（流动 / 稀疏 / 跑动 / 下行）----
    t2 = time.time()
    pools = []
    for bass, tones in CHORDS:
        pools.append(sorted([f * 2.0 for f in tones] + [bass * 4.0]))
    hits = 0
    for ci in range(len(CHORDS)):
        base = ci * CHORD_SEC
        pool = pools[ci]
        for at, deg, wgt, pan in ARP_PATTERNS[ci % len(ARP_PATTERNS)]:
            f = pool[min(deg, len(pool) - 1)]
            add_pluck(arp_l, arp_r, int((base + at) * SR), f,
                      0.038 * wgt, pan, tau=1.15, dur=3.0,
                      bright=0.58 + 0.16 * wgt)
            hits += 1
    print("  arp    %.1fs  (%d 颗音)" % (time.time() - t2, hits), flush=True)

    # ---- 钟琴主旋律：8 句小动机，一问一答；比伴奏亮一点、响一点 ----
    t3 = time.time()
    m_hits = 0
    for ci in range(len(CHORDS)):
        base = ci * CHORD_SEC
        for at, f, wgt, pan in MELODY[ci % len(MELODY)]:
            add_pluck(arp_l, arp_r, int((base + at) * SR), f,
                      0.056 * wgt, pan, tau=1.25, dur=2.8, bright=0.66)
            m_hits += 1
    print("  lead   %.1fs  (%d 颗音)" % (time.time() - t3, m_hits), flush=True)

    # ---- 混音：只有乐音，不垫白噪声底（"杂音"就是它）----
    t4 = time.time()
    for i in range(N):
        pad_l[i] += arp_l[i]
        pad_r[i] += arp_r[i]
    del arp_l, arp_r

    # 一条母线整形：40 Hz 一阶高通（去直流/隆隆）+ 12 kHz 一阶低通（去毛刺）
    dry_l = hp_lp_circular(pad_l, 40.0, 12000.0)
    dry_r = hp_lp_circular(pad_r, 40.0, 12000.0)
    del pad_l, pad_r

    # 混响送音取单声道，先变暗，再几条抽头撒出去；右声道用错位采样做宽度
    send = zeros(N)
    for i in range(N):
        send[i] = 0.5 * (dry_l[i] + dry_r[i])
    send = hp_lp_circular(send, 20.0, 4500.0)
    wet = reverb_wet(send)
    wet_r = rotate(wet, 31)              # ≈0.7 ms，够宽，不会糊
    del send

    out_l = zeros(N)
    out_r = zeros(N)
    for i in range(N):
        out_l[i] = dry_l[i] + WET * wet[i]
        out_r[i] = dry_r[i] + WET * wet_r[i]
    print("  mix    %.1fs" % (time.time() - t4), flush=True)

    return normalize(out_l, out_r, PEAK_TARGET)


# --------------------------------------------------------------------------- #
# 拼装 fanfare（一次性播放，不循环；也调柔和：无刺耳高次谐波 + 短混响）
# --------------------------------------------------------------------------- #
def make_fanfare():
    n = int(SR * 3.2)
    buf_l = zeros(n)
    buf_r = zeros(n)

    # C5 E5 G5 B5 → C6，五声音阶式的上行，最后留一颗长音
    notes = [(523.25, 0.00, 0.055), (659.25, 0.22, 0.050),
             (783.99, 0.44, 0.048), (987.77, 0.66, 0.042),
             (1046.50, 0.98, 0.062)]
    for f, at, amp in notes:
        add_pluck(buf_l, buf_r, int(at * SR), f, amp, 0.0,
                  tau=1.05, dur=n / SR - at, bright=0.45, wrap=False,
                  attack=0.012)
    # 底下垫一个很轻的 C3 让"彩头"有身体，不然只有叮叮声
    add_pluck(buf_l, buf_r, 0, 130.81, 0.040, 0.0, tau=2.2, dur=2.4,
              bright=0.12, wrap=False, attack=0.05)

    # 简易混响（线性抽头，一次性播放所以不回绕）
    send = zeros(n)
    for i in range(n):
        send[i] = 0.5 * (buf_l[i] + buf_r[i])
    wet = zeros(n)
    for sec, g in ((0.031, 0.22), (0.047, 0.17), (0.071, 0.12), (0.109, 0.08)):
        d = int(sec * SR)
        for i in range(d, n):
            wet[i] += g * send[i - d]
    for i in range(n):
        buf_l[i] += 0.5 * wet[i]
        buf_r[i] += 0.46 * wet[i]

    out_l = hp_lp_circular(buf_l, 80.0, 9000.0)
    out_r = hp_lp_circular(buf_r, 80.0, 9000.0)
    # 一次性播放，末尾 120 ms 淡出，避免"咔"一下收尾
    fade = int(0.12 * SR)
    for i in range(fade):
        r = smoothstep(i / fade)
        out_l[n - fade + i] *= 1.0 - r
        out_r[n - fade + i] *= 1.0 - r
    return normalize(out_l, out_r, 10.0 ** (-6.0 / 20.0))


# --------------------------------------------------------------------------- #
# 归一化 / 写盘 / 体检
# --------------------------------------------------------------------------- #
def normalize(l, r, target):
    peak = 0.0
    for v in l:
        a = v if v >= 0.0 else -v
        if a > peak:
            peak = a
    for v in r:
        a = v if v >= 0.0 else -v
        if a > peak:
            peak = a
    if peak < 1e-12:
        return l, r
    k = target / peak
    for i in range(len(l)):
        l[i] *= k
        r[i] *= k
    return l, r


def write_wav(path, l, r):
    n = len(l)
    frames = array('h', bytes(4 * n))
    frames[0::2] = array('h', [max(-32768, min(32767, int(round(v * 32767.0))))
                               for v in l])
    frames[1::2] = array('h', [max(-32768, min(32767, int(round(v * 32767.0))))
                               for v in r])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames.tobytes())
    print("%s  %.2fs  44.1k/16bit/stereo  %.0f KB"
          % (os.path.relpath(path, HERE), n / SR,
             os.path.getsize(path) / 1024.0))


def read_wav(path):
    with wave.open(path, "rb") as w:
        ch = w.getnchannels()
        sw = w.getsampwidth()
        sr = w.getframerate()
        nf = w.getnframes()
        raw = w.readframes(nf)
    if sw != 2:
        raise SystemExit("只支持 16-bit PCM：%s" % path)
    a = array('h')
    a.frombytes(raw)
    if ch >= 2:
        return sr, ch, nf, a[0::2], a[1::2]
    return sr, ch, nf, a, a


def _fft(a):
    """原地迭代 radix-2 FFT（a 是复数列表，长度必须是 2 的幂）。"""
    n = len(a)
    j = 0
    for i in range(1, n):
        bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j |= bit
        if i < j:
            a[i], a[j] = a[j], a[i]
    ln = 2
    while ln <= n:
        ang = -2.0 * math.pi / ln
        wl_r = math.cos(ang)
        wl_i = math.sin(ang)
        half = ln >> 1
        for i in range(0, n, ln):
            wr, wi = 1.0, 0.0
            for k in range(half):
                ar = a[i + k].real
                ai = a[i + k].imag
                br = a[i + k + half].real
                bi = a[i + k + half].imag
                vr = br * wr - bi * wi
                vi = br * wi + bi * wr
                a[i + k] = complex(ar + vr, ai + vi)
                a[i + k + half] = complex(ar - vr, ai - vi)
                wr, wi = wr * wl_r - wi * wl_i, wr * wl_i + wi * wl_r
        ln <<= 1


def band_energy_ratio(x, sr, cutoff=60.0, size=16384, frames=6):
    """FFT 分频段：统计 cutoff 以下能量占比（0..1）。

    整段只有 24 秒且严格周期，用 Hann 窗的短帧取平均功率谱，泄漏足够低。
    """
    n = len(x)
    size = min(size, 1 << (n.bit_length() - 1)) if n < size else size
    hann = [0.5 - 0.5 * math.cos(2.0 * math.pi * i / (size - 1))
            for i in range(size)]
    low = 0.0
    total = 0.0
    for k in range(frames):
        p = int(n * (k + 0.5) / frames) - size // 2
        p = max(0, min(n - size, p))
        a = [complex(x[p + i] * hann[i], 0.0) for i in range(size)]
        _fft(a)
        for b in range(size // 2):
            pw = a[b].real * a[b].real + a[b].imag * a[b].imag
            total += pw
            if b * sr / float(size) < cutoff:
                low += pw
    return 0.0 if total <= 0.0 else low / total


def analyze(path, looped=True):
    """纯 Python 体检：格式 / RMS / 峰值 / <60Hz 占比 / DC / loop 接缝 / 削波。"""
    sr, ch, nf, l, r = read_wav(path)
    n = len(l)
    print("\n=== %s ===" % os.path.basename(path))
    print("  格式        %d Hz / %d ch / 16-bit / %.3f 秒 / %d 帧"
          % (sr, ch, nf / float(sr), nf))

    tot = 0.0
    peak = 0
    dc = 0
    clip = 0
    for v in l:
        tot += v * v
        dc += v
        if v > peak:
            peak = v
        elif -v > peak:
            peak = -v
        if v >= 32767 or v <= -32768:
            clip += 1
    chan = 1
    if ch >= 2:
        chan = 2
        for v in r:
            tot += v * v
            dc += v
            if v > peak:
                peak = v
            elif -v > peak:
                peak = -v
            if v >= 32767 or v <= -32768:
                clip += 1
    rms = math.sqrt(tot / float(chan * n))
    print("  峰值        %6.2f dBFS" % (20.0 * math.log10(max(peak, 1) / 32768.0)))
    print("  RMS         %6.2f dBFS（峰均比 %.1f dB）"
          % (20.0 * math.log10(max(rms, 1e-9) / 32768.0),
             20.0 * math.log10(max(peak, 1) / max(rms, 1e-9))))
    print("  直流偏置    %+8.4f LSB" % (dc / float(chan * n)))
    print("  削波样本    %d" % clip)

    # <60 Hz 能量占比：FFT 实测（一阶高通前后能量差会把低音基频也误算进来）
    ratio = band_energy_ratio(l, sr, 60.0, frames=3 if n < 400000 else 6)
    print("  <60Hz 能量  %7.4f %%  (%+.1f dB，嗡嗡/隆隆的疑区)"
          % (ratio * 100.0, 10.0 * math.log10(max(ratio, 1e-12))))

    # loop 接缝：接缝跳变本身只是波形的正常斜率，真正的"咔哒"看**二阶不连续**
    # （末帧顺推出来的下一个样本，与首帧差多少），再给出它在邻域分布里的百分位。
    # 分段 RMS：确认每个和弦都真的在响，没有哪段是哑的
    segs = 8
    parts = []
    for k in range(segs):
        a = n * k // segs
        b = n * (k + 1) // segs
        e = 0.0
        for i in range(a, b):
            e += l[i] * l[i]
        parts.append(20.0 * math.log10(max(math.sqrt(e / (b - a)), 1e-9) / 32768.0))
    print("  分段 RMS    " + "  ".join("%.1f" % v for v in parts) + " dBFS")

    if not looped:
        print("  循环        一次性播放，不做接缝检查")
        return

    def seam(x):
        step = abs(x[0] - x[-1])
        pred = x[-1] + (x[-1] - x[-2])
        d2 = abs(x[0] - pred)
        loc2 = (sum(abs(x[i] - 2.0 * x[i - 1] + x[i - 2])
                     for i in range(n - 2000, n)) / 2000.0
                + sum(abs(x[i] - 2.0 * x[i - 1] + x[i - 2])
                      for i in range(2, 2002)) / 2000.0) / 2.0
        return step, d2, loc2

    for nm, x in ([("L", l)] if ch < 2 else [("L", l), ("R", r)]):
        step, d2, loc2 = seam(x)
        print("  loop 接缝%s  二阶不连续 %.1f LSB (%.0f dBFS)，"
              "仅为邻近平均曲率的 %.0f%%"
              % (nm, d2, 20.0 * math.log10(max(d2, 1e-9) / 32768.0),
                 100.0 * d2 / (loc2 or 1.0)))


def main():
    if len(sys.argv) >= 3 and sys.argv[1] == "--analyze":
        path = sys.argv[2]
        looped = True
        imp = path + ".import"
        if os.path.exists(imp):
            with open(imp, "r", encoding="utf-8", errors="ignore") as f:
                for line in f:
                    if line.startswith("edit/loop_mode="):
                        looped = line.split("=", 1)[1].strip() != "0"
        analyze(path, looped=looped)
        return
    t = time.time()
    print("生成 bgm_calm.wav …", flush=True)
    l, r = make_bgm()
    bgm = os.path.join(OUT, "bgm_calm.wav")
    write_wav(bgm, l, r)
    analyze(bgm)

    print("\n生成 fanfare.wav …", flush=True)
    l, r = make_fanfare()
    fan = os.path.join(OUT, "fanfare.wav")
    write_wav(fan, l, r)
    analyze(fan, looped=False)
    print("\n总耗时 %.1f 秒" % (time.time() - t))


if __name__ == "__main__":
    main()
