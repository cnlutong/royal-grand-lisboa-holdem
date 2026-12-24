"""Publish one offline audition room for all final Mandarin takes."""
import csv,hashlib,json,re,wave,statistics,math,array
from pathlib import Path
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
def read(p):return json.loads(p.read_text())
actors=read(base/'voice-design.json')['characters']
bank={};checks={};rows=[];seen=set()
for a,c in actors.items():
 d=base/'production'/a
 items=bank[a]=[]
 for sub,script in [('voice-mimo-full','dialogue.json'),('voice-encore','encore.json')]:
  folder=d/sub
  if not (folder/'manifest.json').exists():continue
  desc={x['id']:x for x in read(d/script)}
  for item in read(folder/'manifest.json'):
   k=item['id'];spec=desc[k]
   assert spec['text']==item['text']
   src=folder/item['file'];item['file']=str(src.relative_to(base))
   digest=hashlib.sha256(src.read_bytes()).digest()
   assert digest not in seen,(a,k)
   seen.add(digest)
   with wave.open(str(src),'rb') as f:
    assert f.getframerate()==24000 and f.getsampwidth()==2 and f.getnchannels()==1
    assert abs(f.getnframes()/24000-item['seconds'])<.002
    pcm=array.array('h',f.readframes(f.getnframes()))
    peak=max(map(abs,pcm))
    assert 320<peak<32767
    checks[a+'_'+k]=dict(peak=peak,db=round(10*math.log10(sum(v*v for v in pcm)/len(pcm)/32768**2),1),seconds=item['seconds'])
   item.update(direction=spec['style'],new=sub=='voice-encore')
   items.append(item)
   rows.append([a,c['name'],k,item['event'],item['tier'],item['text'],item['seconds'],item['file'],spec['style']])
 assert len(set(re.sub(r'\W','',l['text']) for l in items[60:]))==len(items)-60
 daily=[x['seconds'] for x in items if x['tier']=='日常' and x['new']]
 if daily:print(a,len(items),round(statistics.mean(daily),3),max(daily))
names={a:c['name'] for a,c in actors.items()}
for name,obj in [('encore-bank',bank),('encore-check',checks)]:
 (base/(name+'.json')).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
with (base/'encore.csv').open('w',encoding='utf-8-sig',newline='') as h:
 w=csv.writer(h);w.writerow(['角色代号','姓名','编号','事件','分级','台词','秒数','音频','表演']);w.writerows(rows)
template=Path(__file__).with_name('encore.html').read_text()
(base/'encore.html').write_text(template.replace('/*BANK*/',json.dumps(bank,ensure_ascii=False)).replace('/*NAMES*/',json.dumps(names,ensure_ascii=False)))
assert len(rows)==600
