"""Reconcile per-slot receipts, original masters, mattes and Godot bindings. No network."""
from pathlib import Path
import json,sys,subprocess
from collections import Counter
root=Path(__file__).resolve().parents[2]
assets=root/'client-godot/assets'
production=root/'docs/characters/cinema-v1/production'
cast=json.loads((assets/'voices/cast.json').read_text())
manifest=assets/'voices/table-clips.json'
records=json.loads(manifest.read_text()) if manifest.exists() else {}
stats=Counter()
pending=[]
suspect=[]
verify='--verify' in sys.argv
for c in cast.values():
    actor=c['slug']
    status=Counter()
    for id in c['movies']:
        if id[:3] in ('D01','D02','D03','D05','C01','C04'):continue
        status['slots']+=1
        if id=='T11':
            if id in records.get(actor,{}):
                assert records[actor][id]==records[actor]['C03']
                status['live']+=1
            continue
        if actor=='zheng-haonan' and id=='T07':
            assert (assets/'cast'/actor/'table-small.ogv').exists()
            status['live']+=1
            continue
        path=production/actor/'table-v2'/id
        spec=json.loads((path/'recipe.json').read_text())
        assert (actor,id)==(spec['actor'],spec['id'])
        key=actor+'_'+id
        receipt=root/'docs/private'/('888-table-v2-'+actor+'-'+id+'.task')
        status['planned']+=1
        if receipt.exists():
            if not receipt.stat().st_size: print('Check receipt',key)
            status['submitted']+=1
            status['submitted_seconds']+=spec['seconds']
        else:
            status['remaining_seconds']+=spec['seconds']
        if (path/'master.mp4').exists():status['master']+=1
        if (path/'review.json').exists():
            review=json.loads((path/'review.json').read_text())
            status['matte']+=1
            if review['head']>67 or review['height']<60 or review['coverage']<.76 or review['rail']<280:
                suspect.append((key,review))
        if id not in records.get(actor,{}):
            pending.append(key)
            continue
        clip=records[actor][id]
        file=assets.parent/clip['path'].removeprefix('res://')
        assert file.is_file() and (path/'take.ogv').read_bytes()==file.read_bytes(),key
        if verify:
            args=['ffprobe','-v','error','-count_packets','-show_entries','stream=width,height,codec_name,duration,nb_read_packets','-of','json',file]
            video,sound=json.loads(subprocess.check_output(args))['streams']
            assert video['codec_name']=='theora' and video['width']==768 and video['height'] in (384,448),key
            assert sound['codec_name']=='vorbis' and abs(float(sound['duration'])-clip['seconds'])<.02,key
            assert int(video['nb_read_packets'])==round(24*clip['seconds']),key
        status['live']+=1
    stats.update(status)
    print(actor,dict(status))
print('Total',dict(stats),'nominal remaining CNY',round(stats['remaining_seconds']*.055,3))
for item in suspect:print('Check',*item)
if '--pending' in sys.argv:print('Pending',*pending)
