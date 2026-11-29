"""Verify approved artwork and preservation against the retained import backup."""
import sys, json, hashlib, struct
from pathlib import Path
from PIL import Image
ROOT=Path(__file__).resolve().parents[3]
SERVER=ROOT.parent/'Rookhaven'
sys.path.insert(0,str(ROOT/'tools'))
import item_assets as a
WORK=ROOT/'out/ashmarked-integration-20261129'
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
old=(WORK/'originals/client/data/things/860/Tibia.dat').read_bytes()
new=(ROOT/'data/things/860/Tibia.dat').read_bytes()
before={(t.category,t.client_id):old[t.start:t.end] for t in a.parse_dat(old)[0]}
after={(t.category,t.client_id):new[t.start:t.end] for t in a.parse_dat(new)[0]}
assert all(after[k]==v for k,v in before.items())
assert len(after)-len(before)==10
oldotb=a.item_nodes(a.parse_otb((WORK/'originals/server/data/items/items.otb').read_bytes()))
newotb=a.item_nodes(a.parse_otb((SERVER/'data/items/items.otb').read_bytes()))
assert all(a.write_node(newotb[k])==a.write_node(v) for k,v in oldotb.items())
assert set(newotb)-set(oldotb)==set(range(12868,12878))
old=(WORK/'originals/client/data/things/860/Tibia.spr').read_bytes()
new=(ROOT/'data/things/860/Tibia.spr').read_bytes()
count=a.u16(old,4)
assert a.u16(new,4)==count+10
# Compare the original compressed payloads; only the pointer table shifts.
for i in range(1,count+1):
    x=a.u32(old,6+(i-1)*4); y=a.u32(new,6+(i-1)*4)
    if not x: assert not y; continue
    size=5+a.u16(old,x+3)
    assert old[x:x+size]==new[y:y+size]
approved=json.loads((ROOT/'assets/items/ashmarked/approved-2026-11-29.json').read_text())['items']
for i,row in enumerate(approved):
    png=ROOT/'assets/items/ashmarked'/row['slug']/'sprite.png'
    assert sha(png)==row['sha256']
    # Invisible RGB is not stored in SPR; compare opacity and visible colours.
    actual=list(a.sprite_image(new,46263+i).convert('RGBA').getdata())
    expected=list(Image.open(png).convert('RGBA').getdata())
    assert all(x[3]==y[3] and (x[3]==0 or x==y) for x,y in zip(actual,expected))
base=SERVER/'out/ashmarked-visual-review-20261129'
assert sha(SERVER/'data/world/rookalmost.otbm')==sha(base/'map/rookalmost.otbm')
for name in ('Untitled-1-spawn.xml','Untitled-1-house.xml'):
    assert sha(SERVER/'data/world'/name)==sha(base/'originals'/name)
paths=[ROOT/'data/things/860'/name for name in ('Tibia.dat','Tibia.spr')]+[SERVER/'data/items'/name for name in ('items.otb','items.xml')]+[SERVER/'data/world/rookalmost.otbm']
report={'status':'PASS','oldDatRecordsPreserved':len(before),'oldOtbItemsPreserved':len(oldotb),'oldSpritesPreserved':count,'approvedNewSprites':10,'finalHashes':{str(p):sha(p) for p in paths}}
(WORK/'final-verification.json').write_text(json.dumps(report,indent=2))
print(json.dumps(report))
