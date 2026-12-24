"""Split commissioned sheets and export the original Sound cues."""
from pathlib import Path
import subprocess as sp,json
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
prod=base/'production'
def ff(*args):sp.run(['ffmpeg','-v','error','-y',*map(str,args)],check=True)
for i,a in enumerate(list(json.loads((base/'voice-design.json').read_text())['characters'])[1:]):
 d=prod/a
 s=base/'standard'/a;p=d/'art';m=d/'audio'
 for f in [s,p,m]:f.mkdir(exist_ok=True,parents=True)
 def split(sheet,dest,w,h,x,y):
  ff('-i',prod/'sheets'/(sheet+'.png'),'-vf',f'crop={w}:{h}:{x}:{y}',dest)
 cut=[512,495,512,473][i]
 for j in range(8):
  split(f's{i}',s/f'{j+1:02}.png',378,(cut if j<4 else 1024-cut)-6,j%4*384+3,j//4*cut+3)
 if i==1:
  import shutil
  shutil.copyfile(prod/'sheets/chen-yao-left.png',s/'02.png')
 for j,n in enumerate([1,3,5,6,7,8]):split(f'p{i}',p/f'P0{n}.png',506,506,j%3*512+3,j//3*512+3)
 y=770 if i<2 else 785
 for n,h,t in [(2,y,0),(4,1254-y,y)]:split('alpha'+str(i//2*2),p/f'P0{n}.png',627,h,627*(i%2),t)
 for j,(at,length) in enumerate([(0,50),(0,3.8),(16,4),(26,5),(40,3.5),(2*i,2)],1):
  src=next((m if j<6 else prod/'foley/audio').glob('music*.wav'))
  tail=.08 if j==6 else .35
  ff('-ss',at,'-i',src,'-t',length,'-af',f'afade=in:d=0.015,afade=out:st={length-tail}:d={tail}','-ar',48000,'-ac',2,m/f'M0{j}.wav')
 frames=d/'frames';frames.mkdir(exist_ok=True)
 for j in range(16):
  if not (d/'motion'/f'T{j+1:02}'/'edit.json').exists():
   split(f't{i}',frames/f'T{j+1:02}.png',308,308,round(j%4*313.5)+3,round(j//4*313.5)+3)
 edges=[0,384,829,1159,1536]
 for j,n in enumerate([1,2,3,5]):
  if not (d/'motion'/f'D0{n}'/'edit.json').exists():
   native=frames/'native';native.mkdir(exist_ok=True)
   split('idle',native/f'D0{n}.png',252,edges[j+1]-edges[j]-4,i*256+2,edges[j]+2)
   ff('-i',native/f'D0{n}.png','-vf','scale=504:-2:flags=lanczos',frames/f'D0{n}.png')
 if not (d/'motion/D04/edit.json').exists():
  import shutil
  shutil.copyfile(d/'table.png',frames/'D04.png')
