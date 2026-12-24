"""Export a local review reel from the same mixes, with a still beat on each side."""
from pathlib import Path
import argparse,json,subprocess,tempfile
root=Path(__file__).resolve().parents[2]
base=root/'docs/characters/cinema-v1'
cast=json.loads((root/'client-godot/assets/voices/cast.json').read_text())
parser=argparse.ArgumentParser()
parser.add_argument('--actor')
actor_filter=parser.parse_args().actor
if actor_filter:
 cast={k:v for k,v in cast.items() if v['slug']==actor_filter}
 if len(cast)!=1:parser.error('Unknown actor')

with tempfile.TemporaryDirectory() as work:
    dest=Path(work)
    inputs=[]
    for i,actor in enumerate(cast.values()):
        slug=actor['slug']
        for k in ['P01','P01B','P02']:
            d=base/'production'/slug/'portraits'/k
            clip=d/'preview.mp4'
            if not clip.exists():raise SystemExit(f'Missing {slug} {k}')
            out=dest/f'{i}-{k}.mp4'
            subprocess.run(['ffmpeg','-v','error','-y','-i',str(clip),
                '-vf','scale=640:1024:force_original_aspect_ratio=increase,crop=640:1024:(iw-640)/2:0,setsar=1,tpad=start_mode=clone:start_duration=0.4:stop_mode=clone:stop_duration=0.4',
                '-af','adelay=400:all=1,apad,atrim=end=4.8','-r','30','-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p','-ar','48000','-ac','2','-c:a','aac','-b:a','160k',str(out)],check=True)
            inputs.extend(['-i',str(out)])
    filters=''.join(f'[{i}:v][{i}:a]' for i in range(len(inputs)//2))+f'concat=n={len(inputs)//2}:v=1:a=1[v][a]'
    subprocess.run(['ffmpeg','-v','error','-y',*inputs,'-filter_complex',filters,'-map','[v]','-map','[a]','-c:v','libx264','-preset','veryfast','-crf','17','-c:a','aac','-b:a','160k','-movflags','+faststart',str((base/'production'/actor_filter if actor_filter else base)/'portrait-intros.mp4')],check=True)
