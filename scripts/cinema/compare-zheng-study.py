"""Offline edit and game-size comparison. Frame indices refer to the 24 fps study master."""
from pathlib import Path
import os,json,subprocess as sp
os.chdir(Path(__file__).resolve().parents[2])
d=Path('docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3-motion')
o=d/'study-888/768P'
ff=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
font='client-godot/assets/fonts/NotoSansSC-Bold.otf'
def run(*a):
 sp.run([ff,'-v','error','-y','-nostdin',*map(str,a)],check=True)
enc=['-c:v','libx264','-preset','veryfast','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart']
aac=['-c:a','aac','-b:a','192k']
b2=d/'b2/zheng-allin-b2.mp4'
new=o/'game.mp4'
edit=json.loads((o/'edit.json').read_text())
frames=edit['frames']
assert sorted(set(frames))==frames and len(frames)==60
sel='+'.join(f'eq(n,{i})' for i in frames)
vf=f"select='{sel}',settb=1/30,setpts=N,scale=1324:756,pad=1344:756:10:0,fillborders=left=10:right=10:mode=smear,setsar=1"
run('-i',o/'master.mp4','-i',d/'b2/score.wav','-i',d/'../../../voice-mimo-full/V34.wav','-filter_complex',f"[2:a]adelay={edit['voice_ms']}:all=1,volume=3dB[v];[1:a][v]amix=inputs=2:duration=first:normalize=0[a]",'-map','0:v','-map','[a]','-vf',vf,'-r',30,*aac,*enc,new)
run('-i',new,'-an','-vf','scale=1024:576:flags=lanczos','-c:v','libtheora','-q:v',9,'-pix_fmt','yuv420p',o/'game.ogv')
original=Path('client-godot/assets/cast/zheng-haonan/C03.ogv')
def compare(a,aa,label,target):
 def band(text):
  return f"fps=30,setsar=1,pad=1024:630:0:54:color=0x0b1917,drawtext=fontfile={font}:text={text}:fontsize=25:x=20:y=11:fontcolor=0xffdfa7"
 graph=[f'[0:v]{band(label)},split=2[a][asrc]',f'[1:v]{band("B    /    888API    新提示词    768P")},split=2[b][bsrc]',
 '[a][b]concat=n=2:v=1:a=0[v]','[2:a]atrim=end=2,asetpts=PTS-STARTPTS[aa]','[3:a]atrim=end=2,asetpts=PTS-STARTPTS[ab]','[aa][ab]concat=n=2:v=0:a=1[aud]',
 '[asrc][bsrc]vstack=inputs=2:shortest=1,split=2[fast][slow]',
 '[slow]setpts=2*PTS,fps=30,tpad=stop_mode=clone:stop_duration=0.1,trim=end_frame=120[half]',
 '[fast][half]concat=n=2:v=1:a=0[stack]']
 run('-i',a,'-i',o/'game.ogv','-i',aa,'-i',new,'-filter_complex',';'.join(graph),'-map','[v]','-map','[aud]',*aac,*enc,o/(target+'.mp4'),'-map','[stack]','-an',*enc,o/(target+'-sync.mp4'))
compare(original,b2,'A    /    MiniMax    官方 B2','compare')
old=d/'test-888/768P'
compare(old/'game.ogv',old/'game.mp4','A    /    888API    旧提示词    768P','same-model')
