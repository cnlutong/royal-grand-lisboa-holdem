"""Find cut candidates from visible motion in H3 footage. Preserve hand-set cuts.
Run with NumPy before cast-finish.py. Times are stored in seconds, voice delay in ms.
"""
import json,subprocess as sp
from pathlib import Path
import numpy as np
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
def read(p):return json.loads(p.read_text())
def select(src,recipe):
 fps=20
 raw=sp.check_output(['ffmpeg','-v','error','-i',src,'-an','-vf',f'fps={fps},scale=64:64,format=gray','-f','rawvideo','-'])
 x=np.frombuffer(raw,np.uint8).reshape(-1,64,64).astype(float)
 length=recipe['length']
 id=recipe['id']
 if recipe['loop']:
  # Prefer similar head and shoulder positions across the overlap.
  costs=[]
  for start in range(0,min(20,len(x)//6)+1,2):
   for end in range(start+int(length*.78*fps),min(len(x),start+int((length+.65)*fps))+1,2):
    k=max(2,round((end-start)*.3/(length+.3)))
    score=np.abs(x[start:start+k]-x[end-k:end]).mean()+2*(1-(end-start)/len(x))
    costs.append((score,start,end))
  _,i,j=min(costs,default=(0,0,len(x)))
 else:
  # Score the hand area on betting actions and the face on reactions.
  y=x[:,31:63,4:60] if id in ('C02','T03','T05','T06','T07','T08','T09','T10','T12') else x[:,3:53,7:57]
  delta=np.abs(np.diff(y,axis=0)).mean(axis=(1,2))
  delta=np.minimum(delta,np.quantile(delta,.96))
  width=min(len(delta),round(fps*length*(1.9 if length<=1 else 1.53)))
  weights=np.interp(np.linspace(0,1,width),[0,.21,.65,1],[.03,1,1,.04])
  score=np.correlate(delta,weights)*np.linspace(1,.79,len(delta)-width+1)
  i=int(score.argmax());j=i+width
 return [i/fps,round(min(j/fps,float(sp.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',src]))),3),0]
for actor in list(read(base/'voice-design.json')['characters'])[1:]:
 d=base/'production'/actor
 f=d/'cuts.json';cuts=read(f)
 for src in sorted((d/'motion').glob('*/master.mp4')):
  id=src.parent.name
  if id in cuts or (src.parent/'edit.json').exists():continue
  cuts[id]=select(src,read(src.parent/'recipe.json'))
  print(actor,id,cuts[id],flush=True)
 if cuts!=read(f):
  f.write_text(json.dumps(cuts,indent=2)+'\n')
