"""Decode the final runtime loops. Compare seam luminance change with normal inter-frame changes."""
from pathlib import Path
import numpy as np,json,subprocess as sp
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
rows=[]
for slug in list(json.loads((base/'voice-design.json').read_text())['characters'])[1:]:
 for p in sorted((base/'production'/slug/'motion').glob('*/edit.json')):
  edit=json.loads(p.read_text())
  if not (edit['loop_overlap'] or edit.get('reverse_return')):continue
  ogv=p.parent/(p.parent.name+'.ogv')
  buf=sp.check_output(['ffmpeg','-v','error','-xerror','-i',ogv,'-vf','fps=30,scale=80:80,format=gray','-f','rawvideo','-'])
  x=np.frombuffer(buf,np.uint8).reshape(-1,80,80).astype(float)
  if abs(len(x)-edit['frames'])>1:raise ValueError((str(ogv),len(x),edit['frames']))
  delta=np.abs(np.diff(x,axis=0)).mean(axis=(1,2))
  seam=np.abs(x[-1]-x[0]).mean()
  normal=np.quantile(delta,.95)
  rows.append([slug,p.parent.name,len(x),round(float(seam),3),round(float(normal),3)])
  if delta.max()==0:raise ValueError('Frozen '+str(ogv))
print(len(rows),'loops. Worst seams, mean absolute 8-bit luminance change and normal 95th percentile:')
for r in sorted(rows,key=lambda a:a[3]/max(.1,a[4]),reverse=True)[:6]:print(*r)
