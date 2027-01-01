#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成盯播 3.0 的本地素材：App 图标、铃声、静音保活音频、识别自检样例图。
用法：python tools/gen_assets.py
"""
import math
import os
import struct
import wave

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "ios", "DingBo", "Resources")
ASSETS = os.path.join(ROOT, "ios", "DingBo", "Assets.xcassets")
os.makedirs(RES, exist_ok=True)
os.makedirs(os.path.join(ASSETS, "AppIcon.appiconset"), exist_ok=True)

FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"
FONT_REG = r"C:\Windows\Fonts\msyh.ttc"


def hex_rgb(h):
    return ((h >> 16) & 0xFF, (h >> 8) & 0xFF, h & 0xFF)


def vertical_gradient(size, top, bottom):
    w, h = size
    img = Image.new("RGB", size)
    d = ImageDraw.Draw(img)
    c1, c2 = hex_rgb(top), hex_rgb(bottom)
    for y in range(h):
        t = y / max(1, h - 1)
        c = tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3))
        d.line([(0, y), (w, y)], fill=c)
    return img


def soft_glow(size, center, radius, color, alpha, blur):
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    d.ellipse([cx - radius, cy - radius, cx + radius, cy + radius], fill=color + (alpha,))
    return layer.filter(ImageFilter.GaussianBlur(blur))


def make_icon():
    """简约科技风 · 支付宝蓝 App 图标"""
    S = 1024
    base = vertical_gradient((S, S), 0x3592FF, 0x0B5BE6).convert("RGBA")

    # 左上柔光 + 右下青色氛围光
    base = Image.alpha_composite(base, soft_glow((S, S), (250, 190), 320, (255, 255, 255), 95, 190))
    base = Image.alpha_composite(base, soft_glow((S, S), (860, 880), 300, (92, 224, 255), 95, 190))

    # 细网格（科技感）
    grid = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    for v in range(0, S + 1, 128):
        gd.line([(v, 0), (v, S)], fill=(255, 255, 255, 16), width=2)
        gd.line([(0, v), (S, v)], fill=(255, 255, 255, 16), width=2)
    base = Image.alpha_composite(base, grid)

    # 同心广播弧线
    ring = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    cx, cy = S // 2, S // 2
    for radius, width, alpha in [(356, 16, 58), (292, 18, 86), (228, 20, 118)]:
        rd.arc([cx - radius, cy - radius, cx + radius, cy + radius], start=-52, end=232,
               fill=(255, 255, 255, alpha), width=width)
        rd.arc([cx - radius, cy - radius, cx + radius, cy + radius], start=-52, end=-10,
               fill=(255, 255, 255, min(255, alpha + 90)), width=width)
    base = Image.alpha_composite(base, ring)

    # 中心白色圆 + 字形
    disc = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dd = ImageDraw.Draw(disc)
    dd.ellipse([cx - 196, cy - 196, cx + 196, cy + 196], fill=(255, 255, 255, 26))
    dd.ellipse([cx - 196, cy - 196, cx + 196, cy + 196], outline=(255, 255, 255, 150), width=6)
    base = Image.alpha_composite(base, disc)

    font = ImageFont.truetype(FONT_BOLD, 292)
    mask = Image.new("L", (S, S), 0)
    md = ImageDraw.Draw(mask)
    bbox = md.textbbox((0, 0), "盯", font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    tx = (S - tw) // 2 - bbox[0]
    ty = (S - th) // 2 - bbox[1] - 4
    md.text((tx, ty), "盯", font=font, fill=255)

    # 字的柔和投影
    shadow_mask = mask.filter(ImageFilter.GaussianBlur(16))
    shadow = Image.new("RGBA", (S, S), (5, 42, 120, 0))
    shadow.putalpha(shadow_mask.point(lambda v: int(v * 0.55)))
    shadow = shadow.transform((S, S), Image.AFFINE, (1, 0, 0, 0, 1, -10), resample=Image.BICUBIC)
    shadow.putalpha(shadow_mask.point(lambda v: int(v * 0.5)))
    base = Image.alpha_composite(base, shadow)

    glyph_grad = vertical_gradient((S, S), 0xFFFFFF, 0xE3F1FF).convert("RGBA")
    glyph = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glyph.paste(glyph_grad, (0, 0), mask)
    base = Image.alpha_composite(base, glyph)

    # 右下角信号点
    dot = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dp = ImageDraw.Draw(dot)
    dx, dy = 748, 752
    dp.ellipse([dx - 58, dy - 58, dx + 58, dy + 58], outline=(255, 255, 255, 90), width=6)
    dp.ellipse([dx - 34, dy - 34, dx + 34, dy + 34], fill=(255, 255, 255, 245))
    base = Image.alpha_composite(base, dot)

    out = base.convert("RGB")
    path = os.path.join(ASSETS, "AppIcon.appiconset", "AppIcon-1024.png")
    out.save(path, "PNG")
    print("icon:", path)


def make_sample_screenshot():
    W, H = 1179, 2556
    img = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(img)

    f_big = ImageFont.truetype(FONT_BOLD, 72)
    f_title = ImageFont.truetype(FONT_BOLD, 48)
    f_body = ImageFont.truetype(FONT_REG, 36)
    f_small = ImageFont.truetype(FONT_REG, 30)
    f_tiny = ImageFont.truetype(FONT_REG, 26)

    # 状态栏
    d.text((96, 62), "13:53", font=ImageFont.truetype(FONT_BOLD, 44), fill=(255, 255, 255))
    # 顶部横幅
    banner = "直播已结束"
    bw = d.textlength(banner, font=f_big)
    d.text(((W - bw) / 2, 178), banner, font=f_big, fill=(255, 255, 255))
    # 关闭按钮
    cx, cy, r = W - 118, 212, 26
    d.line([(cx - r, cy - r), (cx + r, cy + r)], fill=(255, 255, 255), width=8)
    d.line([(cx - r, cy + r), (cx + r, cy - r)], fill=(255, 255, 255), width=8)

    # 主播信息
    ax, ay, ar = 200, 520, 98
    d.ellipse([ax - ar, ay - ar, ax + ar, ay + ar], fill=(16, 16, 18), outline=(255, 255, 255), width=6)
    f_logo = ImageFont.truetype(FONT_BOLD, 44)
    lw = d.textlength("Bas", font=f_logo)
    d.text((ax - lw / 2, ay - 30), "Bas", font=f_logo, fill=(255, 255, 255))
    d.text((340, 448), "Bas Studio & 商艺社", font=f_title, fill=(255, 255, 255))
    d.text((340, 522), "1人看过", font=f_small, fill=(150, 150, 156))

    # 预约卡片
    d.rounded_rectangle([84, 700, W - 84, 1110], radius=36, fill=(28, 28, 31))
    d.text((128, 762), "提前预约，锁定下场精彩直播~", font=f_title, fill=(255, 255, 255))
    d.line([(128, 870), (W - 128, 870)], fill=(62, 62, 66), width=2)
    d.text((128, 960), "多人想看", font=f_body, fill=(240, 240, 242))
    d.rounded_rectangle([W - 420, 928, W - 128, 1030], radius=14, fill=(70, 70, 74))
    d.text((W - 330, 950), "已预约", font=f_body, fill=(235, 235, 238))

    # 关注引导卡片
    d.rounded_rectangle([84, 1160, W - 84, 1480], radius=36, fill=(24, 24, 27))
    d.text((130, 1236), "去关注频道", font=f_title, fill=(255, 255, 255))
    d.text((130, 1316), "看关注的主播直播", font=f_small, fill=(170, 170, 176))
    d.text((W - 190, 1290), "›", font=ImageFont.truetype(FONT_BOLD, 84), fill=(200, 200, 205))

    # 推荐区
    d.line([(100, 1640), (W / 2 - 150, 1640)], fill=(50, 50, 54), width=2)
    d.line([(W / 2 + 150, 1640), (W - 100, 1640)], fill=(50, 50, 54), width=2)
    guess = "猜你喜欢"
    gw = d.textlength(guess, font=f_body)
    d.text(((W - gw) / 2, 1612), guess, font=f_body, fill=(130, 130, 136))

    d.rounded_rectangle([84, 1720, 570, 2360], radius=24, fill=(36, 32, 36))
    d.rounded_rectangle([606, 1720, W - 84, 2360], radius=24, fill=(38, 40, 46))
    d.text((120, 2260), "山里的苗族姑娘", font=f_body, fill=(255, 255, 255))
    d.text((642, 2260), "南昌同城的来聊天！", font=f_body, fill=(255, 255, 255))
    d.text((516, 2260), "10", font=f_small, fill=(200, 200, 205))
    d.text((W - 124, 2260), "0", font=f_small, fill=(200, 200, 205))

    d.text((100, 2430), "本图为盯播内置自检样例 · 非真实直播间", font=f_tiny, fill=(86, 86, 92))

    path = os.path.join(RES, "sample_ended.png")
    img.save(path, "PNG", optimize=True)
    print("sample:", path)


def write_wav(path, samples, sr=44100):
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames += struct.pack("<h", int(v * 32767))
        w.writeframes(bytes(frames))


def midi(note):
    return 440.0 * (2 ** ((note - 69) / 12))


def make_sounds():
    sr = 44100

    # 1) 静音保活
    write_wav(os.path.join(RES, "silence.wav"), [0.0] * sr)

    # 2) 来电铃声：明亮的马林巴 / 钟琴旋律，4.0 秒循环
    dur = 4.0
    n = int(sr * dur)
    buf = [0.0] * n
    melody = [76, 79, 84, 83, 79, 76, 81, 79, 76, 79, 84, 88, 86, 84, 83, 79]
    step = dur / len(melody)

    def tone(start, freq, length, amp, decay=3.4):
        i0 = int(start * sr)
        for k in range(int(length * sr)):
            idx = i0 + k
            if idx >= n:
                break
            t = k / sr
            env = min(1.0, t / 0.005) * math.exp(-t * decay)
            s = (
                math.sin(2 * math.pi * freq * t)
                + 0.38 * math.sin(2 * math.pi * freq * 4 * t) * math.exp(-t * 10)
                + 0.14 * math.sin(2 * math.pi * freq * 10 * t) * math.exp(-t * 16)
            )
            buf[idx] += amp * env * s / 1.25

    for i, note in enumerate(melody):
        amp = 0.62 if i % 4 == 0 else 0.5
        tone(i * step, midi(note), 0.6, amp)
        if i % 4 == 0:
            tone(i * step, midi(note + 12), 0.45, 0.2)

    fade = int(0.02 * sr)
    for k in range(fade):
        g = k / fade
        buf[k] *= g
        buf[n - 1 - k] *= g
    peak = max(abs(x) for x in buf) or 1.0
    buf = [x * 0.9 / peak for x in buf]
    write_wav(os.path.join(RES, "alarm_ring.wav"), buf, sr)

    # 3) 经典电话铃：老式座机双铃（两阵铃声）
    dur = 4.0
    n = int(sr * dur)
    buf = [0.0] * n

    def bell_burst(start, length, amp=0.9):
        i0 = int(start * sr)
        for k in range(int(length * sr)):
            idx = i0 + k
            if idx >= n:
                break
            t = k / sr
            env = min(1.0, t / 0.01) * min(1.0, (length - t) / 0.04)
            trem = 0.55 + 0.45 * math.sin(2 * math.pi * 18 * t)
            s = (math.sin(2 * math.pi * 1230 * t) + 0.85 * math.sin(2 * math.pi * 1470 * t)) * trem
            buf[idx] += amp * env * s / 1.85

    for start_at in (0.0, 0.55, 2.0, 2.55):
        bell_burst(start_at, 0.42)
    peak = max(abs(x) for x in buf) or 1.0
    buf = [x * 0.85 / peak for x in buf]
    write_wav(os.path.join(RES, "alarm_classic.wav"), buf, sr)

    # 4) 警笛：高低双音扫频，3.2 秒循环
    dur = 3.2
    n = int(sr * dur)
    buf = [0.0] * n
    phase = 0.0
    for k in range(n):
        t = k / sr
        cycle = (t % 0.8) / 0.8
        tri = 1.0 - abs(2.0 * cycle - 1.0)
        freq = 660.0 + (1100.0 - 660.0) * tri
        phase += 2 * math.pi * freq / sr
        env = min(1.0, t / 0.02) * min(1.0, (dur - t) / 0.02)
        s = math.sin(phase) + 0.35 * math.sin(2 * phase) + 0.12 * math.sin(3 * phase)
        buf[k] = 0.8 * env * s / 1.35
    write_wav(os.path.join(RES, "alarm_siren.wav"), buf, sr)

    print("sounds: silence.wav, alarm_ring.wav, alarm_classic.wav, alarm_siren.wav")


if __name__ == "__main__":
    make_icon()
    make_sample_screenshot()
    make_sounds()
