"""Publish original and supplemental takes together, without changing base asset IDs."""
from pathlib import Path
import hashlib,json,csv,subprocess as sp,shutil,tempfile,os
root=Path(__file__).resolve().parents[2]
base=root/'docs/characters/cinema-v1'
def read(p):return json.loads(p.read_text())
actors=read(base/'voice-design.json')['characters']
rows={r[0]:r for r in list(csv.reader((base/'assets.csv').open(encoding='utf-8-sig')))[1:]}
targets=dict(C03=6,C06=5,C09=5,T05=4,T06=4,C05=4,C08=4,T04=3,T08=3,T10=3,D04=5,P01=2)
events=list(targets)
voices={};movies={};pool={};extra=[];runtime=[]
def rel(p):return str(p.relative_to(base))
for a,c in actors.items():
 d=base/'production'/a
 voices[a]={}
 for line in read(d/'dialogue.json')+(read(d/'encore.json') if (d/'voice-encore/manifest.json').exists() else []):
  if line['tier']=='日常':
   assert (d/('voice-encore' if int(line['id'][1:])>60 else 'voice-mimo-full')/(line['id']+'.wav')).is_file()
   voices[a].setdefault(line['event'],[]).append(line['id'])
 movies[a]={};pool[a]={}
 for e in events:
  r=rows[a+'_'+e]
  group=movies[a][e]=[dict(id=e,path=r[8],name=r[4],label='原版 B2' if a=='zheng-haonan' and e=='C03' else '原版')]
  for f in sorted((d/'variants').glob(e+'*')):
   k=f.name
   if k[0]=='P':
    p=f/(k+'.png')
    if not p.exists():continue
    data=p.read_bytes()
    size=str(int.from_bytes(data[16:20],'big'))+' × '+str(int.from_bytes(data[20:24],'big'))
    item=dict(id=k,label='竖幅主视觉',path=rel(p),info=size)
   else:
    if not (f/'edit.json').exists():continue
    rec=read(f/'recipe.json');edit=read(f/'edit.json')
    p=f/edit['preview']
    ogv=f/(k+'.ogv');runtime.append(ogv)
    item=dict(id=k,label='轮换 '+k[-1],path=rel(p),ogv=rel(ogv),poster=rel(f/'poster.jpg'),info=f"{edit['frames']/30:.2f} 秒　"+(rec['text'] or '无对白'),voice=rec['voice'],frames=edit['frames'],music=rec['music'],delay=edit['voice_ms'],tempo=edit['voice_tempo'],loop=rec['loop'])
   item['prompt']=rel(f/'prompt.txt')
   group.append(item)
   extra.append([a,c['name'],e,r[4],k,rel(p),item.get('ogv',''),item['info'],item['prompt']])
  pool[a][e]=[m['id'] for m in group]
def write(name,obj):(base/name).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
write('rotation.json',movies)
write('rotation-pools.json',dict(visual=pool,daily=voices))
with (base/'variants.csv').open('w',encoding='utf-8-sig',newline='') as h:
 w=csv.writer(h);w.writerow(['角色代号','角色','基础事件','名称','版本','预览','运行版','规格或台词','分镜']);w.writerows(extra)
print('extra',len(extra),'OGV',len(runtime))
template=(Path(__file__).parent/'rotation.html').read_text()
(base/'rotation.html').write_text(template.replace('/*MOVIES*/',json.dumps(movies,ensure_ascii=False)).replace('/*NAMES*/',json.dumps({a:c['name'] for a,c in actors.items()},ensure_ascii=False)))
if len(extra)!=180 or len(runtime)!=175:raise SystemExit('Incomplete batch')
digests=set()
for a,g in movies.items():
 for e,items in g.items():
  assert len(items)==targets[e]
  for m in items:
   for key in ['path','prompt','ogv','poster']:
    if key in m:assert (base/m[key]).is_file()
   if 'prompt' in m:
    src=(base/m['ogv']).with_name('master.mp4') if 'ogv' in m else base/m['path']
    digest=hashlib.sha256(src.read_bytes()).digest()
    assert digest not in digests
    digests.add(digest)
   if 'ogv' not in m:continue
   v=base/m['path']
   sp.run(['ffmpeg','-nostdin','-v','error','-xerror','-i',v,'-f','null','-'],check=True)
   streams=json.loads(sp.check_output(['ffprobe','-v','error','-show_entries','stream=codec_type,duration,nb_frames,width,height','-of','json',v]))['streams']
   assert int(streams[0]['nb_frames'])==m['frames']
   if e=='C03':assert m['frames']<=60
   if e[0]=='C':assert streams[1]['codec_type']=='audio' and abs(float(streams[1]['duration'])-m['frames']/30)<.04
   sp.run(['ffmpeg','-nostdin','-v','error','-xerror','-i',base/m['ogv'],'-f','null','-'],check=True)
godot=os.getenv('GODOT',shutil.which('godot') or str(Path.home()/'Desktop/Godot.app/Contents/MacOS/Godot'))
with tempfile.TemporaryDirectory() as tmp:
 t=Path(tmp)
 (t/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Rotation test"\n')
 for f in (Path(__file__).parent/'rotation-test').glob('*.gd'):shutil.copyfile(f,t/f.name)
 for ogv in runtime:shutil.copyfile(ogv,t/(ogv.parents[2].name+'-'+ogv.name))
 shutil.copyfile(base/'rotation-pools.json',t/'pools.json')
 result=sp.check_output([godot,'--headless','--path',tmp,'--script','test.gd'],timeout=120,text=True)
 print(result)
 metrics=json.loads(result.strip().splitlines()[-1])
 assert metrics['draws']==7200 and metrics['eligible']==metrics['films']+metrics['fallbacks'] and metrics['ogv']==175
 write('rotation-test.json',metrics)
