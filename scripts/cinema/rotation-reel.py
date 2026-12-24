"""15 All-in takes, native time, original review sound."""
from pathlib import Path
import sys,json,subprocess as sp, tempfile
root=Path(__file__).resolve().parents[2]
base=root/'docs/characters/cinema-v1'
font=root/'client-godot/assets/fonts/NotoSansSC-Bold.otf'
actors=json.loads((base/'voice-design.json').read_text())['characters']
data=json.loads((base/'rotation.json').read_text())
mode="new" if "--new" in sys.argv else "all" if "--all" in sys.argv else "first"
with tempfile.TemporaryDirectory() as d:
 args=[];graph=[];seq=''
 for a,c in actors.items():
  takes=data[a]['C03']
  for take in (takes[:3] if mode=='first' else takes[3:] if mode=='new' else takes):
   i=len(args)//2
   args+=['-i',base/take['path']]
   label=c['name']+'      /      全押      ·      '+take['label']
   graph.append(f"[{i}:v]fps=30,scale=1024:576,pad=1024:648:0:0:color=0x091312,setsar=1,drawtext=fontfile={font}:text='{label}':fontcolor=0xefd4a3:fontsize=26:x=32:y=597[v{i}]")
   graph.append(f"[{i}:a]aresample=48000,aformat=channel_layouts=stereo,atrim=end={take.get('frames',60)/30}[a{i}]")
   seq+=f'[v{i}][a{i}]'
 assert i==(29 if mode=="all" else 14)
 graph.append(seq+f'concat=n={i+1}:v=1:a=1[v][a]')
 sp.run(['/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg','-v','error','-y',*args,'-filter_complex',';'.join(graph),'-map','[v]','-map','[a]','-pix_fmt','yuv420p','-c:v','libx264','-preset','veryfast','-crf','17','-c:a','aac','-b:a','192k','-movflags','+faststart',base/('rotation-allin'+('' if mode=='first' else '-'+mode)+'.mp4')],check=True)
