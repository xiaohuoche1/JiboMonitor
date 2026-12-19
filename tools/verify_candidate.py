#!/usr/bin/env python3
"""Fail-closed release checks; optional Apple verification on macOS."""
import hashlib,io,json,plistlib,struct,subprocess,sys,tarfile,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
SIZES={'AppIcon1024.png':1024,'AppIcon512.png':512,'AppIcon60@3x.png':180,'AppIcon60@2x.png':120,'AppIcon40@2x.png':80,'AppIcon29@3x.png':87,'AppIcon29@2x.png':58}
def sha(b):return hashlib.sha256(b).hexdigest()
def icons():
 manifest=json.loads((ROOT/'icon/PNG_SHA256.json').read_text())
 assert set(manifest)==set(SIZES)
 for name,size in SIZES.items():
  b=(ROOT/'JiboMonitor'/name).read_bytes()
  assert b[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack('>II',b[16:24])==(size,size),name
  assert sha(b)==manifest[name],name
 print('PASS: seven pre-rendered SVG icon sizes and hashes')
def slices(b):
 magic=struct.unpack_from('>I',b)[0]
 assert magic in (0xcafebabe,0xcafebabf),'not universal Mach-O'
 n=struct.unpack_from('>I',b,4)[0]; out=[]
 for i in range(n):
  at=8+i*(20 if magic==0xcafebabe else 32)
  cpu,sub=struct.unpack_from('>II',b,at)
  off,size=struct.unpack_from('>II' if magic==0xcafebabe else '>QQ',b,at+8)
  assert off+size<=len(b)
  assert struct.unpack_from('<I',b,off)[0]==0xfeedfacf
  assert struct.unpack_from('<II',b,off+4)==(cpu,sub)
  out.append((cpu,sub))
 assert (0x100000c,0) in out,out
 assert any(cpu==0x100000c and sub&0xff==2 and sub&0x80000000 for cpu,sub in out),('missing arm64e ABI-v2',out)
 return out
def verify(path,scheme):
 sys.path.insert(0,str(ROOT/'tools'))
 from verify_deb import read_ar,open_tar
 members=dict(read_ar(path)[0])
 ct=open_tar(next(v for k,v in members.items() if k.startswith('control.tar')))
 controls={m.name.lstrip('./'):m for m in ct.getmembers()}
 text=ct.extractfile(controls['control']).read().decode()
 fields=dict(l.split(':',1) for l in text.splitlines() if ':' in l and not l.startswith(' '))
 arch='iphoneos-arm64' if scheme=='rootless' else 'iphoneos-arm64e'
 assert fields['Architecture'].strip()==arch
 assert fields['Version'].strip()=='1.0.3'
 assert controls['postinst'].mode==0o755
 script=ct.extractfile(controls['postinst']).read()
 assert b'chmod 4755' in script and b'.jibo-monitor-setuid' not in script
 dt=open_tar(next(v for k,v in members.items() if k.startswith('data.tar')))
 data={m.name.lstrip('./'):m for m in dt.getmembers()}
 prefix='var/jb/' if scheme=='rootless' else ''
 app=prefix+'Applications/JiboMonitor.app/'
 helper=prefix+'usr/bin/jibo-jmctl'
 def read(n):return dt.extractfile(data[n]).read()
 info=plistlib.loads(read(app+'Info.plist'))
 assert info['CFBundleShortVersionString']=='1.0.3'
 for name in SIZES:
  assert sha(read(app+name))==sha((ROOT/'JiboMonitor'/name).read_bytes()),name
 assert (data[helper].mode&0o111)!=0
 assert not any(k.startswith('var/jb/') for k in data) if scheme=='roothide' else True
 binaries={n:read(n) for n in [app+'JiboMonitor',helper]}
 result={'scheme':scheme,'architecture':arch,'bytes':Path(path).stat().st_size,'sha256':sha(Path(path).read_bytes()),'binaries':{n:slices(b) for n,b in binaries.items()},'postinst_mode':'0755','icons':'7/7 exact hashes','device_tested':False}
 if sys.platform=='darwin':
  with tempfile.TemporaryDirectory() as td:
   for i,(n,b) in enumerate(binaries.items()):
    p=Path(td)/str(i);p.write_bytes(b)
    subprocess.run(['/usr/bin/codesign','--verify','--strict','--verbose=2',str(p)],check=True)
  result['apple_codesign_strict']=True
 print(json.dumps(result,indent=2))
 Path(path).with_suffix('.verification.json').write_text(json.dumps(result,indent=2)+'\n')
if __name__=='__main__':
 icons()
 if len(sys.argv)>1:verify(sys.argv[1],sys.argv[2])
