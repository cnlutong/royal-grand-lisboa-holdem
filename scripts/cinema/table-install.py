"""Install reviewed table-only clips without modifying any gallery movie or pool."""
from pathlib import Path
import json,shutil,sys
root=Path(__file__).resolve().parents[2]
assets=root/'client-godot/assets'
production=root/'docs/characters/cinema-v1/production'
manifest=assets/'voices/table-clips.json'
cast=json.loads((assets/'voices/cast.json').read_text())
records=json.loads(manifest.read_text()) if manifest.exists() else {}
requested=set(sys.argv[1:])
files={}
for c in cast.values():
    actor=c['slug']
    for id in c['movies']:
        path=production/actor/'table-v2'/id
        if not (path/'recipe.json').exists():continue
        files[actor+'_'+id]=(actor,id,path)
assert len(files)==424
if requested-set(files):raise ValueError(requested-set(files))
for key in sorted(requested):
    actor,id,path=files[key]
    spec=json.loads((path/'review.json').read_text())
    assert (path/'review.jpg').exists()
    filename=Path('cast')/actor/'table'/(id+'.ogv')
    target=assets/filename
    target.parent.mkdir(exist_ok=True)
    shutil.copyfile(path/'take.ogv',target.with_suffix('.part'))
    target.with_suffix('.part').replace(target)
    entry={'path':'res://assets/'+filename.as_posix(),'seconds':spec['seconds']}
    records.setdefault(actor,{})[id]=entry
    if id=='C03':
        assert entry['seconds']==3
        records[actor]['T11']=entry
if requested:
    temp=manifest.with_suffix('.tmp')
    temp.write_text(json.dumps(records,indent=2,sort_keys=True)+'\n')
    temp.replace(manifest)
for c in cast.values():
    actor=c['slug']
    clips=records.get(actor,{})
    done=len(clips)+(actor=='zheng-haonan')
    print(actor,done,'/',len(c['movies'])-6)
ready=[k for k,(a,i,p) in files.items() if (p/'review.json').exists() and i not in records.get(a,{})]
print('Generated',sum((p/'master.mp4').exists() for a,i,p in files.values()),'of',len(files),'installed slots',1+sum(map(len,records.values())),'of 432')
print('Pending review',len(ready),*ready)
