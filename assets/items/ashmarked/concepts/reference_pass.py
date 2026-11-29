"""Read actual game assets and compose references without modifying them."""
from pathlib import Path
import sys, json, importlib.util
import xml.etree.ElementTree as ET
from PIL import Image, ImageDraw, ImageFont
sys.dont_write_bytecode=True
CLIENT=Path(__file__).resolve().parents[4]
OUT=Path(__file__).resolve().parent/'polish-02'
OUT.mkdir(exist_ok=True)
spec=importlib.util.spec_from_file_location('item_assets',CLIENT/'tools/item_assets.py')
a=importlib.util.module_from_spec(spec); sys.modules[spec.name]=a; spec.loader.exec_module(a)
server=CLIENT.parent/'Rookhaven'
nodes=a.item_nodes(a.parse_otb((server/'data/items/items.otb').read_bytes()))
things={t.client_id:t for t in a.parse_dat((CLIENT/'data/things/860/Tibia.dat').read_bytes())[0] if t.category==0}
spr=(CLIENT/'data/things/860/Tibia.spr').read_bytes()
names={int(n.get('id')):n.get('name') for n in ET.parse(server/'data/items/items.xml').getroot() if n.get('id')}
ids=[2455,2456,7438,5803,12837,12838,12709,12708,12720,12725,12728,12732,2190,2187,2182,2186]
board=Image.new('RGBA',(1000,960),'#202426'); d=ImageDraw.Draw(board)
font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',15)
rows=[]
for i,sid in enumerate(ids):
    cid=a.u16(a.attributes(nodes[sid])[0x11],0); t=things[cid]
    assert t.size==(1,1)
    im=a.sprite_image(spr,t.sprites[0]); im.save(OUT/f'reference-{sid}.png')
    x=(i%4)*250; y=(i//4)*240
    d.text((x+12,y+12),f'{names[sid]} ({sid})',font=font,fill='white')
    board.alpha_composite(im.resize((128,128),Image.Resampling.NEAREST),(x+55,y+42))
    board.alpha_composite(im,(x+105,y+185))
    rows.append({'sid':sid,'cid':cid,'sprite':t.sprites[0],'name':names[sid]})
board.save(OUT/'game-references.png')
(OUT/'game-references.json').write_text(json.dumps(rows,indent=2))
print(OUT/'game-references.png')
