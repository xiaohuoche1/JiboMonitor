#!/usr/bin/env python3
"""生成 JiboMonitor 应用图标（在 CI 里运行，需要 pillow）。"""
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "JiboMonitor")
OUT = os.path.normpath(OUT)
os.makedirs(OUT, exist_ok=True)
S = 1024


def grad(size, top, bot):
    img = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        d.line((0, y, size, y), fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    return img


def rounded_mask(size, radius):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    return m


base = grad(S, (16, 24, 46), (38, 22, 60)).convert("RGBA")
d = ImageDraw.Draw(base, "RGBA")


def rrect(dr, box, r, fill, outline=None, w=4):
    dr.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=w)


# 底部长条（进程列表）
rrect(d, (96, 620, 928, 880), 44, (255, 255, 255, 26), (255, 255, 255, 40), 4)
for i, frac in enumerate([0.86, 0.6, 0.38]):
    y = 664 + i * 78
    rrect(d, (140, y, 476, y + 44), 22, (255, 255, 255, 30))
    rrect(d, (140, y, 140 + int(336 * frac), y + 44), 22,
          [(52, 211, 235, 235), (255, 172, 90, 235), (160, 190, 255, 235)][i])


def ring(cx, cy, rad, thick, pct, color, track=(255, 255, 255, 40)):
    d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], outline=track, width=thick)
    d.arc([cx - rad, cy - rad, cx + rad, cy + rad], start=-90, end=-90 + int(360 * pct),
          fill=color, width=thick)


ring(248, 430, 112, 30, 0.68, (52, 211, 235, 255))
ring(464, 390, 112, 30, 0.45, (255, 122, 90, 255))
ring(680, 460, 112, 30, 0.82, (140, 226, 132, 255))

# 中心温度计
d.rounded_rectangle([452, 180, 500, 330], radius=24, fill=(255, 255, 255, 235))
d.ellipse([434, 300, 518, 384], fill=(255, 122, 90, 255))
d.rounded_rectangle([462, 250, 490, 320], radius=14, fill=(255, 122, 90, 255))

img = base
img.putalpha(rounded_mask(S, 226))
img.save(os.path.join(OUT, "AppIcon1024.png"))
for name, sz in [("AppIcon512.png", 512), ("AppIcon60@3x.png", 180), ("AppIcon60@2x.png", 120),
                 ("AppIcon29@3x.png", 87), ("AppIcon29@2x.png", 58), ("AppIcon40@2x.png", 80)]:
    img.resize((sz, sz), Image.LANCZOS).save(os.path.join(OUT, name))
print("icons written to", OUT)
print(sorted(os.listdir(OUT)))