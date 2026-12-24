"""Offline edit of reviewed H3 takes. No submission or changes to the game."""
from pathlib import Path
import subprocess as sp,json,sys,os
Z=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1/production/zheng-haonan'
M=Z/'motion'
B=Z/'c03/performance/h3-motion/b2'
def ff(*args):sp.run(['ffmpeg','-nostdin','-v','error','-y',*map(str,args)],check=True)
def probe(path):
 return json.loads(sp.check_output(['ffprobe','-v','error','-show_entries','stream=codec_type,width,height,nb_frames,duration','-of','json',path]))['streams']
# Source in, out (seconds), Mandarin start in finished clip (ms).
cuts=json.loads((Path(__file__).parent/'zheng-cuts.json').read_text())
def finish(id):
 p=M/id;p.mkdir(exist_ok=True)
 if id=='T11':
  recipe=dict(id=id,length=1.2,voice=None,music=None,loop=False,ratio='16:9',source='c03/performance/h3-motion/b2/clean.mp4')
  (p/'recipe.json').write_text(json.dumps(recipe,indent=2)+'\n')
  src=B/'clean.mp4'
 else:
  recipe=json.loads((p/'recipe.json').read_text());src=p/'master.mp4'
 if len(cuts[id])>3 and cuts[id][3]=='alt':src=p/'alternate.mp4'
 start,end,ms=cuts[id][:3]
 if id=='T09' and src.name=='master.mp4':
  # Keep the new actor close-up, cut to the original A chip insert before the wrong props appear.
  insert=Z/'c03/performance/h3/master.mp4'
  ff('-i',src,'-i',insert,'-filter_complex',
    '[0:v]trim=start=0.79:end=1.29,crop=586:586:91:0,scale=768:768,setpts=PTS-STARTPTS,fps=30,trim=end_frame=12[a];[1:v]trim=start=1.36:end=2.27,crop=390:390:474:378,scale=768:768,setpts=(PTS-STARTPTS)*0.7,fps=30,trim=end_frame=18[b];[a][b]concat=n=2:v=1:a=0[v]',
    '-map','[v]','-an','-c:v','libx264','-crf',13,'-r',30,p/'insert.mp4')
  src=p/'insert.mp4'
 frames=round(recipe['length']*30); length=frames/30
 clean=p/'clean.mp4';preview=p/(id+'.mp4')
 loop=recipe['loop']
 sizes={'16:9':(1344,756),'9:16':(756,1344),'1:1':(768,768)}
 w,h=sizes[recipe['ratio']]
 if id=='T11':w,h=1344,756
 mirror=id=='D05' and src.name=='master.mp4'
 tail=(.2 if id=='D01' else .4) if loop and id!='D05' else 0
 speed=(length+tail)/(end-start)/(2 if mirror else 1)
 special={'T14':'crop=660:660:54:0,','T12':'reverse,'}.get(id,'')
 filters=f'trim=start={start}:end={end},{special}settb=AVTB,setpts=(PTS-STARTPTS)*{speed},fps=30,tpad=stop_mode=clone:stop_duration=0.1,trim=end_frame={frames+round(tail*30)},scale={w}:{h}:force_original_aspect_ratio=increase,crop={w}:{h},setsar=1,format=yuv420p'
 if mirror:
  filters+=f',trim=end_frame={frames//2},split=2[a][b];[b]reverse,setpts=PTS-STARTPTS[r];[a][r]concat=n=2:v=1:a=0'
 if tail:
  filters+=f',split=2[a][b];[a]trim=start_frame={round(tail*30)},setpts=PTS-STARTPTS[body];[b]trim=end_frame={round(tail*30)},setpts=PTS-STARTPTS[head];[body][head]xfade=transition=fade:duration={tail}:offset={length-tail:.5f}'
 ff('-i',src,'-filter_complex',filters,'-frames:v',frames,'-r',30,'-an','-c:v','libx264','-preset','veryfast','-crf',15,'-pix_fmt','yuv420p','-movflags','+faststart',clean)
 assert int(probe(clean)[0]['nb_frames'])==frames,id
 music=recipe['music'];voice=recipe['voice']
 if id.startswith('C'):
  score=p/'score.wav'
  if music:
   delay='adelay=900:all=1,' if id=='C07' else ''
   ff('-i',Z/'audio'/(music+'.wav'),'-af',f"{delay}volume={'-2dB' if music=='M06' else '-11dB'},apad,atrim=end={length},afade=in:d=0.045,afade=out:st={length-.42}:d=0.42:curve=hsin",'-ar',48000,'-ac',2,score)
  sources=['-i',clean];tracks=[]
  if music:
   sources+=['-i',score];tracks+=['[1:a]']
  if voice:
   wav=Z/'voice-mimo-full'/(voice+'.wav')
   assert ms/1000+float(probe(wav)[0]['duration'])<=length
   sources+=['-i',wav];tracks+=[f'[{len(tracks)+1}:a]adelay={ms}:all=1,apad,atrim=end={length}[v]']
   mix=tracks[-1]+';'+''.join(tracks[:-1])+f'[v]amix=inputs={len(tracks)}:normalize=0,alimiter=limit=0.95:level=0:latency=1[a]'
  else:mix='[1:a]anull[a]'
  ff(*sources,'-filter_complex',mix,'-map','0:v','-map','[a]','-c:v','copy','-c:a','aac','-b:a','192k','-ar',48000,'-ac',2,'-t',length,'-movflags','+faststart',preview)
 else:
  preview=clean
 ff('-ss',0.1,'-i',preview,'-frames:v',1,'-vf','scale=480:-2','-q:v',3,p/'poster.jpg')
 # Store runtime derivatives outside res:// until approval.
 exe=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
 exe=exe if Path(exe).exists() else 'ffmpeg'
 size={'16:9':'1024:576','9:16':'576:1024','1:1':'512:512'}[recipe['ratio']]
 sp.run([exe,'-loglevel','error','-y','-i',clean,'-an','-vf','scale='+size+':flags=lanczos','-c:v','libtheora','-q:v','8','-pix_fmt','yuv420p',p/(id+'.ogv')],check=True)
 (p/'edit.json').write_text(json.dumps(dict(source=str(src.relative_to(Z)),source_in=start,source_out=end,voice_ms=ms,frames=frames,fps=30,loop_overlap=tail,reverse_return=mirror,preview=preview.name),indent=2)+'\n')
 print(id,frames,flush=True)
for id in sys.argv[1:] or cuts:finish(id)
