"""Review reel only. No burned-in labels on exported in-game footage."""
from pathlib import Path
import csv,subprocess
root=Path(__file__).resolve().parents[2]
base=root/'docs/characters/cinema-v1'
clips=[r for r in csv.reader((base/'assets.csv').open(encoding='utf-8-sig')) if r[2]=='C03']
assert len(clips)==5 and all(r[8] for r in clips)
ff='/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg'
args=[];chains=[];labels=[]
for i,row in enumerate(clips):
 args+=['-i',str(base/row[8])]
 title=row[1]+'    /    '+['侠肝义胆    B2','义薄云天','一世风华','纵横四海','香江明月'][i]
 font='client-godot/assets/fonts/NotoSansSC-Bold.otf'
 chains+=[f"[{i}:v]fps=30,scale=1280:720,setsar=1,trim=end_frame=60,setpts=PTS-STARTPTS,pad=1280:800:0:0:color=0x091311,drawtext=fontfile={font}:text='{title}':fontsize=30:fontcolor=0xf5dfb8:x=48:y=744[v{i}]",f"[{i}:a]aresample=48000,aformat=channel_layouts=stereo,apad,atrim=end=2,asetpts=PTS-STARTPTS[a{i}]"]
 labels.append(f'[v{i}][a{i}]')
chains+=[''.join(labels)+'concat=n=5:v=1:a=1[v][a]']
subprocess.run([ff,'-v','error','-y',*args,'-filter_complex',';'.join(chains),'-map','[v]','-map','[a]','-pix_fmt','yuv420p','-c:v','libx264','-preset','veryfast','-crf','16','-c:a','aac','-b:a','192k','-movflags','+faststart',base/'all-in-review.mp4'],cwd=root,check=True)
