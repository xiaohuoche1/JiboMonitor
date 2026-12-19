#!/usr/bin/env python3
"""Re-sign final staged bundle and helper using Apple's codesign, then repack."""
import io,os,subprocess,sys,tarfile,tempfile
from pathlib import Path
from inject_plist import read_ar,ar_member,decompress
root=Path(__file__).resolve().parent.parent
path=Path(sys.argv[1]);scheme=sys.argv[2]
members=read_ar(path)
with tempfile.TemporaryDirectory() as td:
 stage=Path(td)
 for name,blob in members:
  if name.startswith('data.tar'):
   raw,kind=decompress(blob,name)
   with tarfile.open(fileobj=io.BytesIO(raw),mode='r:') as tf:
    tf.extractall(stage,filter='data')
 prefix=stage/'var/jb' if scheme=='rootless' else stage
 app=prefix/'Applications/JiboMonitor.app'
 helper=prefix/'usr/bin/jibo-jmctl'
 subprocess.run(['/usr/bin/codesign','--force','--sign','-','--timestamp=none','--entitlements',str(root/'JiboMonitor/JiboMonitor.entitlements'),str(app)],check=True)
 subprocess.run(['/usr/bin/codesign','--force','--sign','-','--timestamp=none',str(helper)],check=True)
 for p in (app,helper):
  subprocess.run(['/usr/bin/codesign','--verify','--strict','--verbose=2',str(p)],check=True)
 buf=io.BytesIO()
 def owner(ti):
  ti.uid=ti.gid=0;ti.uname=ti.gname='root'
  return ti
 with tarfile.open(fileobj=buf,mode='w:gz',format=tarfile.GNU_FORMAT) as tf:
  for p in sorted(stage.iterdir()):tf.add(p,arcname=p.name,filter=owner)
 out=b'!<arch>\n'
 for name,blob in members:
  if name.startswith('data.tar'):out+=ar_member('data.tar.gz',buf.getvalue())
  else:out+=ar_member(name,blob)
 path.write_bytes(out)
print('Final Apple-signed package:',path,len(out))
