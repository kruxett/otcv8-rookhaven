"""Stage the approved Ashmarked set, then apply only against matching source hashes."""
from pathlib import Path
import contextlib, hashlib, importlib.util, io, json, shutil, struct, sys, types

CLIENT = Path(__file__).resolve().parents[3]
SERVER = CLIENT.parent / 'Rookhaven'
WORK = CLIENT / 'out/ashmarked-integration-20261129'
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec); sys.modules[name] = m; spec.loader.exec_module(m)
    return m

def main():
    if WORK.exists(): raise RuntimeError('Staging exists; inspect instead of overwriting')
    assets = module('ashmarked_assets', CLIENT/'tools/item_assets.py')
    stage = module('ashmarked_stage', Path.home()/'.codex/skills/rookhaven-items/scripts/stage_item.py')
    c, s = WORK/'client', WORK/'server'
    files = {'client/data/things/860/Tibia.dat': CLIENT/'data/things/860/Tibia.dat',
             'client/data/things/860/Tibia.spr': CLIENT/'data/things/860/Tibia.spr',
             'server/data/items/items.otb': SERVER/'data/items/items.otb',
             'server/data/items/items.xml': SERVER/'data/items/items.xml'}
    before = {name: sha(path) for name,path in files.items()}
    for name,path in files.items():
        dest=WORK/name; dest.parent.mkdir(parents=True,exist_ok=True); shutil.copy2(path,dest)
        backup=WORK/'originals'/name; backup.parent.mkdir(parents=True,exist_ok=True); shutil.copy2(path,backup)
    (c/'tools').mkdir(); shutil.copy2(CLIENT/'tools/item_assets.py',c/'tools/item_assets.py')
    prototypes={'sword':2376,'greatsword':2377,'mace':2398,'maul':2452,'axe':2386,'greataxe':2415,'bow':2456,'crossbow':2455,'wand':2190,'rod':2182}
    stats={'sword':(24,16,2900),'greatsword':(27,18,5000),'mace':(25,15,3300),'maul':(28,12,6500),'axe':(26,14,3600),'greataxe':(29,8,6000)}
    approved=json.loads((CLIENT/'assets/items/ashmarked/approved-2026-11-29.json').read_text())['items']
    preview=json.loads((CLIENT/'out/ashmarked-editor-20261129-v2/preview-items.json').read_text())['items']
    rows=[]
    for row, ids in zip(approved,preview):
        slug=row['slug']; assert slug==ids['slug']; image=Path(row['file']); assert sha(image)==row['sha256']
        attr={'description':'Marked by the fires of the trial.'}
        if slug in stats:
            atk,defense,weight=stats[slug]
            attr.update(weight=weight,attack=atk,defense=defense,weaponType={'mace':'club','maul':'club','greatsword':'sword','greataxe':'axe'}.get(slug,slug),elementFire=2)
            if slug in ('greatsword','maul','greataxe'): attr['slotType']='two-handed'
            if slug=='sword': attr['extradef']=1
        elif slug in ('bow','crossbow'):
            attr.update(weight=3100 if slug=='bow' else 4000,attack=1,weaponType='distance',slotType='two-handed',ammoType='arrow' if slug=='bow' else 'bolt',range=6 if slug=='bow' else 5,hitChance=5 if slug=='bow' else 1)
        else:
            attr.update(weight=2300,weaponType='wand',shootType='fire',range=3)
        proto=prototypes[slug]
        definition={'server_id':ids['server_id'],'client_id':ids['client_id'],'prototype_dat_server_id':2376 if slug in ('wand','rod') else proto,'prototype_otb_server_id':proto,'article':'an','name':'Ashmarked '+row['name'],'attributes':attr}
        definition_path=CLIENT/'assets/items/ashmarked'/slug/'definition.json'
        definition_path.write_text(json.dumps(definition,indent=2)+'\n')
        out=c/'out'/slug
        with contextlib.redirect_stdout(io.StringIO()):
            stage.stage(types.SimpleNamespace(client=c,server=s,output=out,definition=definition_path,image=image,mode='add'))
        result=json.loads((out/'manifest.json').read_text())
        for rel in result['files']: shutil.copy2(out/rel,WORK/rel)
        if slug in ('wand','rod'):
            # Keep caster client flags/light; collapse only this new record to one
            # frame. No existing animation or definition is changed.
            dp=c/'data/things/860/Tibia.dat'; dat=dp.read_bytes()
            nodes=assets.item_nodes(assets.parse_otb((s/'data/items/items.otb').read_bytes()))
            things={t.client_id:t for t in assets.parse_dat(dat)[0] if t.category==0}
            p=things[assets.u16(assets.attributes(nodes[proto])[0x11],0)]; target=things[result['client_id']]
            assert p.size==(1,1) and p.layout[:4]==(1,1,1,1)
            record=dat[p.start:p.sprite_start-1]+b'\x01'+struct.pack('<H',result['sprite_id'])
            changed=dat[:target.start]+record+dat[target.end:]
            original={(o.category,o.client_id):dat[o.start:o.end] for o in assets.parse_dat(dat)[0]}
            for t in assets.parse_dat(changed)[0]:
                if t.category==0 and t.client_id==target.client_id: continue
                assert original[(t.category,t.client_id)]==changed[t.start:t.end]
            dp.write_bytes(changed)
        rows.append(ids | {'definition':definition})
        print(slug,ids['server_id'],flush=True)
    assert all(sha(path)==before[name] for name,path in files.items()),'Sources changed during staging'
    manifest={'source_files':before,'files':{name:sha(WORK/name) for name in files},'items':rows}
    (WORK/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    for name,path in files.items(): shutil.copy2(WORK/name,path)
    print('Applied ten approved items; original files retained in staging.')
if __name__=='__main__': main()
