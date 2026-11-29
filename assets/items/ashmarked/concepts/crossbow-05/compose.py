from pathlib import Path
import hashlib, json, shutil, urllib.request
from PIL import Image, ImageDraw, ImageFont
OUT=Path(__file__).resolve().parent
ROOT=OUT.parent
urllib.request.urlretrieve('https://api.pixellab.ai/mcp/pixel-tools/e9f150e6-6018-4359-bc05-a9bbbec32633/image.png',OUT/'crossbow.png')
im=Image.open(OUT/'crossbow.png').convert('RGBA')
old=Image.open(ROOT/'proposal-01/crossbow.png').convert('RGBA')
assert im.size==(32,32) and set(im.getchannel('A').get_flattened_data())=={0,255}
assert im.getchannel('A').tobytes()==old.getchannel('A').tobytes()
assert sum(a!=b for a,b in zip(im.get_flattened_data(),old.get_flattened_data()))==25
for a,b in zip(old.get_flattened_data(),im.get_flattened_data()):
    if a[3] and a[0]>180 and a[1]<140 and a[0]>a[2]*2: assert a==b
board=Image.new('RGB',(540,350),'#202426'); d=ImageDraw.Draw(board)
font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',20)
small=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',13)
d.text((22,15),'ASHMARKED CROSSBOW',font=font,fill='#e5c197')
d.text((22,44),'Original with minimal polish | Native 32 x 32',font=small,fill='#b8bfc2')
for i,(icon,title) in enumerate([(old,'Before'),(im,'Before - polished')]):
    x=15+i*260
    d.rounded_rectangle((x,75,x+245,333),radius=5,fill='#292e31',outline='#b5844d' if i else '#292e31')
    d.text((x+15,87),title,font=font,fill='#ebebe5')
    big=icon.resize((160,160),Image.Resampling.NEAREST); board.paste(big,(x+42,120),big)
    board.paste(icon,(x+106,292),icon)
board.save(ROOT/'ashmarked-crossbow-polish-05.png')
manifest_path=ROOT.parent/'manifest.json'
rows=json.loads(manifest_path.read_text())
for row in rows:
    if row['slug']!='crossbow': assert hashlib.sha256(Path(row['file']).read_bytes()).hexdigest()==row['sha256']
shutil.copy2(OUT/'crossbow.png',ROOT.parent/'crossbow/sprite.png')
for row in rows:
    if row['slug']=='crossbow':
        row.update(source='crossbow-05/crossbow.png',sha256=hashlib.sha256((OUT/'crossbow.png').read_bytes()).hexdigest(),status='original Before with minimal polish 05; awaiting approval; no game integration')
manifest_path.write_text(json.dumps(rows,indent=2))
print('PASS: native 32x32, binary alpha, original silhouette and ember pixels unchanged; 25 subtle pixels revised; other nine sprites unchanged.')
