"""Conform H3 performances to the original full UI canvas. Run with uv run --python 3.12 --with opencv-python-headless."""
from pathlib import Path
import cv2 as cv
import numpy as np
import json,sys,subprocess,os
root=Path(__file__).resolve().parents[2]
assets=root/'client-godot/assets'
prod=root/'docs/characters/cinema-v1/production'
manifest=assets/'voices/portraits.json'
ffmpeg=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
if not Path(ffmpeg).exists(): ffmpeg='ffmpeg'
cv.setNumThreads(2)
def ramp(x):
    y=np.clip(x,0.,1.)
    return y*y*(3-2*y)

def alignment(first, anchor):
    # Estimate one similarity transform for the entire take, never animate a still.
    sift=cv.SIFT_create(nfeatures=1200)
    pairs=[]
    for im in [first,anchor]:
        pairs.append(sift.detectAndCompute(cv.cvtColor(im,cv.COLOR_BGR2GRAY),None))
    (p,a),(q,b)=pairs
    matches=cv.BFMatcher().knnMatch(a,b,k=2)
    good=[m for m,n in matches if m.distance<.78*n.distance]
    if len(good)<5:return np.eye(2,3)
    mat,mask=cv.estimateAffinePartial2D(np.float32([p[m.queryIdx].pt for m in good]),np.float32([q[m.trainIdx].pt for m in good]),ransacReprojThreshold=3)
    if mat is None or np.count_nonzero(mask)<5 or abs(mat[0,1])>.06 or abs(mat[0,0]-1)>.15:return np.eye(2,3)
    return mat

def reference_offset(p):
    def decode(path):
        buf=subprocess.check_output([ffmpeg,'-v','error','-i',str(path),'-ac','1','-ar','8000','-f','f32le','-'])
        return np.frombuffer(buf,dtype=np.float32)
    source,voice=decode(p/'master.mp4'),decode(p/'line.wav')
    scores=np.correlate(source,voice,'valid')/max(1e-8,np.linalg.norm(voice)*np.linalg.norm(source))
    return round(int(np.argmax(scores))/8000,4),round(float(scores.max()),3)

def finish(p):
    r=json.loads((p/'recipe.json').read_text())
    slug,k=r['actor'],r['art']
    original=cv.imread(str(assets/'cast'/slug/(k+'.png')))
    h=1024
    w=round(h*original.shape[1]/original.shape[0]/2)*2
    canvas=cv.resize(original,(w,h),interpolation=cv.INTER_LANCZOS4)
    x=(w-576)//2
    anchor=canvas[:,x:x+576].copy()
    cap=cv.VideoCapture(str(p/'master.mp4'))
    fps=cap.get(cv.CAP_PROP_FPS)
    assert fps>=20 and cap.get(cv.CAP_PROP_FRAME_COUNT)/fps>=3.65,p
    out=assets/'cast'/slug/(k+'-intro.ogv')
    movie=p/'preview.mp4'
    temp=p/'render.ogv'
    offset,confidence=reference_offset(p)
    delay=offset if confidence>.65 and abs(offset-r['delay'])<.2 else r['delay']
    # Master sound can lead or trail the actual mouth motion. Use the reviewed cue.
    timing=p/'timing.json'
    timing=json.loads(timing.read_text()) if timing.exists() else {}
    delay=timing.get('voice_ms',round(delay*1000))/1000
    args=[ffmpeg,'-y','-loglevel','error','-f','rawvideo','-pix_fmt','bgr24','-s',f'{w}x{h}','-r','30','-i','-',
        '-i',str(p/'line.wav'),'-i',str(assets/'cast'/slug/(r['music']+'.wav')),
        '-filter_complex',f'[1:a]adelay={round(delay*1000)}:all=1[v];[2:a]volume=-15dB,apad,atrim=end=4,afade=out:st=3.75:d=0.25[m];[m][v]amix=inputs=2:normalize=0,alimiter=limit=0.97:level=0:latency=1[a]',
        '-map','0:v','-an','-c:v','libtheora','-pix_fmt','yuv420p','-q:v','8',str(temp),
        '-map','0:v','-map','[a]','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-c:a','aac','-t','4','-movflags','+faststart',str(movie)]
    proc=subprocess.Popen(args,stdin=subprocess.PIPE)
    # Register only the edge frames of the live take to its locked reference.
    tracker=cv.DISOpticalFlow_create(cv.DISOPTICAL_FLOW_PRESET_MEDIUM)
    tracker.setFinestScale(0)
    anchor_gray=cv.cvtColor(anchor,cv.COLOR_BGR2GRAY)
    grid=np.stack(np.meshgrid(np.arange(576),np.arange(h)),axis=-1).astype(np.float32)
    j=-1
    # Return gestures use only the closed-mouth section of the real performance.
    points=np.array(timing.get('frames',[[0,0],[119,119]]))
    timeline=np.rint(np.interp(np.arange(120),points[:,0],points[:,1])*fps/30).astype(int)
    cache={}
    return_start=timing.get('hands_return')
    if return_start:
        # Keep the speaking face forward in time while the hands return to their start pose.
        waist=ramp((np.arange(h,dtype=np.float32)[:,None,None]/h-.25)/.10)
        hands={}
    if timing.get('interpolate'):
        timeline=np.ceil(np.arange(120)*fps/30).astype(int)
        previous=None
    for i,index in enumerate(timeline):
        while j<index:
            ok,frame=cap.read()
            if not ok:break
            if timing.get('interpolate') and j>=0:previous=source_frame
            current=cv.resize(frame,(576,h),interpolation=cv.INTER_AREA)
            source_frame=current
            j+=1
            if j in timeline[i+1:]: cache[j]=current
        current=cache.get(index,current)
        if not i:
            mat=alignment(current,anchor)
            mask=cv.warpAffine(np.ones((h,576),np.uint8),mat,(576,h))
            mask[:,[0,-1]]=0
            mask[[0,-1]]=0
            alpha=ramp(cv.distanceTransform(mask,cv.DIST_L2,3)/28)[:,:,None]
        if timing.get('interpolate') and previous is not None:
            frac=index-i*fps/30
            current=cv.addWeighted(previous,frac,source_frame,1-frac,0)
        if return_start:
            if i<=119-return_start:hands[i]=current
            if i>=return_start:
                weight=waist*ramp((i-return_start)/6)
                current=((1-weight)*current+weight*hands[119-i]).astype(np.uint8)
        frame=cv.warpAffine(current,mat,(576,h),borderMode=cv.BORDER_REFLECT)
        correction=max(1-ramp(i/9),1-ramp((119-i)/18))
        if correction>0:
            flow=tracker.calc(anchor_gray,cv.cvtColor(frame,cv.COLOR_BGR2GRAY),None)
            flow=cv.GaussianBlur(flow,(0,0),3)
            frame=cv.remap(frame,grid+flow*np.float32(correction),None,cv.INTER_LINEAR,borderMode=cv.BORDER_REFLECT)
        mix=alpha*ramp(i/5)*ramp((119-i)/7)
        full=canvas.copy()
        full[:,x:x+576]=np.clip(anchor+(frame.astype(np.float32)-anchor)*mix,0,255).astype(np.uint8)
        proc.stdin.write(full.tobytes())
    proc.stdin.close()
    cap.release()
    assert proc.wait()==0
    dec=cv.VideoCapture(str(temp))
    errors=[]
    while True:
        ok,f=dec.read()
        if not ok:break
        errors.append(round(float(cv.absdiff(f,canvas).mean()),3))
    dec.release()
    assert len(errors)==120 and max(errors[0],errors[-1])<7 and max(errors)>errors[0]+.3,(p,len(errors),errors[:1],errors[-1:])
    temp.replace(out)
    report=dict(offset=offset,confidence=confidence,delay=delay,transform=mat.tolist(),first=errors[0],last=errors[-1],peak=max(errors),frames=len(errors))
    (p/'check.json').write_text(json.dumps(report,indent=2))
    print(slug,k,report,flush=True)
    return dict(seconds=4,voice=r['voice'],delay=delay,music=r['music'],tempo=1,path='res://assets/cast/'+slug+'/'+out.name)
if __name__=='__main__':
    data=json.loads(manifest.read_text()) if manifest.exists() else {}
    for src in sorted(prod.glob('*/portraits/*/master.mp4')):
        p=src.parent
        slug=p.parents[1].name
        if sys.argv[1:] and slug+'_'+p.name not in sys.argv[1:]:continue
        if not sys.argv[1:] and p.name in data.get(slug,{}) and (p/'check.json').exists() and (assets/'cast'/slug/(p.name+'-intro.ogv')).exists():continue
        result=finish(p)
        if manifest.exists():data=json.loads(manifest.read_text())
        data.setdefault(slug,{})[p.name]=result
        manifest.write_text(json.dumps(data,ensure_ascii=False,indent=1)+'\n')
