import subprocess as sp,numpy as np
from pathlib import Path
out=Path('client-godot/build/hevc/audio')
out.mkdir(exist_ok=True,parents=True)
ff='/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg'
def decode(p):
 return np.frombuffer(sp.check_output([ff,'-v','error','-i',p,'-vn','-ar','48000','-ac','2','-f','f32le','-']),np.float32)
for name in ['zheng-haonan/table-small','fukada/table/T12B','da-run-fa/table/C07','shan-ya/table/C03F','chen-yao/table/C03','li-guorong/table/C06','yume/table/C09E']:
 p=Path('client-godot/assets/cast')/(name+'.ogv')
 x=decode(p)
 for fmt,args in [('ogg',['-c:a','copy']),('m4a',['-c:a','aac','-b:a','96k']),('opus',['-c:a','libopus','-b:a','80k'])]:
  f=out/(name.replace('/','_')+'.'+fmt)
  sp.run([ff,'-y','-v','error','-i',p,'-vn',*args,f],check=True)
  y=decode(f);n=min(len(x),len(y))
  print(name,fmt,f.stat().st_size,round(np.corrcoef(x[:n],y[:n])[0,1],4),len(y)-len(x),flush=True)
