"""Rebuild comparison from local 888API and official masters, without API calls."""
from pathlib import Path
import os,json,subprocess as sp
root=Path(__file__).resolve().parents[2]
os.chdir(root)
d=Path('docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3-motion')
o=d/'test-888'
ff=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
font='client-godot/assets/fonts/NotoSansSC-Bold.otf'
def run(*a):
 sp.run([ff,'-v','error','-y','-nostdin',*map(str,a)],check=True)
enc=['-c:v','libx264','-preset','veryfast','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart']
b2=d/'b2/zheng-allin-b2.mp4'
def stack(inputs,name,slow=False):
 args=[];g=[]
 for i,(label,path) in enumerate(inputs):
  args+=['-i',path]
  txt=f'drawtext=fontfile={font}:text={label}:fontsize=24:x=24:y=10:fontcolor=0xffdfa7'
  g.append(f'[{i}:v]setpts=PTS-STARTPTS,fps=30,scale=1024:576:force_original_aspect_ratio=decrease,pad=1024:622:(ow-iw)/2:46+(576-ih)/2:color=0x0b1917,setsar=1,{txt}[v{i}]')
 g.append('[v0][v1][v2]vstack=inputs=3:shortest=1[stack]')
 if slow:
  g+=['[stack]split=2[a][b]','[b]setpts=2*PTS,fps=30,tpad=stop_mode=clone:stop_duration=0.1,trim=end_frame=120[b2]','[a][b2]concat=n=2:v=1:a=0[v]']
  maps=['-map','[v]','-an']
 else:maps=['-map','[stack]','-an']
 run(*args,'-filter_complex',';'.join(g),*maps,*enc,o/name)
labels=['A   /   MiniMax    官方 B2','B   /   888API    768P','C   /   888API    2K']
paths=[d/'master.mp4',o/'768P/master.mp4',o/'2K/master.mp4']
stack(zip([labels[0].replace('B2','母片'),*labels[1:]],paths),'masters.mp4')
def cut(r,indices):
 assert len(indices)==len(set(indices))==60 and indices==sorted(indices)
 folder=o/r
 sel='+'.join(f'eq(n,{i})' for i in indices)
 vf=f"select='{sel}',settb=1/30,setpts=N,setsar=1"
 if r=='768P':vf+=',scale=1324:756,pad=1344:756:10:0,fillborders=left=10:right=10:mode=smear,setsar=1'
 target=folder/'game.mp4'
 if r=='768P':
  run('-i',folder/'master.mp4','-i',d/'b2/score.wav','-i',d/'../../../voice-mimo-full/V34.wav','-filter_complex','[2:a]adelay=100:all=1,volume=3dB[v];[1:a][v]amix=inputs=2:duration=first:normalize=0[a]','-map','0:v','-map','[a]','-vf',vf,'-r',30,'-c:a','aac','-b:a','192k',*enc,target)
 else:run('-i',folder/'master.mp4','-i',b2,'-map','0:v','-map','1:a','-vf',vf,'-r',30,'-c:a','copy',*enc,target)
 (folder/'frames.json').write_text(json.dumps(indices)+'\n')
 return target
c=cut('2K',[0,3,6,9,12,15,19,23,26,29,32,35,37]+list(range(38,61))+list(range(62,97,2))+list(range(97,103)))
b=cut('768P',list(range(21))+list(range(22,93,2))+[93,94,95])
runtime=[Path('client-godot/assets/cast/zheng-haonan/C03.ogv')]
for clip in [b,c]:
 ogv=clip.with_suffix('.ogv')
 run('-i',clip,'-an','-vf','scale=1024:576:flags=lanczos','-c:v','libtheora','-q:v',9,'-pix_fmt','yuv420p',ogv)
 runtime.append(ogv)
args=[];g=[]
for i,path in enumerate(runtime):
 args+=['-i',path,'-i',[b2,b,c][i]]
 g.append(f"[{2*i}:v]fps=30,setsar=1,pad=1024:632:0:56:color=0x0b1917,drawtext=fontfile={font}:text={labels[i]}:fontsize=26:x=20:y=11:fontcolor=0xffdfa7[ver{i}]")
 g.append(f'[{2*i+1}:a]atrim=end=2,asetpts=PTS-STARTPTS[a{i}]')
g.append('[ver0][a0][ver1][a1][ver2][a2]concat=n=3:v=1:a=1[v][a]')
run(*args,'-filter_complex',';'.join(g),'-map','[v]','-map','[a]','-c:a','aac','-b:a','192k',*enc,o/'game-review.mp4')
stack(zip(labels,runtime),"compare.mp4",True)
filters=[]
for i,label in enumerate(labels):
 filters.append(f"[{i}:v]select='eq(n,7)+eq(n,27)+eq(n,44)+eq(n,58)',scale=448:252,setsar=1,tile=4x1,pad=1792:302:0:50:color=0x0b1917,drawtext=fontfile={font}:text={label}:fontsize=25:x=16:y=11:fontcolor=0xffdfa7[t{i}]")
run('-i',b2,'-i',b,'-i',c,'-filter_complex',';'.join(filters+['[t0][t1][t2]vstack=inputs=3'] ),'-frames:v',1,'-q:v',2,o/'frames.jpg')
