"""Stage approved sprites in isolated data for RME visual review only."""
from pathlib import Path
import json, shutil, importlib.util, sys, types, contextlib, io, hashlib
import xml.etree.ElementTree as ET
CLIENT=Path(__file__).resolve().parents[4]
WORK=CLIENT/'out/ashmarked-editor-20261129-v2'
if WORK.exists(): raise RuntimeError('Preview directory already exists; inspect before rerunning')
def module(name,path):
    spec=importlib.util.spec_from_file_location(name,path); m=importlib.util.module_from_spec(spec); sys.modules[name]=m; spec.loader.exec_module(m); return m
a=module('preview_assets',CLIENT/'tools/item_assets.py')
stage=module('preview_stage',Path('C:/Users/marcu/.codex/skills/rookhaven-items/scripts/stage_item.py'))
c=WORK/'client'; s=WORK/'server'
for src,dest in [(CLIENT/'tools/item_assets.py',c/'tools/item_assets.py'),(CLIENT/'data/things/860/Tibia.dat',c/'data/things/860/Tibia.dat'),(CLIENT/'data/things/860/Tibia.spr',c/'data/things/860/Tibia.spr'),(CLIENT.parent/'Rookhaven/data/items/items.otb',s/'data/items/items.otb'),(CLIENT.parent/'Rookhaven/data/items/items.xml',s/'data/items/items.xml')]:
    dest.parent.mkdir(parents=True,exist_ok=True); shutil.copy2(src,dest)
nodes=a.item_nodes(a.parse_otb((s/'data/items/items.otb').read_bytes()))
occupied=set(nodes)
for n in ET.parse(s/'data/items/items.xml').getroot():
    first=int(n.get('id',n.get('fromid','0'))); occupied.update(range(first,int(n.get('toid',first))+1))
prototypes={'sword':2376,'greatsword':2377,'mace':2398,'maul':2452,'axe':2386,'greataxe':2415,'bow':2456,'crossbow':2455,'wand':2190,'rod':2182}
approved=json.loads((CLIENT/'assets/items/ashmarked/approved-2026-11-29.json').read_text())['items']
rows=[]; sid=12860
for row in approved:
    while sid in occupied: sid+=1
    image=Path(row['file']); assert hashlib.sha256(image.read_bytes()).hexdigest()==row['sha256']
    slug=row['slug']; proto=prototypes[slug]
    # Existing casters animate; this static editor-only preview uses a static
    # movable weapon DAT record. Real caster flags belong to later integration.
    dat_proto=2376 if slug in ('wand','rod') else proto
    definition={'server_id':sid,'prototype_dat_server_id':dat_proto,'prototype_otb_server_id':proto,'article':'an','name':'Ashmarked '+row['name'],'attributes':{'description':'Editor-only visual preview; gameplay definition pending.'}}
    dp=WORK/(slug+'.json'); dp.write_text(json.dumps(definition,indent=2))
    out=c/'out'/slug
    with contextlib.redirect_stdout(io.StringIO()):
        stage.stage(types.SimpleNamespace(client=c,server=s,output=out,definition=dp,image=image,mode='add'))
    result=json.loads((out/'manifest.json').read_text())
    for rel in result['files']:
        target=(c if rel.startswith('client/') else s)/rel.split('/',1)[1]
        shutil.copy2(out/rel,target)
    rows.append({'slug':slug,'server_id':sid,'client_id':result['client_id'],'sprite_id':result['sprite_id'],'sha256':row['sha256']})
    print(slug,sid,flush=True); occupied.add(sid); sid+=1
(WORK/'preview-items.json').write_text(json.dumps({'status':'Editor-only preview; IDs provisional until final integration; no gameplay stats committed','items':rows},indent=2))
print('Staged all ten approved sprites with per-item preservation checks.',flush=True)
