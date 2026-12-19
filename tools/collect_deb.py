#!/usr/bin/env python3
"""把 Theos 产出的 .deb 收进 dist/；失败则用自研打包兜底，最后校验结构。"""
import glob
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
scheme = sys.argv[1] if len(sys.argv) > 1 else "rootless"
dist = os.path.join(ROOT, "dist")
os.makedirs(dist, exist_ok=True)
out = os.path.join(dist, "JiboMonitor_%s.deb" % scheme)

cands = sorted(glob.glob(os.path.join(ROOT, "packages", "*.deb")))
picked = None
for c in cands:
    if scheme == "roothide" and "roothide" in os.path.basename(c):
        picked = c
        break
    if scheme == "rootless" and "roothide" not in os.path.basename(c):
        picked = c
        break
if picked is None and cands:
    picked = cands[0]

if picked:
    shutil.copy2(picked, out)
    print("已收集 Theos 产物:", os.path.basename(picked), "->", out)
else:
    print("未找到 Theos 产物，改用自研打包")
    rc = subprocess.call([sys.executable, os.path.join(ROOT, "tools", "mkdeb.py"), scheme, out])
    if rc != 0:
        print("自研打包失败 rc=%d" % rc)
        sys.exit(1)

# 结构校验
rc = subprocess.call([sys.executable, os.path.join(ROOT, "tools", "verify_deb.py"), out])
if rc != 0:
    print("deb 结构校验未通过")
sys.exit(rc)