#!/usr/bin/env python3
"""还原源码到仓库：优先应用 .payload/patch.NN (base64 → xz → unified diff)，兼容旧 chunk.NN tar。
所有载荷需和 PAYLOAD_SHA256 一致；不匹配或补丁不适用即失败，避免错误构建。
"""
import base64, hashlib, io, lzma, os, subprocess, sys, tarfile
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PD=os.path.join(ROOT,'.payload'); SHA=os.path.join(PD,'PAYLOAD_SHA256')
SCRIPTS=('preinst','postinst','prerm','postrm','extrainst_')
def fix_modes():
 d=os.path.join(ROOT,'layout','DEBIAN')
 if os.path.isdir(d):
  for n in os.listdir(d):
   if n in SCRIPTS: os.chmod(os.path.join(d,n),0o755)
def main():
 if not os.path.isdir(PD): fix_modes(); return 0
 prefix='patch.'; files=sorted(x for x in os.listdir(PD) if x.startswith(prefix)); mode='patch'
 if not files: prefix='chunk.'; files=sorted(x for x in os.listdir(PD) if x.startswith(prefix)); mode='tar'
 if not files: print('no payload chunks'); fix_modes(); return 0
 b64=''.join(open(os.path.join(PD,n),encoding='ascii').read().strip() for n in files)
 raw=base64.b64decode(b64); digest=hashlib.sha256(raw).hexdigest()
 print('载荷块:',len(files),'sha256:',digest)
 if os.path.isfile(SHA):
  expect=open(SHA,encoding='ascii').read().strip().split()[0]
  if digest!=expect: print('payload sha mismatch:',expect); return 1
 if mode=='patch':
  p=os.path.join(PD,'_apply.diff'); open(p,'wb').write(lzma.decompress(raw))
  for args in (['patch','-p1','--dry-run','-f','-i',p],['patch','-p1','-f','-i',p]):
   r=subprocess.run(args,cwd=ROOT,capture_output=True); print(r.stdout.decode(errors='replace')[-2500:])
   if r.returncode: print(r.stderr.decode(errors='replace')[-1500:]); return 1
  os.unlink(p)
 else:
  tf=tarfile.open(fileobj=io.BytesIO(lzma.decompress(raw)))
  for m in tf.getmembers():
   if not m.isfile(): continue
   rel=m.name[4:] if m.name.startswith('src/') else m.name
   if not rel or rel.startswith('/') or '..' in rel.split('/'): continue
   dst=os.path.join(ROOT,rel); os.makedirs(os.path.dirname(dst),exist_ok=True)
   with open(dst,'wb') as f: f.write(tf.extractfile(m).read())
 fix_modes(); return 0
if __name__=='__main__': sys.exit(main())