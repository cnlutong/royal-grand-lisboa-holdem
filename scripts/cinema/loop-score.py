from pathlib import Path
import numpy as np,subprocess as sp,json
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
scores={}
for p in sorted((base/'production').glob('*/variants/*/clean.mp4')):
 if p.parent.name[:3] not in ('D04','T04'):continue
 frames=np.frombuffer(sp.check_output(['ffmpeg','-v','error','-i',p,'-vf','scale=80:80,format=gray','-f','rawvideo','-']),np.uint8).reshape(-1,6400).astype(float)
 delta=abs(np.diff(frames,axis=0)).mean(axis=1)
 seam=abs(frames[-1]-frames[0]).mean()
 scores[p.parents[2].name+'_'+p.parent.name]=dict(seam=round(float(seam),2),p95=round(float(np.percentile(delta,95)),2),range=round(float(frames.std(axis=0).mean()),2))
print(len(scores),[(k,v)for k,v in scores.items() if v['seam']>v['p95']*1.6 or v['range']<1])
(base/'loop-check.json').write_text(json.dumps(scores,indent=2)+'\n')
