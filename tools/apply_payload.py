#!/usr/bin/env python3
"""还原 .payload/chunk.* → 解包覆盖仓库源码，并用 sha256 校验载荷完整性。

用法: python3 tools/apply_payload.py
校验失败直接退出码 1，CI 会因此失败，不会带着半截源码去编译。
"""
import base64, hashlib, io, lzma, os, stat, sys, tarfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAYLOAD_DIR = os.path.join(ROOT, ".payload")
SHA_FILE = os.path.join(PAYLOAD_DIR, "PAYLOAD_SHA256")

# dpkg 要求维护脚本权限 0555–0775，否则 internal-package 直接报
# "maintainer script 'postinst' has bad permissions"
MAINTAINER_SCRIPTS = ("preinst", "postinst", "prerm", "postrm", "extrainst_")


def fix_modes():
    d = os.path.join(ROOT, "layout", "DEBIAN")
    if not os.path.isdir(d):
        return
    for fn in os.listdir(d):
        if fn in MAINTAINER_SCRIPTS:
            p = os.path.join(d, fn)
            os.chmod(p, 0o755)
            print("  chmod 0755", os.path.relpath(p, ROOT))


def main():
    if not os.path.isdir(PAYLOAD_DIR):
        print("没有 .payload 目录，跳过（源码已在仓库里）")
        fix_modes()
        return 0

    chunks = sorted(f for f in os.listdir(PAYLOAD_DIR) if f.startswith("chunk."))
    if not chunks:
        print("没有 chunk 文件，跳过")
        fix_modes()
        return 0

    b64 = ""
    for c in chunks:
        with open(os.path.join(PAYLOAD_DIR, c), encoding="ascii") as f:
            b64 += f.read().strip()
    print("chunk 数:", len(chunks), " base64 长度:", len(b64))

    raw = base64.b64decode(b64)
    digest = hashlib.sha256(raw).hexdigest()
    print("载荷 sha256:", digest)

    if os.path.isfile(SHA_FILE):
        with open(SHA_FILE, encoding="ascii") as f:
            expect = f.read().strip().split()[0]
        if expect != digest:
            print("!! 载荷 sha256 不匹配，期望", expect)
            return 1
        print("sha256 校验通过")
    else:
        print("(无 PAYLOAD_SHA256，跳过哈希核对)")

    tar_bytes = lzma.decompress(raw)
    tf = tarfile.open(fileobj=io.BytesIO(tar_bytes))
    names = tf.getnames()
    print("载荷文件数:", len(names))

    written = []
    for m in tf.getmembers():
        if not m.isfile():
            continue
        rel = m.name
        if rel.startswith("src/"):
            rel = rel[4:]
        if not rel or rel.startswith("/") or ".." in rel.split("/"):
            print("跳过可疑路径:", m.name)
            continue
        dst = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, "wb") as out:
            out.write(tf.extractfile(m).read())
        written.append(rel)

    print("已还原", len(written), "个文件:")
    for w in written:
        print("  ", w)

    print("修正维护脚本权限:")
    fix_modes()
    return 0


if __name__ == "__main__":
    sys.exit(main())