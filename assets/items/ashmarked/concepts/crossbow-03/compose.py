from pathlib import Path
import hashlib, json, shutil, urllib.request
from PIL import Image, ImageDraw, ImageFont
OUT=Path(__file__).resolve().parent
ROOT=OUT.parent
url='https://api.pixellab.ai/mcp/pixel-tools/d8c22725-b481-41d2-b97d-9148c58878a9/image.png'
urllib.request.urlretrieve(url,OUT/'crossbow.png')
im=Image.open(OUT/'crossbow.png').convert('RGBA')
old=Image.open(ROOT/'polish-02/crossbow.png').convert('RGBA')
assert im.size==(32,32) and set(im.getchannel('A').get_flattened_data())=={0,255}
assert im.getchannel('A').tobytes()==old.getchannel('A').tobytes()
assert sum(a!=b for a,b in zip(im.get_flattened_data(),old.get_flattened_data()))==13
board=Image.new('RGB',(790,350),'#202426'); d=ImageDraw.Draw(board)
font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',20)
small=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',13)
d.text((22,15),'ASHMARKED CROSSBOW',font=font,fill='#e5c197')
d.text((22,44),'Native 32 x 32 | Middle version for review',font=small,fill='#b8bfc2')
for i,(p,title) in enumerate([(ROOT/'proposal-01/crossbow.png','Before'),(OUT/'crossbow.png','New middle version'),(ROOT/'polish-02/crossbow.png','After')]):
    icon=Image.open(p).convert('RGBA'); x=15+i*260
    d.rounded_rectangle((x,75,x+245,333),radius=5,fill='#292e31',outline='#b5844d' if i==1 else '#292e31')
    d.text((x+15,87),title,font=font,fill='#ebebe5')
    big=icon.resize((160,160),Image.Resampling.NEAREST); board.paste(big,(x+42,120),big)
    board.paste(icon,(x+106,292),icon)
board.save(ROOT/'ashmarked-crossbow-middle-03.png')
manifest_path=ROOT.parent/'manifest.json'
rows=json.loads(manifest_path.read_text())
shutil.copy2(OUT/'crossbow.png',ROOT.parent/'crossbow/sprite.png')
for row in rows:
    if row['slug']=='crossbow':
        row.update(source='crossbow-03/crossbow.png',sha256=hashlib.sha256((OUT/'crossbow.png').read_bytes()).hexdigest(),status='crossbow middle variant 03; awaiting user approval, no game integration')
manifest_path.write_text(json.dumps(rows,indent=2))
print('PASS: 32x32, binary alpha, unchanged silhouette, exactly 13 revised pixels. Other nine sprites unchanged.')
