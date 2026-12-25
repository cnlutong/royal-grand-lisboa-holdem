"""Archive only finished takes flagged during review. Never submit or discard receipts."""
import json,sys
from pathlib import Path
root=Path(__file__).resolve().parents[2]
assets=root/'client-godot/assets/voices/table-clips.json'
index=json.loads(assets.read_text())
for name in sys.argv[1:]:
    actor,id=name.split('_')
    assert actor.replace('-','').isalpha() and id.isalnum()
    p=root/'docs/characters/cinema-v1/production'/actor/'table-v2'/id
    receipt=root/'docs/private'/f'888-table-v2-{actor}-{id}.task'
    assert (p/'master.mp4').is_file() and receipt.read_text().strip()
    version=1+len(list(p.glob('archive-*')))
    backup=p/f'archive-{version}'
    backup.mkdir()
    for f in p.iterdir():
        if f.is_file():f.rename(backup/f.name)
    receipt.rename(receipt.with_suffix(f'.task.previous-{version}'))
    clips=index.get(actor,{})
    clips.pop(id,None)
    if id=='C03':clips.pop('T11',None)
    print(name,'archived',version)
assets.write_text(json.dumps(index,indent=2,sort_keys=True)+'\n')
