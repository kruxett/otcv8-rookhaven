"""Archive proposal 01 and compose review 02 from native PixelLab exports."""
from pathlib import Path
import hashlib, json, shutil
from PIL import Image, ImageDraw, ImageFont
ROOT=Path(__file__).resolve().parent
OUT=ROOT/'polish-02'
selection=json.loads((ROOT/'selection.json').read_text())
baseline=ROOT/'proposal-01'
baseline.mkdir(exist_ok=True)
for row in selection:
    dest=baseline/(row['slug']+'.png')
    if not dest.exists(): shutil.copy2(ROOT/row['source'],dest)
if not (baseline/'manifest.json').exists(): shutil.copy2(ROOT.parent/'manifest.json',baseline/'manifest.json')
title=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',26)
label=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',16)
small=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',13)
board=Image.new('RGB',(1120,586),'#202426'); d=ImageDraw.Draw(board)
d.text((24,16),'ASHMARKED',font=title,fill='#e5c197')
d.text((24,51),'Visual proposal 02 | Native 32 x 32 sprites | Not implemented in the game',font=small,fill='#b8bfc2')
manifest=[]; checks=[]
for i,row in enumerate(selection):
    slug=row['slug']; source=OUT/(slug+'.png')
    im=Image.open(source).convert('RGBA'); old=Image.open(baseline/(slug+'.png')).convert('RGBA')
    assert im.size==(32,32)
    assert set(im.getchannel('A').get_flattened_data())<={0,255}
    if slug!='crossbow': assert im.getchannel('A').tobytes()==old.getchannel('A').tobytes()
    changed=sum(a!=b for a,b in zip(im.get_flattened_data(),old.get_flattened_data()))
    if slug=='bow': assert changed==20
    destination=ROOT.parent/slug/'sprite.png'; shutil.copy2(source,destination)
    x=20+(i%5)*220; y=88+(i//5)*244
    d.rounded_rectangle((x,y,x+208,y+230),radius=5,fill='#292e31')
    d.text((x+12,y+10),row['name'],font=label,fill='#ebebe5')
    d.text((x+12,y+32),row['role'],font=small,fill='#bac3c8')
    board.paste(im.resize((128,128),Image.Resampling.NEAREST),(x+40,y+54),im.resize((128,128),Image.Resampling.NEAREST))
    board.paste(im,(x+130,y+190),im)
    d.text((x+12,y+199),'4x above',font=small,fill='#929da3'); d.text((x+168,y+199),'1x',font=small,fill='#929da3')
    manifest.append({**row,'source':'polish-02/'+slug+'.png','file':str(destination),'size':[32,32],'sha256':hashlib.sha256(destination.read_bytes()).hexdigest(),'status':'visual proposal 02, awaiting user approval; no game integration'})
    checks.append({'slug':slug,'changedPixels':changed,'bbox':im.getbbox(),'binaryAlpha':True,'sameSilhouette':im.getchannel('A').tobytes()==old.getchannel('A').tobytes()})
board.save(ROOT/'ashmarked-review-02.png')
comparison=Image.new('RGB',(920,350),'#202426'); d=ImageDraw.Draw(comparison)
d.text((24,15),'RANGED WEAPONS - BEFORE / AFTER',font=title,fill='#e5c197')
for i,(slug,phase) in enumerate([('bow','Before'),('bow','After'),('crossbow','Before'),('crossbow','After')]):
    x=20+i*225; y=65
    im=Image.open((baseline if phase=='Before' else OUT)/(slug+'.png')).convert('RGBA')
    d.rounded_rectangle((x,y,x+210,y+265),radius=5,fill='#292e31')
    d.text((x+12,y+12),slug.title()+' - '+phase,font=label,fill='#ebebe5')
    big=im.resize((160,160),Image.Resampling.NEAREST); comparison.paste(big,(x+25,y+47),big)
    comparison.paste(im,(x+90,y+222),im)
comparison.save(ROOT/'ashmarked-ranged-before-after-02.png')
(ROOT.parent/'manifest.json').write_text(json.dumps(manifest,indent=2))
(OUT/'validation.json').write_text(json.dumps(checks,indent=2))
print(json.dumps(checks,indent=2))
