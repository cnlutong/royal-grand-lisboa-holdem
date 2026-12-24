"""Offline batch check. A missing slot stays pending in the CSV."""
import csv,json,wave,subprocess as sp,shutil,tempfile,os
from pathlib import Path
from collections import Counter
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
def read(p):return json.loads(p.read_text())
rows=list(csv.reader((base/'assets.csv').open(encoding='utf-8-sig')))[1:]
assert len(rows)==len(set(r[0] for r in rows))==565
clips=[]
for actor in list(read(base/'voice-design.json')['characters'])[1:]:
 d=base/'production'/actor
 lines=read(d/'voice-mimo-full/manifest.json')
 assert len(lines)==60
 daily=[l for l in lines if l['tier']=='日常']
 print(actor,'daily avg/max',round(sum(x['seconds'] for x in daily)/len(daily),3),max(x['seconds'] for x in daily))
 for r in rows:
  if not r[0].startswith(actor+'_'):continue
  id=r[2]
  if not r[8]:
   assert id[0] in 'CDT' and (d/'motion'/id/'prompt.txt').is_file(),id
   if id[0] in 'DT':assert (d/'frames'/(id+'.png')).is_file()
   continue
  f=base/r[8];assert f.stat().st_size>100
  if id[0]=='V':
   with wave.open(str(f)) as w:
    assert w.getframerate()==24000 and w.getnchannels()==1 and abs(w.getnframes()/24000-lines[int(id[1:])-1]['seconds'])<.002
    assert any(w.readframes(w.getnframes()))
  if id[0]=='M':
   with wave.open(str(f)) as w:assert abs(w.getnframes()/w.getframerate()-[50,3.8,4,5,3.5,2][int(id[1:])-1])<.05
  if id[0]=='P' and id in ('P02','P04'):assert f.read_bytes()[25]==6
  if id[0] in 'CDT':
   p=f.parent;data=read(p/'edit.json')
   ogv=p/(id+'.ogv')
   assert ogv.is_file()
   streams=json.loads(sp.check_output(['ffprobe','-v','error','-show_entries','stream=codec_type,duration,nb_frames','-of','json',f]))['streams']
   assert int(streams[0]['nb_frames'])==data['frames']
   if id=='C03':assert data['frames']==60
   rec=read(p/'recipe.json')
   assert round(rec['length']*30)==data['frames']
   if id.startswith(('D','T')):assert len(streams)==1
   assert (d/'frames'/(id+'.png')).stat().st_size>1000
   if 'T11'!=id:assert (p/'master.mp4').is_file() and (p/'prompt.txt').is_file()
   sp.run(['ffmpeg','-nostdin','-v','error','-xerror','-i',ogv,'-f','null','-'],check=True)
   if id[0]=='C':assert streams[1]['codec_type']=='audio' and abs(float(streams[1]['duration'])-data['frames']/30)<.04
   clips.append(ogv)
print('available',Counter(r[1] for r in rows if r[8]),'pending',Counter(r[2][0] for r in rows if not r[8]),'OGV',len(clips))
godot=os.getenv('GODOT',shutil.which('godot') or str(Path.home()/'Desktop/Godot.app/Contents/MacOS/Godot'))
if Path(godot).exists():
 with tempfile.TemporaryDirectory() as tmp:
  t=Path(tmp)
  (t/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Cinema test"\n')
  for ogv in clips:shutil.copyfile(ogv,t/(ogv.parents[2].name+'-'+ogv.name))
  (t/'check.gd').write_text("""extends SceneTree
func _initialize():
 await process_frame
 var count=0
 for file in DirAccess.get_files_at("res://"):
  if file.ends_with(".ogv"):
   var s=load("res://"+file)
   if not s is VideoStreamTheora:
    print("Bad ",file)
    quit(1)
    return
   var v=VideoStreamPlayer.new()
   root.add_child(v)
   v.stream=s
   v.play()
   await process_frame
   await process_frame
   if not v.is_playing() or v.get_video_texture().get_width()<=0:
    print("Failed ",file)
    quit(1)
    return
   v.stop()
   v.queue_free()
   count+=1
 print("Godot media ",count)
 quit(0 if count==COUNT else 1)
""".replace('COUNT',str(len(clips))))
  sp.run([godot,'--headless','--path',tmp,'--script','check.gd'],check=True,timeout=120)
