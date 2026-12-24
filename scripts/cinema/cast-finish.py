"""Generate offline review edits. Timing guesses can be overridden in cuts.json per actor."""
from pathlib import Path
import subprocess as sp,json,sys,os
root=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
rotate='--rotation' in sys.argv
actor=next((x[8:] for x in sys.argv if x.startswith('--actor=')),None)
if actor is not None and (not actor or not actor.replace('-','').isalnum() or not (root/'production'/actor/'h3.json').is_file()):raise ValueError('Check actor')
folder='variants' if rotate else 'motion'
def read(p):return json.loads(p.read_text())
def ff(*args):sp.run(['ffmpeg','-nostdin','-v','error','-y',*map(str,args)],check=True)
def dur(src):
 return float(sp.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',src]))
def edit(d,id):
 p=d/folder/id
 src=p/'master.mp4'
 if id=='T11':
  src=d/'motion/C03/clean.mp4'
  if not src.exists():return
  p.mkdir(exist_ok=True)
  (p/'recipe.json').write_text(json.dumps(dict(id=id,length=1.2,voice=None,music=None,loop=False,ratio='16:9',source='motion/C03/clean.mp4'),indent=2))
 if not src.exists():return
 r=read(p/'recipe.json')
 frames=round(30*r['length']);length=frames/30
 cuts=read(d/('variant-cuts.json' if rotate else 'cuts.json')) if (d/('variant-cuts.json' if rotate else 'cuts.json')).exists() else {}
 duration=dur(src)
 start,end,ms,*mode=cuts.get(id,[0,min(duration,length*(1.15 if length<3.1 else 1.04)),350])
 if rotate and id not in cuts:
  start,end,ms=0,min(duration,{'C03':3.14,'C05':2.17,'C08':2.17,'T05':1.94,'T06':2.4}.get(id[:3],duration)),200
 if rotate and id not in cuts and (id.startswith(('T08','T10','T04','D04')) or id[-1] in 'DEF' or id in ('T05C','T06C','C05C','C08C')):
  start,end,ms=0,min(duration,{'T10':2.65,'T08':2.75,'T05':2.1,'T06':2.7,'C03':3.55,'C05':2.5,'C08':2.5}.get(id[:3],duration)),175
 if '--timed-only' in sys.argv and id not in cuts:return
 if id=='T11':start,end,ms=.32,1.93,0
 if not (0<=start<end<=duration+.03):raise ValueError((id,start,end,duration))
 loop=r['loop'];ret=loop and mode==['return'];tail=.3 if loop and not ret else 0
 speed=((frames//2+1)/30 if ret else length+tail)/(end-start)
 w,h={'16:9':(1344,756),'9:16':(756,1344),'1:1':(768,768)}[r['ratio']]
 clean=p/'clean.mp4'
 filters=f'trim=start={start}:end={end},settb=AVTB,setpts=(PTS-STARTPTS)*{speed},fps=30,tpad=stop_mode=clone:stop_duration=0.1,trim=end_frame={frames+round(tail*30)},scale={w}:{h}:force_original_aspect_ratio=increase,crop={w}:{h},setsar=1,format=yuv420p'
 # Independent takes only. Native detail windows never fall below the runtime raster.
 detail=None
 if rotate and not actor:
  if id=='C08D':detail=(1024,576,160,0)
  if id=='T04B':detail=(512,512,128,0)
  if id=='C03D':detail=(1024,576,160,180)
  if id in ('T08C','T10B'):detail=(544,544,112,224)
  if id=='T05C' and d.name in ('shan-ya','da-run-fa'):detail=(520,520,84,248)
  if detail:
   cw,ch,cx,cy=detail
   filters+=f',crop={cw}:{ch}:{cx}:{cy},scale={w}:{h}:flags=lanczos'
 if d.name=='chen-yao' and id=='C08':
  # Exclude an invented placard at the bottom of the generated take.
  filters+=',crop=1088:612:128:0,scale=1344:756'
 if ret:
  # Select a subtle gesture and retrace it, without duplicating either turning frame.
  half=frames//2
  filters+=f',trim=end_frame={half+1},split=2[a][b];[b]trim=start_frame=1:end_frame={half},reverse,setpts=PTS-STARTPTS[r];[a][r]concat=n=2:v=1:a=0'
 if tail:filters+=f',split=2[a][b];[a]trim=start_frame=9,setpts=PTS-STARTPTS[body];[b]trim=end_frame=9,setpts=PTS-STARTPTS[head];[body][head]xfade=transition=fade:duration={tail}:offset={length-tail:.5f}'
 ff('-i',src,'-filter_complex',filters,'-frames:v',frames,'-r',30,'-an','-c:v','libx264','-preset','veryfast','-crf',15,'-pix_fmt','yuv420p','-movflags','+faststart',clean)
 assert abs(dur(clean)-length)<.02
 preview=clean
 tracks=[];sources=['-i',clean];filters=[];tempo=1
 if id.startswith('C'):
  preview=p/(id+'.mp4')
  if r['music']:
   music=d/'audio'/(r['music']+'.wav')
   ff('-i',music,'-af',f"volume={'-2dB' if id=='C02' else '-11dB'},apad,atrim=end={length},afade=out:st={length-.35}:d=.35".replace('d=.35','d=0.35'),p/'score.wav')
   sources+=['-i',p/'score.wav'];tracks.append('[1:a]')
  if id in ('C03','C03B'):
   sources+=['-i',d/'audio/M06.wav'];tracks.append('[fx]');filters.append('[2:a]adelay=800:all=1,volume=-7dB,afade=out:st=1.75:d=0.24[fx]')
  if r['voice']:
   wav=d/('voice-encore' if int(r['voice'][1:])>60 else 'voice-mimo-full')/(r['voice']+'.wav')
   ms=max(0,min(ms,round((length-dur(wav)-.04)*1000)))
   tempo=max(1,dur(wav)/(length-ms/1000-.025))
   sources+=['-i',wav];filters.append(f'[{len(tracks)+1}:a]atempo={tempo},adelay={ms}:all=1,apad,atrim=end={length}[vox]');tracks.append('[vox]')
  filters.append(''.join(tracks)+f'amix=inputs={len(tracks)}:normalize=0,alimiter=limit=0.95:level=0:latency=1[a]')
  ff(*sources,'-filter_complex',';'.join(filters),'-map','0:v','-map','[a]','-c:v','copy','-c:a','aac','-b:a','192k','-ar',48000,'-ac',2,'-t',length,'-movflags','+faststart',preview)
 ff('-ss',.1,'-i',preview,'-frames:v',1,'-vf','scale=480:-2',p/'poster.jpg')
 frame=p/'still.png' if rotate else d/'frames'/f'{id}.png';frame.parent.mkdir(exist_ok=True)
 ff('-ss',length*.57,'-i',clean,'-frames:v',1,frame)
 exe=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
 size={'16:9':'1024:576','9:16':'576:1024','1:1':'512:512'}[r['ratio']]
 sp.run([exe if Path(exe).exists() else 'ffmpeg','-v','error','-y','-i',clean,'-an','-vf','scale='+size+':flags=lanczos','-c:v','libtheora','-q:v','8','-pix_fmt','yuv420p',p/(id+'.ogv')],check=True)
 (p/'edit.json').write_text(json.dumps(dict(detail=detail,source=str(src.relative_to(d)),source_in=start,source_out=end,voice_ms=ms,voice_tempo=tempo,frames=frames,fps=30,loop_overlap=tail,reverse_return=ret,preview=preview.name),indent=2)+'\n')
 print(d.name,id,frames,tempo,flush=True)
for slug in [actor] if actor else list(read(root/'voice-design.json')['characters'])[0 if rotate else 1:]:
 d=root/'production'/slug
 for id in sorted([p.parent.name for p in (d/folder).glob('*/master.mp4')]+([] if rotate else ['T11'])):
  if (d/folder/id/'edit.json').exists() and '--redo' not in sys.argv and id not in sys.argv:continue
  edit(d,id)
