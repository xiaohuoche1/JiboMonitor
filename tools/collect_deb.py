#!/usr/bin/env python3
"""把 Theos 产出的 .deb 收进 dist/，并用 layout/DEBIAN/control 重写控制信息。"""
import glob
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
scheme = sys.argv[1] if len(sys.argv) > 1 else "rootless"
dist = os.path.join(ROOT, "dist")
os.makedirs(dist, exist_ok=True)
out = os.path.join(dist, "JiboMonitor_%s.deb" % scheme)

arch = "iphoneos-arm64e" if scheme == "roothide" else "iphoneos-arm64"

cands = sorted(glob.glob(os.path.join(ROOT, "packages", "*.deb")))
picked = None
for c in cands:
    base = os.path.basename(c)
    if scheme == "roothide" and "roothide" in base:
        picked = c
        break
    if scheme == "rootless" and "roothide" not in base:
        picked = c
        break
if picked is None and cands:
    picked = cands[0]

tmp = os.path.join(dist, "_raw_%s.deb" % scheme)
if picked:
    print("Theos 产物:", os.path.basename(picked))
    import shutil
    shutil.copy2(picked, tmp)
else:
    print("未找到 Theos 产物，改用自研打包")
    rc = subprocess.call([sys.executable, os.path.join(ROOT, "tools", "mkdeb.py"), scheme, tmp])
    if rc != 0:
        print("自研打包失败 rc=%d" % rc)
        sys.exit(1)

# 用 layout/DEBIAN/control 重写控制信息（版本号、架构、描述）
rc = subprocess.call([sys.executable, os.path.join(ROOT, "tools", "fix_deb_control.py"),
                      tmp, out, arch])
if rc != 0:
    print("控制信息重写失败")
    sys.exit(1)

rc = subprocess.call([sys.executable, os.path.join(ROOT, "tools", "verify_deb.py"), out])
if rc != 0:
    print("deb 结构校验未通过")
sys.exit(rc)