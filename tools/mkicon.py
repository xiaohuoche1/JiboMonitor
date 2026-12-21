#!/usr/bin/env python3
"""JiboMonitor 图标生成。

图标设计源：icon/JiboMonitorIcon.svg（完整波形）与 icon/JiboMonitorIcon-mini.svg（小尺寸精简波形）。
本脚本用 rsvg-convert 按精确尺寸渲染全套 AppIcon，四角透明。

为什么必须优先用 SVG：
  旧版是在这里用代码自绘图标。CI 的 "Generate icons" 步骤会执行本脚本，
  如果脚本自绘，就会把仓库里已有的 PNG **覆盖掉**，换新图标永远不生效。
  所以现在改为：找到 SVG 就渲染；找不到 SVG 才退回旧的自绘逻辑（保底）。

尺寸映射：
  AppIcon1024 / AppIcon512 / AppIcon60@3x(180) / AppIcon60@2x(120) / AppIcon40@2x(80)  → 完整波形
  AppIcon29@3x(87) / AppIcon29@2x(58)                                                → mini 精简波形
  小尺寸用精简版，是因为 29pt 这一档在 58/87px 下完整波形会糊成一条线。
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
OUT = os.path.join(PROJ, "JiboMonitor")
ICON_DIR = os.path.join(PROJ, "icon")
os.makedirs(OUT, exist_ok=True)

RASTER = os.path.join(ICON_DIR, "AppIconSource.png")  # 位图定版源（优先）
FULL_SVG = os.path.join(ICON_DIR, "JiboMonitorIcon.svg")
MINI_SVG = os.path.join(ICON_DIR, "JiboMonitorIcon-mini.svg")

# (输出文件名, 边长, 是否用小尺寸精简版)
TARGETS = [
    ("AppIcon1024.png", 1024, False),
    ("AppIcon512.png", 512, False),
    ("AppIcon60@3x.png", 180, False),
    ("AppIcon60@2x.png", 120, False),
    ("AppIcon29@3x.png", 87, True),
    ("AppIcon29@2x.png", 58, True),
    ("AppIcon40@2x.png", 80, True),
]


def which_rsvg():
    p = shutil.which("rsvg-convert")
    if p:
        return p
    for cand in ("/usr/bin/rsvg-convert", "/usr/local/bin/rsvg-convert", "/opt/homebrew/bin/rsvg-convert"):
        if os.path.isfile(cand) and os.access(cand, os.X_OK):
            return cand
    return None


def render_from_raster():
    """位图源优先：AppIconSource.png（1024）等比降采样出全套。
    位图无法像 SVG 那样精确重绘，所以 PNG 定版后以 icon/PNG_SHA256.json 为准；
    本函数只在源比现有 PNG 新、或 PNG 缺失时才渲染，避免覆盖手改过的成品。"""
    if not os.path.isfile(RASTER):
        return False, "没有位图源"
    try:
        from PIL import Image, ImageFilter, ImageEnhance
    except ImportError:
        return False, "没有 Pillow"
    src = Image.open(RASTER).convert("RGB")
    if src.size[0] != src.size[1]:
        return False, "位图源不是正方形"
    newest = max([os.path.getmtime(os.path.join(OUT, n)) for n, _, _ in TARGETS
                  if os.path.isfile(os.path.join(OUT, n))] or [0])
    missing = [n for n, _, _ in TARGETS if not os.path.isfile(os.path.join(OUT, n))]
    if not missing and os.path.getmtime(RASTER) <= newest:
        return True, "位图对应 PNG 已是最新，跳过重渲染"
    for name, size, _mini in TARGETS:
        im = src if size == src.size[0] else src.resize((size, size), Image.LANCZOS)
        if size >= 180:
            im = im.filter(ImageFilter.UnsharpMask(radius=size / 512 * 1.6, percent=190, threshold=1))
            im = ImageEnhance.Contrast(im).enhance(1.06)
        elif size > 87:
            im = im.filter(ImageFilter.UnsharpMask(radius=0.7, percent=110, threshold=2))
        im.save(os.path.join(OUT, name))
    return True, "位图渲染完成"


def render_from_svg():
    rsvg = which_rsvg()
    if not rsvg:
        return False, "找不到 rsvg-convert"
    if not os.path.isfile(FULL_SVG):
        return False, "找不到 %s" % FULL_SVG

    ok = []
    for name, size, mini in TARGETS:
        src = MINI_SVG if mini else FULL_SVG
        if mini and not os.path.isfile(src):
            src = FULL_SVG  # 没有 mini 就用完整版，不阻断构建
        dst = os.path.join(OUT, name)
        r = subprocess.run([rsvg, "-w", str(size), "-h", str(size), "-o", dst, src],
                           capture_output=True)
        if r.returncode != 0:
            return False, "渲染失败 %s: %s" % (name, r.stderr.decode("utf-8", "replace")[:200])
        ok.append(name)
    return True, ok


def legacy_draw():
    """保底：没有 SVG 时的旧自绘逻辑（仅在无法渲染时使用）。"""
    import struct
    import zlib
    import math

    def blend(dst, src, a):
        return tuple(int(dst[i] * (1 - a) + src[i] * a) for i in range(3))

    class Canvas:
        def __init__(self, w, h):
            self.w, self.h = w, h
            self.px = [[(0.0, 0.0, 0.0, 0.0)] * w for _ in range(h)]

        def save(self, path):
            raw = bytearray()
            for y in range(self.h):
                raw.append(0)
                for x in range(self.w):
                    r, g, b, a = self.px[y][x]
                    raw += bytes((min(255, max(0, int(r))), min(255, max(0, int(g))),
                                  min(255, max(0, int(b))), min(255, max(0, int(a * 255)))))
            def chunk(tag, data):
                return (struct.pack(">I", len(data)) + tag + data +
                        struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))
            png = b"\x89PNG\r\n\x1a\n"
            png += chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0))
            png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
            png += chunk(b"IEND", b"")
            with open(path, "wb") as f:
                f.write(png)

    def make(size):
        c = Canvas(size, size)
        k = size / 512.0
        for y in range(size):
            t = y / (size - 1)
            rgb = (int(10 + t * 16), int(45 + t * 25), int(87 + t * 81))
            for x in range(size):
                c.px[y][x] = (rgb[0], rgb[1], rgb[2], 1.0)
        rad = int(112 * k)
        for y in range(size):
            for x in range(size):
                cx = min(max(x, rad), size - 1 - rad)
                cy = min(max(y, rad), size - 1 - rad)
                if (x - cx) ** 2 + (y - cy) ** 2 > rad * rad:
                    r, g, b, _ = c.px[y][x]
                    c.px[y][x] = (r, g, b, 0.0)
        return c

    for name, sz, _mini in TARGETS:
        make(sz).save(os.path.join(OUT, name))


def main():
    ok, info = render_from_raster()
    if ok:
        print("icons ok (raster):", info)
        return 0
    ok, info = render_from_svg()
    if ok:
        print("icons ok (svg):", sorted(info))
        return 0
    print("SVG 渲染不可用（%s），退回自绘" % info, file=sys.stderr)
    legacy_draw()
    print("icons ok (legacy):", sorted(n for n, _, _ in TARGETS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
