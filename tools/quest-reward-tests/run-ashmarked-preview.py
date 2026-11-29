"""Render captured reward offers in an owned QA client; restore its profile afterwards."""
from pathlib import Path
import hashlib, json, os, re, shutil, subprocess, sys, time, zipfile, zlib
ROOT=Path(__file__).resolve().parents[2]
out=ROOT/'out'/sys.argv[1];out.mkdir(parents=True,exist_ok=False)
source=ROOT/'out/guild-member-review-20261119/native-05/client'
profile=Path(os.environ['APPDATA'])/'Rookhaven Client/Rookhaven-LocalPassives-Probe'
def digest(root):return {str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in root.rglob('*') if p.is_file()}
before=digest(profile)
if profile.exists():shutil.copytree(profile,out/'profile-before')
client=out/'client';client.mkdir()
for name in ['RookhavenClient.exe','data.zip','libEGL.dll','libGLESv2.dll','d3dcompiler_47.dll']:shutil.copy2(source/name,client/name)
offers={}
for path in sorted((ROOT.parent/'Rookhaven/out/ashmarked-tests-20261129').glob('native-*/server-stdout.log')):
 for raw in re.findall(r'^ASH_OFFER (\{.*\})\r?$',path.read_text(errors='replace'),re.M):
  o=json.loads(raw)
  if o['action']=='offer' and 'title' in o:offers[o['title']]=o
assert len(offers)==5,'Wait for five actual server offers'
with zipfile.ZipFile(client/'data.zip') as z:entries={n:z.read(n) for n in z.namelist()}
if 'startup_original.luac' not in entries:entries['startup_original.luac']=entries['init.luac']
entries['init.luac']=b"function T() dofile('/ashmarked-preview.lua') end\nreturn dofile('/startup_original.lua')\n"
entries['test.lua']=b'T()\n'
entries['ashmarked-preview.lua']=Path(__file__).with_name('ashmarked-preview.lua').read_bytes().replace(b'__OFFERS__',json.dumps(list(offers.values())).encode())
entries['ashmarked-offers.json']=json.dumps(list(offers.values())).encode()
for p in (ROOT/'modules/game_questreward').iterdir():
 if p.is_file():
  name=p.relative_to(ROOT).as_posix()
  if p.suffix=='.lua':entries.pop(name[:-4]+'.luac',None)
  entries[name]=p.read_bytes()
for name in ['data/things/860/Tibia.dat','data/things/860/Tibia.spr']:entries[name]=(ROOT/name).read_bytes()
overlay=out/'overlay';overlay.mkdir();mapping={}
for name,content in entries.items():
 if content.startswith(b'ENC3'):continue
 target=overlay/name;target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(content);mapping[name]=target
seed=re.search(r'set\(RUNTIME_DATA_ZIP_PASSWORD\s+"([^"]+)"',(ROOT/'CMakeLists.txt').read_text())[1]
seed_file=out/'seed.u32';seed_file.write_text(str(zlib.adler32(seed.encode())&0xffffffff))
subprocess.run([sys.executable,str(ROOT/'out/account-management-20261116/qa-encoder.py'),str(overlay),str(seed_file)],check=True,capture_output=True)
for name,path in mapping.items():entries[name]=path.read_bytes()
with zipfile.ZipFile(client/'data.zip','w',zipfile.ZIP_DEFLATED) as z:
 for name,data in entries.items():z.writestr(name,data)
app=None
try:
 startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
 with (out/'client.log').open('wb') as log:
  app=subprocess.Popen([str(client/'RookhavenClient.exe'),'--local-passives','--test'],cwd=client,stdout=log,stderr=log,creationflags=subprocess.CREATE_NO_WINDOW,startupinfo=startup)
  assert app.wait(timeout=75)==0,'QA client failed'
 assert 'ASHMARKED_UI_NATIVE_OK' in (out/'client.log').read_text(errors='replace'),'Missing native completion'
 for p in profile.glob('ashmarked-choice-*.png'):shutil.copy2(p,out/p.name)
 assert len(list(out.glob('ashmarked-choice-*.png')))==5
 print('Native UI: five category cards, both icons, single selection, 800x640.')
finally:
 if app and app.poll() is None:app.terminate();app.wait(timeout=10)
 # Only the owned probe profile is restored; no ordinary client profile is touched.
 assert profile.resolve().name=='Rookhaven-LocalPassives-Probe'
 for p in profile.rglob('*'):
  if p.is_file() and str(p.relative_to(profile)) not in before:p.unlink()
 if (out/'profile-before').exists():
  for p in (out/'profile-before').rglob('*'):
   if p.is_file():dest=profile/p.relative_to(out/'profile-before');dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,dest)
 assert digest(profile)==before,'Profile changed'
