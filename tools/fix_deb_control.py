#!/usr/bin/env python3
"""重写 .deb 内的 control.tar.gz（用 layout/DEBIAN/control 的正式版），保留 data.tar 不动。

用法: python3 tools/fix_deb_control.py <in.deb> <out.deb> [arch]
"""
import io
import os
import sys
import tarfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read_ar(path):
    data = open(path, "rb").read()
    if data[:8] != b"!<arch>\n":
        raise SystemExit("BAD MAGIC: 不是 ar 归档")
    i = 8
    members = []
    while i + 60 <= len(data):
        hdr = data[i:i + 60]
        name = hdr[0:16].decode("ascii", "replace").strip().rstrip("/")
        size = int(hdr[48:58].decode("ascii").strip())
        members.append([name, data[i + 60:i + 60 + size]])
        i += 60 + size + (size % 2)
    return members


def ar_member(name, data):
    hdr = "%-16s%-12d%-6d%-6d%-8s%-10d" % (name, int(time.time()), 0, 0, "100644", len(data))
    hdr = hdr.encode("ascii")
    pad = b"\n" if len(data) % 2 else b""
    return hdr + b"`\n" + data + pad


def build_control(arch=None):
    text = open(os.path.join(ROOT, "layout", "DEBIAN", "control"), encoding="utf-8").read()
    if arch:
        text = "\n".join(("Architecture: " + arch) if ln.startswith("Architecture:") else ln
                         for ln in text.split("\n"))
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz", format=tarfile.GNU_FORMAT) as t:
        raw = text.encode("utf-8")
        ti = tarfile.TarInfo("./control")
        ti.size = len(raw)
        ti.mode = 0o644
        ti.mtime = int(time.time())
        ti.uid = ti.gid = 0
        ti.uname = ti.gname = "root"
        t.addfile(ti, io.BytesIO(raw))
    return buf.getvalue(), text


def main(inp, outp, arch=None):
    members = read_ar(inp)
    print("in members:", [m[0] for m in members])
    control, text = build_control(arch)
    # 去掉原 control.tar 和重复的 debian-binary，只重建一次
    keep = [[n, b] for n, b in members
            if not n.startswith("control.tar") and not n.startswith("debian-binary")]
    if not any(n.startswith("data.tar") for n, _ in keep):
        raise SystemExit("缺少 data.tar")

    out = b"!<arch>\n"
    out += ar_member("debian-binary", b"2.0\n")
    out += ar_member("control.tar.gz", control)
    for n, b in keep:
        out += ar_member(n, b)
    with open(outp, "wb") as f:
        f.write(out)
    print("wrote", outp, len(out), "bytes")
    print("---- control ----")
    print(text.strip())


if __name__ == "__main__":
    if len(sys.argv) < 3:
        raise SystemExit("usage: fix_deb_control.py <in.deb> <out.deb> [arch]")
    main(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)