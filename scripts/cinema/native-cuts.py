"""Rebuild five cast libraries from contiguous frames of the original 24 fps takes.
Run with uv run --python 3.12 --with numpy python scripts/cinema/native-cuts.py
Stages renders under build. Pass --install to publish after frame and timing checks.
"""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import argparse, hashlib, json, os, shutil, subprocess as sp
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'docs/characters/cinema-v1/production'
ASSETS = ROOT / 'client-godot/assets'
OUT = ROOT / 'client-godot/build/native19'
FF = os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
if not Path(FF).is_file(): FF='ffmpeg'
FPS = 24
ORDINARY = {'T05','T06','T07','T08','T09','T10'}
BIG = {'T11','C02','C03'}
def read(path):
    return json.loads(path.read_text())
def write(path, data):
    path.write_text(json.dumps(data,ensure_ascii=False,indent=1)+'\n')
def probe(path):
    return json.loads(sp.check_output(['ffprobe','-v','error','-select_streams','v:0',
        '-show_entries','stream=avg_frame_rate,nb_frames,width,height,duration','-of','json',path]))['streams'][0]
def audio(path):
    return np.frombuffer(sp.check_output([FF,'-v','error','-i',path,'-vn','-ar','4000','-ac','1','-f','f32le','-']),np.float32)
def align(master, wav, fallback):
    # Use the master as a timing reference only. The client plays the original WAV.
    source,line=audio(master),audio(wav)
    scores=np.correlate(source,line,'valid')/max(1e-10,np.linalg.norm(source)*np.linalg.norm(line))
    confidence=float(scores.max())
    cue=int(scores.argmax())/4000 if confidence>=.22 else fallback
    return cue,len(line)/4000,round(confidence,3)

def action_start(master, total, length, center, early, late):
    # Keep the main gesture inside the cut, with quieter entry and exit frames.
    data=sp.check_output([FF,'-v','error','-threads','2','-i',master,'-an','-vf','scale=64:64:flags=area,format=gray','-f','rawvideo','-'])
    frames=np.frombuffer(data,np.uint8).reshape(-1,64,64).astype(np.float32)
    assert len(frames)==total,master
    delta=np.abs(np.diff(frames[:,24:62,3:61],axis=0)).mean(axis=(1,2))
    delta=np.minimum(delta,np.quantile(delta,.96))
    envelope=np.interp(np.linspace(0,1,length-1),[0,.2,.72,1],[-.25,1,1,-.35])
    scores=np.correlate(delta,envelope,'valid')
    distance=(np.arange(len(scores))+length/2-center)/length
    scores-=max(1,scores.max())*1.6*distance**2
    return early+int(np.argmax(scores[early:late+1]))

def render(job):
    slug,key,clip,voices=job
    base=key[:3]
    actor=SRC/slug
    zheng=slug=='zheng-haonan'
    folder=actor/('variants' if len(key)>3 else 'motion')/key
    special=zheng and key=='C03'
    edit=read(folder/'edit.json') if not special else {}
    master=folder/'master.mp4'
    if key=='T11': master=actor/'motion/C03/master.mp4'
    if zheng and key in ('C03','T11'): master=actor/'c03/performance/h3-motion/master.mp4'
    meta=probe(master)
    assert meta['avg_frame_rate']=='24/1',master
    total=int(meta['nb_frames'])
    first=edit.get('source_in',2/24)
    end=edit.get('source_out',96/24)
    if base=='T11': first,end=.7,4.35
    length=48 if base in ORDINARY else 72 if base in BIG else min(total,round(max(end-first,edit['frames']/edit['fps'])*FPS))
    assert length<=total
    early,late=0,total-length
    cue=voice_time=confidence=0
    if clip['voice']:
        wav=ASSETS/'voices'/voices[clip['voice']]['f']
        fallback=first+edit.get('voice_ms',0)*.001*(end-first)/(edit.get('frames',60)/30)
        cue,voice_time,confidence=align(master,wav,fallback)
        cue=max(0,min(cue,total/FPS-voice_time-.08))
        if base not in BIG:
            length=min(total,max(length,round((voice_time+.3)*FPS)))
        early=max(0,int(np.ceil((cue+voice_time+.07)*FPS))-length)
        late=min(total-length,max(0,int((cue-.07)*FPS)))
        assert early<=late,(slug,key,early,late)
    center=(first+end)*FPS/2
    start=max(early,min(late,round(center-length/2)))
    if base in ORDINARY|BIG and total>length:
        start=action_start(master,total,length,center,early,late)
    if key=='T11': start=total-length
    if special: start=10
    width,height=meta['width'],meta['height']
    size='512:512' if width==height else '1024:576' if width>height else '576:1024'
    transforms=[]
    if width>height: transforms.append('crop=1344:756')
    if width<height: transforms.append('crop=756:1344')
    if edit.get('detail'): transforms.append('crop='+':'.join(map(str,edit['detail'])))
    if slug=='chen-yao' and key=='C08': transforms.append('crop=1088:612:128:0')
    if zheng and key=='T14': transforms.append('crop=660:660:54:0')
    if zheng and key=='T12': transforms.append('reverse')
    cuts=[(master,start,length,transforms)]
    if zheng and key=='T09':
        # The approved two-camera cut avoids incorrect props in the first take.
        cuts=[(master,7,24,['crop=586:586:91:0']),
              (actor/'c03/performance/h3/master.mp4',31,24,['crop=390:390:474:378'])]
    cmd=[FF,'-v','error','-nostdin','-y']
    graph=[]
    for i,(src,begin,count,filters) in enumerate(cuts):
        cmd+=['-threads','2','-i',str(src)]
        chain=[f'trim=start_frame={begin}:end_frame={begin+count}','setpts=PTS-STARTPTS']+filters
        chain+=['scale='+size+':flags=lanczos','setsar=1','format=yuv420p']
        graph.append(f'[{i}:v]'+','.join(chain)+f'[v{i}]')
    label='[v0]'
    if len(cuts)>1:
        graph.append('[v0][v1]concat=n=2:v=1:a=0[out]')
        label='[out]'
    path=OUT/slug/(key+'.ogv')
    path.parent.mkdir(exist_ok=True,parents=True)
    cmd+=['-filter_complex_threads','1','-filter_complex',';'.join(graph),'-map',label,'-an',
          '-fps_mode','passthrough','-c:v','libtheora','-q:v','8',str(path)]
    sp.run(cmd,check=True)
    assert abs(float(probe(path)['duration'])-length/FPS)<.001,path
    delay=round(max(0,cue-start/FPS),4) if clip['voice'] else 0
    assert delay+voice_time<=length/FPS+.001,(slug,key)
    clip.update(seconds=length/FPS,delay=delay,tempo=1)
    return dict(actor=slug,take=key,frames=length,fps=FPS,voice=clip['voice'],delay=delay,
        confidence=confidence,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
        cuts=[dict(source=str(f.relative_to(actor)),first=b,count=n,filters=t) for f,b,n,t in cuts])

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--install',action='store_true')
    args=parser.parse_args()
    OUT.mkdir(exist_ok=True,parents=True)
    cast=read(ASSETS/'voices/cast.json')
    jobs=[]
    for actor in cast.values():
        voices={v['id']:v for group in actor['voices'].values() for v in group}
        for key,clip in actor['movies'].items(): jobs.append((actor['slug'],key,clip,voices))
    assert len(jobs)==330
    with ThreadPoolExecutor(5) as pool:
        report=[]
        for i,result in enumerate(pool.map(render,jobs),1):
            report.append(result)
            if i%10==0: print(i,result['actor'],result['take'],flush=True)
    write(OUT/'cuts.json',report)
    write(OUT/'cast.json',cast)
    if args.install:
        for actor in cast.values():
            for key,clip in actor['movies'].items():
                shutil.copyfile(OUT/actor['slug']/(key+'.ogv'),ASSETS.parents[0]/clip['path'].removeprefix('res://'))
        shutil.copyfile(OUT/'cast.json',ASSETS/'voices/cast.json')
        shutil.copyfile(OUT/'cuts.json',Path(__file__).with_suffix('.json'))
if __name__=='__main__': main()
