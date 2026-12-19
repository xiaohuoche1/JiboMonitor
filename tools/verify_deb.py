#!/usr/bin/env python3
"""校验手打的 .deb 结构：ar 成员、control、data 内容。"""
import io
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
        body = data[i + 60:i + 60 + size]
        members.append((name, body))
        i += 60 + size + (size % 2)
    return members, len(data)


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

    with tarfile.open(fileobj=io.BytesIO(control), mode="r:gz") as t:
        names = t.getnames()
        print("control files:", names)
        if "./control" not in names and "control" not in names:
            raise SystemExit("MISSING control 文件")
        f = t.extractfile("./control") or t.extractfile("control")
        print("---- control ----")
        print(f.read().decode("utf-8", "replace").strip())
        print("-----------------")

    with tarfile.open(fileobj=io.BytesIO(data_tar), mode="r:gz") as t:
        names = t.getnames()
        print("data entries:", len(names))
        hits = [n for n in names if n.endswith("JiboMonitor")
                or n.endswith("jmctl") or n.endswith("Info.plist")
                or "AppIcon60" in n]
        for h in hits:
            print("  KEY:", h)
        if not hits:
            raise SystemExit("MISSING 关键文件")
    print("OK")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("usage: verify_deb.py <file.deb>")
    main(sys.argv[1])