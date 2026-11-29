"""Compose a labeled approval board; never alter a sprite's native pixels."""
from pathlib import Path
import hashlib
import json
import shutil
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
selection = json.loads((ROOT / 'selection.json').read_text(encoding='utf-8'))
board = Image.new('RGB', (1120, 586), '#202426')
draw = ImageDraw.Draw(board)
title = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', 26)
label = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', 16)
small = ImageFont.truetype('C:/Windows/Fonts/arial.ttf', 13)
draw.text((24,16), 'ASHMARKED', fill='#e5c197', font=title)
draw.text((24,51), 'Visual proposal 01 | Native 32 x 32 sprites | Not implemented in the game', fill='#b8bfc2', font=small)
manifest=[]
for i,row in enumerate(selection):
    source = ROOT / row['source']
    with Image.open(source) as im:
        sprite=im.convert('RGBA')
    assert sprite.size==(32,32)
    assert set(sprite.getchannel('A').get_flattened_data()) <= {0,255}
    destination=ROOT.parent/row['slug']/'sprite.png'
    destination.parent.mkdir(exist_ok=True)
    shutil.copy2(source,destination)
    x=20+(i%5)*220; y=88+(i//5)*244
    draw.rounded_rectangle((x,y,x+208,y+230),radius=5,fill='#292e31')
    draw.text((x+12,y+10),row['name'],font=label,fill='#ebebe5')
    draw.text((x+12,y+32),row['role'],font=small,fill='#bac3c8')
    preview=sprite.resize((128,128),Image.Resampling.NEAREST)
    board.paste(preview,(x+40,y+54),preview)
    draw.text((x+12,y+199),'4x above',font=small,fill='#929da3')
    board.paste(sprite,(x+130,y+190),sprite)
    draw.text((x+168,y+199),'1x',font=small,fill='#929da3')
    manifest.append({**row,'file':str(destination),'size':[32,32],
        'sha256':hashlib.sha256(destination.read_bytes()).hexdigest(),
        'status':'visual proposal, awaiting user approval; no game integration'})
board.save(ROOT / 'ashmarked-review-01.png')
(ROOT.parent/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print(json.dumps({'count':len(manifest),'board':str(ROOT/'ashmarked-review-01.png')}))
