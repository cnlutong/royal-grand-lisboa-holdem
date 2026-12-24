"""Offline video conform. uv run --python 3.12 --with opencv-python-headless python scripts/cinema/dealer-edit.py"""
from pathlib import Path
import cv2 as cv
import numpy as np
import subprocess as sp,json,os,sys,shutil
root=Path(__file__).resolve().parents[2]
src=root/'docs/characters/cinema-v1/dealer'
assets=root/'client-godot/assets'
dest=assets/'cast/dealer'
dest.mkdir(exist_ok=True,parents=True)
ff=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
if not Path(ff).is_file():ff='ffmpeg'
cv.setNumThreads(2)
plate=cv.resize(cv.imread(str(src/'table-top.png')),(768,432),interpolation=cv.INTER_AREA)
read=lambda p: json.loads(p.read_text())
def ramp(x):
    a=np.clip(x,0,1)
    return a*a*(3-2*a)
def blend(a,b,weight):
    return np.clip(a+(b.astype(np.float32)-a)*weight,0,255).astype('uint8')
def frames(key):
    cap=cv.VideoCapture(str(src/key/'master.mp4'))
    assert cap.isOpened() and abs(cap.get(cv.CAP_PROP_FPS)-24)<.1,key
    while True:
        valid,f=cap.read()
        if not valid:break
        yield cv.resize(f,(768,432),interpolation=cv.INTER_AREA)
    cap.release()
def encode(key,images,size):
    video=src/(key+'.ogv')
    cmd=[ff,'-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s',size,'-r','24','-i','-',
        '-an','-c:v','libtheora','-pix_fmt','yuv420p','-q:v','8',str(video)]
    p=sp.Popen(cmd,stdin=sp.PIPE)
    for n,f in enumerate(images,1):p.stdin.write(f.tobytes())
    p.stdin.close()
    assert p.wait()==0
    seconds=float(sp.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',str(video)]))
    assert abs(seconds-n/24)<.05,(key,n,seconds)
    video.replace(dest/video.name)
    print(key,n,seconds,flush=True)
    return seconds
def idle():
    keys=['idle_a','idle_b','idle_c']
    count=192
    overlap=18
    # Match the central silhouette at seams, leaving the crowd in motion.
    x=np.arange(768,dtype=np.float32)
    center=(1-ramp((abs(x-384)-110)/50))[None,:,None]
    for j,key in enumerate(keys):
        other=frames(keys[(j+1)%3])
        for i,f in enumerate(frames(key)):
            if i<overlap:continue
            if i>=count:break
            if i>=count-overlap:
                t=(i-count+overlap)/(overlap-1)
                f=blend(f,next(other),ramp(t))
                f=blend(f,plate,center*np.sin(np.pi*t)**2)
            yield f
        assert i>=count-1,key
def check_loop():
    it=cv.VideoCapture(str(dest/'room.ogv'))
    prev=None
    changes=[]
    while True:
        ok,f=it.read()
        if not ok:break
        f=f[:275]
        if prev is None:first=f
        else:changes.append(float(cv.absdiff(prev,f).mean()))
        prev=f
    it.release()
    diff=float(cv.absdiff(prev,first).mean())
    assert len(changes)==521 and diff<np.percentile(changes,99)*1.5,(len(changes),diff)
    (src/'loop.json').write_text(json.dumps(dict(frames=len(changes)+1,seconds=21.75,edge_error=diff,median=float(np.median(changes)),p99=float(np.percentile(changes,99))),indent=2))
if __name__=='__main__' and 'room' in sys.argv:
    encode('room',idle(),'768x432')
    check_loop()

# (runtime frames, voice start frame, picture frame at speech start, frame at return)
cuts={
 'deal_a':(44,4,8,73),'deal_b':(51,7,34,81),
 'flop_a':(45,8,27,73),'flop_b':(52,9,40,87),
 'turn_a':(43,7,30,78),'turn_b':(45,10,49,94),
 'river_a':(48,6,11,90),'river_b':(54,4,8,78),
 'win_a':(46,8,31,86),'split_a':(54,4,8,80),
 'wink_a':(52,9,38,86),'wink_b':(54,8,22,90)
}
def conceal(key,f,j):
    # Remove hallucinated pips in the paper area; the client owns all actual cards.
    patch=f[222:308,268:485]
    b,g,r=[a.astype(np.int16) for a in cv.split(patch)]
    x=np.arange(217)[None,:]+268
    y=np.arange(86)[:,None]+222
    paper=(g>136)&(b>118)&(r-b<79)
    if key=='turn_a' and 18<=j<=25:paper|=(g>60)&(b>45)&(r-b<45)&(y>248)
    if key in ('deal_a','turn_b'):
        if j<30:return f
        paper &= (x>360)&(x<437)&(y>225)&(y<265)
    else:
        windows={'flop_a':(16,25),'turn_a':(18,30),'river_a':(26,37),'river_b':(46,55)}
        if key not in windows or not windows[key][0]<=j<=windows[key][1]:return f
        paper &= (x>323)&(x<426)&(y>236)
        if key=="flop_a":paper &= (x>354)&(y>250)
    m=np.zeros(patch.shape[:2],np.uint8)
    for c in cv.findContours(cv.morphologyEx(paper.astype(np.uint8),cv.MORPH_CLOSE,np.ones((7,7),np.uint8)),cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)[0]:
        box=cv.boundingRect(c)
        if cv.contourArea(c)<85 or box[2]<10 or box[3]<7:continue
        cv.fillConvexPoly(m,cv.convexHull(c),255)
    if m.any():
        inner=cv.erode(m,np.ones((4,4),np.uint8))
        paper_color=np.full_like(patch,(176,185,201))
        paper_color[inner>0]=(59,49,82)
        patch[:]=blend(patch,paper_color,(cv.GaussianBlur(m,(3,3),0).astype(np.float32)/255)[:,:,None])
    return f

def hands(f,key):
    # Below the rail, keep skin and cuffs attached to the top of the strip.
    # No printed card, even when it slides away from the dealer.
    area=f[265:384,192:576]
    b,g,r=[a.astype(np.int16) for a in cv.split(area)]
    skin=((r-b>48)&(r-g>18)&(g>48)&(b<162))|((r-b>34)&(g>130)&(b<181))
    skin[:38] |= (g[:38]>125)&(r[:38]>155)&(r[:38]-b[:38]>22)
    m=cv.morphologyEx(skin.astype(np.uint8),cv.MORPH_OPEN,np.ones((4,4),np.uint8))
    m=cv.morphologyEx(m,cv.MORPH_CLOSE,np.ones((14,8),np.uint8))
    cv.drawContours(m,cv.findContours(m,cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)[0],-1,1,-1)
    n,labels,stats,_=cv.connectedComponentsWithStats(m)
    valid=(stats[:,1]<(6 if key=="deal_b" else 35))&(stats[:,4]>110)
    valid[0]=False
    keep=cv.GaussianBlur(valid[labels].astype(np.float32),(5,5),0)
    weight=(1-keep)*ramp(np.arange(len(area),dtype=np.float32)[:,None]/14)
    area[:]=blend(area,plate[265:384,192:576],weight[:,:,None])

def operation(key,spec):
    n,delay,entry,end=cuts[key]
    raw=list(frames(key))
    # Keep the spoken line at the reviewed cue and trim the surrounding
    # gesture. Never squeeze the approach or recovery into the window.
    first=entry-delay
    assert 0<=first and first+n<=len(raw), (key,first,n,len(raw))
    for index in range(first,first+n):
        f=raw[index].copy()
        if key.split('_')[0] in ('deal','flop','turn','river'):f=conceal(key,f,index)
        hands(f,key)
        yield f[:384,192:576]
def make_operations():
    voices=read(assets/'voices/manifest.json')['chars']['99']
    items={}
    for key in cuts:
        p=src/key
        if not (p/'master.mp4').is_file():
            if 'draft' in sys.argv:continue
            raise ValueError(key)
        rec=read(p/'recipe.json')
        event,variant=rec['event'],rec['variant']
        line=voices[event][variant]
        seconds=encode(key,operation(key,line),'384x384')
        delay=cuts[key][1]/24
        assert line['d']+delay<seconds
        items[key]=dict(event=event,variant=variant,seconds=seconds,delay=delay)
    (assets/'voices/dealer-motion.json').write_text(json.dumps(items,indent=2)+'\n')

if __name__=='__main__' and 'actions' in sys.argv:make_operations()
