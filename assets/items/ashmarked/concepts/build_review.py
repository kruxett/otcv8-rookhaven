"""Download original PixelLab candidates and compose review sheets without altering source pixels."""
from pathlib import Path
import hashlib
import json
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else Path(__file__).resolve().parent
SOURCE = ROOT / 'source-frames'
SOURCE.mkdir(exist_ok=True)
BASE = 'https://backblaze.pixellab.ai/file/pixellab-characters/objects/9d4453a2-4f80-49cc-9967-19fb06cfe328/4bc5d674-ebc2-4936-8e68-e0b0dc96825f/rotations/frame_{}.png'
if (ROOT / 'pack.json').exists():
    BASE = json.loads((ROOT / 'pack.json').read_text(encoding='utf-8'))['frameUrlTemplate']

def fetch(index):
    path = SOURCE / f'frame_{index:02}.png'
    if not path.exists():
        # PixelLab's own lossless join export; CDN direct downloads return 403.
        # Split exact cells: no sprite resizing, recoloring or retouching.
        start = 0 if index < 32 else 32
        with Image.open(ROOT / f'sheet-{start:02}.png') as sheet:
            cell = index-start
            x, y = (cell%8)*32, (cell//8)*32
            sheet.crop((x,y,x+32,y+32)).save(path)
    with Image.open(path) as image:
        image.load()
        assert image.size == (32, 32), (index, image.size)
        rgba = image.convert('RGBA')
        alpha = sorted(set(rgba.getchannel('A').get_flattened_data()))
        return {'index': index, 'file': str(path), 'url': BASE.format(index),
                'size': list(image.size), 'alphaValues': alpha,
                'bbox': rgba.getbbox(), 'sha256': hashlib.sha256(path.read_bytes()).hexdigest()}

rows = [fetch(index) for index in range(64)]
(ROOT / 'source-manifest.json').write_text(json.dumps(rows, indent=2), encoding='utf-8')
font = ImageFont.truetype('C:/Windows/Fonts/arial.ttf', 16)
sheet = Image.new('RGB', (8*150, 8*168), '#202426')
draw = ImageDraw.Draw(sheet)
for row in rows:
    i = row['index']; x = (i%8)*150; y = (i//8)*168
    draw.text((x+8, y+4), f'{i:02}', font=font, fill='#d1d7dc')
    with Image.open(row['file']) as im:
        preview = im.convert('RGBA').resize((128,128), Image.Resampling.NEAREST)
        sheet.paste(preview, (x+10,y+28), preview)
sheet.save(ROOT / 'all-candidates-4x.png')
print(json.dumps({'frames':len(rows), 'size':'32x32',
    'nonBinaryAlpha':[r['index'] for r in rows if any(a not in (0,255) for a in r['alphaValues'])],
    'touchesEdge':[r['index'] for r in rows if r['bbox'] and (r['bbox'][0]==0 or r['bbox'][1]==0 or r['bbox'][2]==32 or r['bbox'][3]==32)],
    'sheet':str(ROOT/'all-candidates-4x.png')}))
