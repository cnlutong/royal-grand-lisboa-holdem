"""Non-billable alternate edits. Never write into master.mp4 or the approved B2."""
from pathlib import Path
import subprocess as sp,json
Z=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1/production/zheng-haonan'
M=Z/'motion'
def build(id,w,h,parts,note):
 p=M/id
 inputs=[];filters=[];names=[]
 for i,(name,start,end,n,crop,reverse) in enumerate(parts):
  src=M/name/'master.mp4' if name!='A' else Z/'c03/performance/h3/master.mp4'
  inputs+=['-i',str(src)]
  shape=crop+',' if crop else ''
  rev='reverse,' if reverse else ''
  filters.append(f'[{i}:v]trim=start={start}:end={end},{rev}{shape}scale={w}:{h}:force_original_aspect_ratio=increase,crop={w}:{h},setsar=1,settb=AVTB,setpts=(PTS-STARTPTS)*{n/30/(end-start)},fps=30,tpad=stop_mode=clone:stop_duration=0.1,trim=end_frame={n},setpts=PTS-STARTPTS[v{i}]')
  names.append(f'[v{i}]')
 filters.append(''.join(names)+f'concat=n={len(parts)}:v=1:a=0[out]')
 sp.run(['ffmpeg','-nostdin','-v','error','-y',*inputs,'-filter_complex',';'.join(filters),'-map','[out]','-an','-r','30','-c:v','libx264','-preset','veryfast','-crf','14','-pix_fmt','yuv420p',p/'alternate.mp4'],check=True)
 (p/'alternate.json').write_text(json.dumps(dict(note=note,segments=parts),ensure_ascii=False,indent=2)+'\n')
 print(id,flush=True)
def square(id,note,*parts):build(id,768,768,parts,note)
def wide(id,note,*parts):build(id,1344,756,parts,note)
def portrait(id,note,*parts):build(id,756,1344,parts,note)
wide('C05','C06 笑意收住，V42 作画外回应。',('C06',2.45,3.83,45,'crop=864:486:240:0',False))
wide('C07','筹码落定、笑看同伴、回身相邀。V49 为画外音，未拍摄群像。',('C06',1.87,2.88,36,'crop=688:388:202:378',False),('C06',2.32,3.48,46,'crop=944:532:216:0',False),('C01',1.59,4.4,95,'',False))
wide('C08','T05 落指后侧目，V52 作画外回应。',('T05',.84,2.48,44,'crop=632:356:68:0',False))
wide('C09','T15 收紧手指后抬眼，V57 作内心独白。',('T15',.1,1.66,39,'crop=768:432:0:336',False),('T15',1.66,3.65,51,'crop=736:414:16:0',False))
portrait('D01','D02 近景循环，保留抱臂重心转移。',('D02',0,6.56,252,'crop=468:832:150:0',False))
portrait('D03','C01 门前回眸，切回 D02 正面。',('C01',1.44,2.89,55,'',False),('D02',.1,1.2,32,'crop=468:832:150:0',False))
square('D04','T02 等待时目光微移，保留手部。',('T02',0,4.44,162,'crop=732:732:18:0',False))
portrait('D05','C06 微笑片段往返循环。',('C06',2.42,3.56,75,'crop=432:768:436:0',False),('C06',2.42,3.56,75,'crop=432:768:436:0',True))
square('T01','C10 扶椅片段反向剪辑，接 T02 就座。',('C10',.2,1.48,31,'crop=352:352:330:416',True),('T02',0,.52,14,'',False))
square('T07','T06 单筹下注，手部特写。',('T06',0,1.53,24,'crop=444:444:90:324',False))
square('T08','C02 掌缘加码，保留松手。',('C02',.13,2.06,30,'crop=768:768:112:0',False))
square('T09','A 版推筹局部，裁去开口段。',('A',1.12,2.51,30,'crop=390:390:474:378',False))
square('T10','T12 双牌背向上送回。',('T12',.42,1.92,24,'',False))
square('T13','C06 微笑，眼神投向同伴。',('C06',1.95,3.32,42,'',False))
square('T16','T15 放松双拳，恢复待机。',('T15',1.54,4.14,54,'',False))
