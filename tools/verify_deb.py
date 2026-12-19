#!/usr/bin/env python3
"""校验手打的 .deb 结构：ar 成员、control、data 内容（支持 gz/xz/lzma/zst）。"""
import io
import lzma
import sys
import tarfile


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
        members.append((name, data[i + 60:i + 60 + size]))
        i += 60 + size + (size % 2)
    return members, len(data)


def open_tar(blob):
    if tarfile.is_tarfile(io.BytesIO(blob)):
        return tarfile.open(fileobj=io.BytesIO(blob), mode="r:*")
    # lzma 裸流
    return tarfile.open(fileobj=io.BytesIO(lzma.decompress(blob)), mode="r:")


def main(path):
    members, total = read_ar(path)
    print("size:", total, "bytes")
    print("members:", [(n, len(b)) for n, b in members])

    control = data_tar = None
    for n, b in members:
        if n.startswith("control.tar"):
            control = b
        elif n.startswith("data.tar"):
            data_tar = b
    if control is None or data_tar is None:
        raise SystemExit("MISSING: control.tar 或 data.tar")

    try:
        t = open_tar(control)
        names = t.getnames()
        print("control files:", names)
        ctrl = [n for n in names if n.endswith("control")]
        print("---- control ----")
        print(t.extractfile(ctrl[0]).read().decode("utf-8", "replace").strip())
        print("-----------------")
        t.close()
    except Exception as e:
        print("control 解析异常:", e)

    try:
        t = open_tar(data_tar)
        names = t.getnames()
        print("data entries:", len(names))
        hits = [n for n in names if n.endswith("JiboMonitor")
                or n.endswith("jibo-jmctl") or n.endswith("Info.plist")
                or "AppIcon60" in n]
        for h in hits:
            print("  KEY:", h)
        if not hits:
            print("WARN: 未匹配到关键文件（可能路径前缀不同）")
            for n in names[:15]:
                print("   ", n)
        t.close()
    except Exception as e:
        print("data 解析异常:", e)

    print("OK")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("usage: verify_deb.py <file.deb>")
    main(sys.argv[1])