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
    import runpy
    runpy.run_path(os.path.join(ROOT, "tools", "gen_icon_v31.py"))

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


def make_sounds():
    # 仅保活/静音来电资源；实际提醒声音由 iOS 播放。
    sr = 44100
    write_wav(os.path.join(RES, "silence.wav"), [0.0] * sr)
    print("sounds: silence.wav")


if __name__ == "__main__":
    make_icon()
    make_sample_screenshot()
    make_sounds()

