"""Measure existing cinema assets, preserving independent supplemental takes."""
import csv, json,subprocess as sp,collections,hashlib,wave,math,statistics
from pathlib import Path
import numpy as np
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
rows=list(csv.reader((base/'assets.csv').open(encoding='utf-8-sig')))[1:]
assert len(rows)==len(set(r[0] for r in rows))==565
report={}
for actor in json.loads((base/'voice-design.json').read_text())['characters']:
 d=base/'production'/actor
 manifest=json.loads((d/'voice-mimo-full/manifest.json').read_text())
 details={}; hashes=[]; issues=[]
 for r in rows:
  if not r[0].startswith(actor+'_'):continue
  name=r[2];p=base/r[8];assert p.is_file()
  hashes.append(hashlib.sha256(p.read_bytes()).hexdigest())
  a=details[name]={'bytes':p.stat().st_size}
  if p.suffix=='.png':
   b=p.read_bytes()
   a.update(width=int.from_bytes(b[16:20],'big'),height=int.from_bytes(b[20:24],'big'),alpha=b[25] in (4,6))
   if name in ['P02','P04'] and not a['alpha']:issues.append(name+' 无透明通道')
  elif p.suffix=='.mp4':
   s=json.loads(sp.check_output(['ffprobe','-v','error','-select_streams','v','-of','json','-show_entries','stream=duration,width,height,nb_frames',p]))['streams'][0]
   a.update(width=s['width'],height=s['height'],seconds=float(s['duration']),frames=int(s['nb_frames']))
   if name=='C03' and a['seconds']>2.001:issues.append(name+' 超时')
  elif p.suffix=='.wav':
   with wave.open(str(p)) as w:
    a.update(rate=w.getframerate(),seconds=round(w.getnframes()/w.getframerate(),3))
    if w.getsampwidth()==2:
     data=np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(float)
     a.update(peak=round(float(abs(data).max()/32768),4),rms_db=round(10*math.log10(np.mean(data**2)/32768**2+1e-12),2))
     if a['peak']<.01 or a['peak']>=.9999:issues.append(name+' 峰值复查')
 assert len(details)==113
 daily=[x['seconds'] for x in manifest if x['tier']=='日常']
 report[actor]=dict(assets=details,bytes=sum(r['bytes'] for r in details.values()),duplicates=len(hashes)-len(set(hashes)),daily_mean=round(statistics.mean(daily),3),daily_max=max(daily),issues=issues)
 print(actor,report[actor]['duplicates'],issues,[(k,v['width'],v['height'])for k,v in details.items()if k in ('P01','P02','P04','P08')], min(v['rms_db'] for k,v in details.items() if k[0]=='V'),max(v['rms_db'] for k,v in details.items() if k[0]=='V'),flush=True)
(base/'quality.json').write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n')
