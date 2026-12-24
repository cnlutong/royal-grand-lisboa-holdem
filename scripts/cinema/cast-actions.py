"""Silent event-by-event comparison using the approved frame lengths of the four new characters."""
import csv, json, os, shutil, subprocess as sp, tempfile,sys
from pathlib import Path
root=Path(__file__).resolve().parents[2]
base=root/'docs/characters/cinema-v1'
font=root/'client-godot/assets/fonts/NotoSansSC-Bold.otf'
exe=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
if not Path(exe).exists():exe=shutil.which('ffmpeg')
cast=list(json.loads((base/'voice-design.json').read_text())['characters'].items())[1:]
events={r[2]:r[4] for r in csv.reader((base/'assets.csv').open(encoding='utf-8-sig')) if r[0].startswith('shan-ya_')}
def title(t,x,y,size,color='f7e6bf'):
 return f"drawtext=fontfile='{font}':text='{t}':x={x}:y={y}:fontsize={size}:fontcolor=0x{color}"
def build(group,folder):
 dest=base/('portraits-review.mp4' if group=='D' else 'table-review.mp4')
 ids=[k for k in events if k.startswith(group)]
 parts=[]
 for id in ids:
  args=[];graph=[]
  w,h=(378,672) if group=='D' else (512,512)
  for n,(slug,c) in enumerate(cast):
   f=base/'production'/slug/'motion'/id/'clean.mp4'
   if not f.exists():raise FileNotFoundError(f)
   args+=['-i',str(f)]
   graph.append(f'[{n}:v]scale={w}:{h}:force_original_aspect_ratio=decrease,pad={w+6}:{h+52}:(ow-iw)/2:({h}-ih)/2:color=0x0b1614,setsar=1,'+title(c['name'],'(w-tw)/2',h+12,26)+f'[v{n}]')
  layout='hstack=inputs=4' if group=='D' else f'xstack=inputs=4:layout=0_0|{w+6}_0|0_{h+52}|{w+6}_{h+52}'
  graph.append('[v0][v1][v2][v3]'+layout+',pad=iw:ih+76:0:76:color=0x0b1614,'+title(id+'     '+events[id],24,20,32)+','+title('最后一排   /   '+('动态立绘' if group=='D' else '牌桌动作'),'w-tw-24',25,24,'a7bdb5')+'[out]')
  part=folder/(id+'.mp4')
  sp.run([exe,'-nostdin','-v','error','-y',*args,'-filter_complex',';'.join(graph),'-map','[out]','-an','-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p',part],check=True)
  parts.append("file '"+part.name+"'")
 (folder/'list.txt').write_text('\n'.join(parts)+'\n')
 sp.run([exe,'-v','error','-y','-f','concat','-i',folder/'list.txt','-c','copy','-movflags','+faststart',dest],check=True)
 print(dest)
with tempfile.TemporaryDirectory() as tmp:
 for group in sys.argv[1:] or ['D','T']:build(group,Path(tmp))
