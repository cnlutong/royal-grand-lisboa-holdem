"""Conform generated AV clips to the live table. uv run --with opencv-python-headless scripts/cinema/table-conform.py"""
import argparse,json,os,subprocess as sp,sys,tempfile,runpy
from pathlib import Path
import cv2 as cv
import numpy as np


pilot=runpy.run_path(str(Path(__file__).with_name('table-pilot.py')))
root,base,ff,clean,cover,plate=[pilot[k] for k in ('root','base','ff','clean','cover','plate')]
dest=root/'client-godot/assets/cast'
crop=np.s_[:448,234:618]
clean,cover,plate=clean[crop],cover[crop].astype('float32'),plate[crop]
y,x=np.indices((512,896))
cv.setNumThreads(2)

def run(*cmd):
    return sp.check_output(list(map(str,cmd)))

def window(path,recipe):
    samples=np.frombuffer(run(ff,'-v','error','-i',path,'-map','0:a','-ac',1,'-ar',24000,'-f','f32le','-'),np.float32)
    energy=np.sqrt(np.mean(samples[:len(samples)//1000*1000].reshape(-1,1000)**2,axis=1))
    cap=cv.VideoCapture(str(path))
    assert abs(cap.get(cv.CAP_PROP_FPS)-24)<.01
    n=min(len(energy),int(cap.get(cv.CAP_PROP_FRAME_COUNT)))
    frames=round(24*recipe['target'])
    if n<frames: raise ValueError(f'Short AV {n}/{frames}')
    rms=energy[:n]
    if rms.max()<.0003: raise ValueError('Silent track')
    strength=np.clip((20*np.log10(1e-8+rms/rms.max())+34)/30,0,1)
    # Choose one continuous window. Penalize cuts through active dialogue.
    scores=np.convolve(strength,np.ones(frames),'valid')-np.arange(n-frames+1)*.055
    scores-=3*(strength[:len(scores)]+strength[frames-1:n])
    first=int(np.argmax(scores))
    override=path.with_name('cut.json')
    ranges=json.loads(override.read_text())['ranges'] if override.exists() else [[first,frames]]
    if sum(length for _,length in ranges)!=frames:raise ValueError('Check edit duration')
    data=[]
    used=0
    for start,length in ranges:
        if not 0<=start<=n-length:raise ValueError('Check first')
        used+=strength[start:start+length].sum()
        cap.set(cv.CAP_PROP_POS_FRAMES,start)
        for i in range(length):
            ok,f=cap.read()
            if not ok: raise ValueError('Decode')
            data.append(cv.resize(f,(896,512),interpolation=cv.INTER_AREA))
    cap.release()
    return data,ranges,float(used/max(.01,strength.sum()))

def masks(data,tool):
    result=[]; faces=[]
    with sp.Popen([tool],stdin=sp.PIPE,stdout=sp.PIPE) as p:
        for f in data:
            p.stdin.write(cv.cvtColor(f,cv.COLOR_BGR2RGB).tobytes())
            p.stdin.flush()
            cx,cy,w,h,mw,mh=np.frombuffer(p.stdout.read(24),np.float32)
            if h>0:faces.append((cx*896,cy*512,h*512))
            a=np.frombuffer(p.stdout.read(int(mw*mh)),np.uint8).reshape(int(mh),int(mw))
            result.append(cv.resize(a,(896,512)))
        p.stdin.close()
        if p.wait():raise ValueError('Vision error')
    if not faces:raise ValueError('Face not detected')
    return result,np.median(faces,axis=0)

def rail_y(data):
    # First row with felt across both sides of the hands. Ignore the room.
    rows=[]
    for f in data[::8]:
        b,g,r=cv.split(f.astype('int16'))
        cloth=((g-r>5)&(g-b>0))
        side=np.hstack((cloth[:,100:285],cloth[:,611:796]))
        ids=np.where((side.mean(axis=1)>.55)&(np.arange(512)>224))[0]
        if len(ids):rows.append(ids[0]-10)
    return float(np.median(rows)) if rows else None

def isolate(f,m,face,rail,event):
    fx,fy,fh=face
    # Split distant patrons that touch the actor at the rail.
    core=cv.erode(np.uint8(m>190),np.ones((15,15),np.uint8))
    _,labels=cv.connectedComponents(core)
    label=labels[int(fy),int(fx)]
    if not label:
        _,labels=cv.connectedComponents(np.uint8(m>90))
        label=labels[int(fy),int(fx)]
        if not label:raise ValueError('Lost foreground')
    near=cv.dilate(np.uint8(labels==label),np.ones((25,25),np.uint8))
    near[abs(x-fx)>np.clip(1.05*fh+(y-fy)*.58,.85*fh,2.42*fh)]=0
    alpha=m*near
    # Retain fingers and tabletop props near the seated player, including detached bets.
    b,g,r=cv.split(f.astype('int16'))
    cloth=(g-r>5)&(g-b>0)
    low=(y>max(fy+fh*1.35,rail-61))&(abs(x-fx)<min(275,2.2*fh))
    objects=low&~cloth&(((r-b>33)&(r>86))|((b-r>18)&(b>54))|((b>86)&(g>97)&(r>109)))
    objects=cv.morphologyEx(objects.astype('uint8'),cv.MORPH_CLOSE,np.ones((5,5),np.uint8))
    for c in cv.findContours(objects,cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)[0]:
        u,v,w,h=cv.boundingRect(c)
        if w<7 or h<4 or w>2.5*fh:continue
        if w>h*4 and v<rail-5:continue
        if abs(u+w/2-fx)>1.85*fh:continue
        if not np.any(near[v:v+h,u:u+w]) and not np.any(cloth[v+h:v+h+12,u:u+w]):continue
        cv.drawContours(alpha,[c],-1,255,-1)
    alpha[low&cloth]=0
    if event in ['C03','C05','C06','C07','T13']:
        # A pot covers much more area than an ordinary chip stack. Do not
        # reject a whole cluster on width after chips collide on the felt.
        area=(y>rail+4)&(abs(x-fx)<min(208,2.1*fh))
        props=area&~cloth&((r>88)|(b>90))&(g>23)
        props=cv.morphologyEx(np.uint8(props),cv.MORPH_CLOSE,np.ones((6,6),np.uint8))
        for c in cv.findContours(props,cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)[0]:
            if cv.contourArea(c)>80:cv.drawContours(alpha,[c],-1,255,-1)
    return cv.GaussianBlur(alpha,(5,5),1.)

def assemble(frame,alpha,M):
    def warp(a):return cv.warpAffine(a,M,(384,448))
    a=warp(alpha).astype('float32')/255.
    subject=warp(frame)
    shadow=cv.GaussianBlur(np.roll(a,4,0),(15,15),3)*.65
    shadow[:278]=0
    under=1-(1-cover)*(1-shadow)
    weight=a+(1-a)*under
    rgb=subject*a[:,:,None]+clean*((1-a)*cover*(1-shadow))[:,:,None]
    rgb/=np.maximum(.001,weight[:,:,None])
    color=np.uint8(np.clip(rgb,0,255))
    matte=np.uint8(255*weight)
    matte[:,:3]=0;matte[:,-3:]=0;matte[-3:]=0
    return np.hstack((color,cv.cvtColor(matte,cv.COLOR_GRAY2BGR)))

def process(p,tool):
    recipe=json.loads((p/'recipe.json').read_text())
    actor,id=recipe['actor'],recipe['id']
    master=p/'master.mp4'
    data,ranges,coverage=window(master,recipe)
    raw,face=masks(data,tool)
    rail=rail_y(data) or face[1]+2.5*face[2]
    if actor=='yume' and id=='C09':rail=422.
    masks2=[]
    for i,(f,m) in enumerate(zip(data,raw)):
        try:mask=isolate(f,m,face,rail,recipe['event'])
        except ValueError:
            neighbors=raw[max(0,i-2):i]+raw[i+1:i+3]
            mask=isolate(f,np.maximum.reduce(neighbors),face,rail,recipe['event'])
        masks2.append(mask)
    if (actor,id) in {('shan-ya','C08D'),('da-run-fa','C05D'),('da-run-fa','C08D')}:
        for m in masks2:m[y>rail+28]=0
    if (actor,id) in {('li-guorong','C09B'),('li-guorong','T06B'),('shan-ya','T06B')}:
        for m in masks2:m[y>rail+60]=0
    if actor=='zheng-haonan' and id=='T14':
        for m in masks2:m[y>397]=0
    if actor=='chen-yao' and id=='T13':
        for m in masks2:m[y>415]=0
    if actor=='da-run-fa' and id=='T16':
        for m in masks2:m[y>350]=0
    if actor=='da-run-fa' and id=='C09':
        for m in masks2:m[y>381]=0
    if actor=='zheng-haonan' and id=='C06':
        for f,m in zip(data,masks2):
            b,g,r=cv.split(f.astype('int16'))
            stacks=(abs(x-face[0])<92)&(y>350)&(y<454)&((b>93)|(r>130))&(g-r<6)
            stacks=cv.morphologyEx(np.uint8(stacks),cv.MORPH_CLOSE,np.ones((6,6),np.uint8))
            for c in cv.findContours(stacks,cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)[0]:
                if cv.contourArea(c)>80:cv.drawContours(m,[c],-1,255,-1)
            m[y>478]=0
    if actor=='chen-yao' and id=='C03':
        for m in masks2:m[445:]=0
    boxes=np.array([cv.boundingRect(np.uint8(m>120)) for m in masks2])
    fx,fy,fh=face
    top=np.median(boxes[:,1])
    bottom=np.percentile(boxes[:,1]+boxes[:,3],95)
    span=max(fx-np.percentile(boxes[:,0],10),np.percentile(boxes[:,0]+boxes[:,2],90)-fx)
    scale=min(87/fh,180/span,411/(bottom-top),283/max(1,rail-top),132/max(1,bottom-rail))
    ty=min(439-scale*bottom,max(22-scale*top,307-scale*rail))
    if actor=='zheng-haonan' and id=='C02':
        # Printed roulette markings outside the central wager.
        for m in masks2:
            m[(y>rail+3)&(abs(x-fx)>71)]=0
            _,labels,stats,_=cv.connectedComponentsWithStats(np.uint8(m>90))
            m[stats[labels,cv.CC_STAT_AREA]<390]=0
    if bottom*scale+ty<289:ty=289-bottom*scale
    if actor=='yume' and id=='C09':
        scale=.76
        ty=-8.
    M=np.float32([[scale,0,192-scale*fx],[0,scale,ty]])
    duration=len(data)/24
    temp=p/'take.part.ogv'
    parts=''.join(f'[1:a]atrim=start={i/24}:duration={k/24},asetpts=PTS-STARTPTS[a{j}];' for j,(i,k) in enumerate(ranges))
    parts+=''.join(f'[a{j}]' for j in range(len(ranges)))+f'concat=n={len(ranges)}:v=0:a=1[a]'
    cmd=[ff,'-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s','768x448','-r','24','-i','-',
        '-i',str(master),'-filter_complex',parts,'-map','0:v','-map','[a]','-t',str(duration),'-c:v','libtheora',
        '-q:v','9','-pix_fmt','yuv420p','-c:a','libvorbis','-q:a','6','-ar','48000',str(temp)]
    previews=[]
    with sp.Popen(cmd,stdin=sp.PIPE) as proc:
        for j,(f,m) in enumerate(zip(data,masks2)):
            packed=assemble(f,m,M)
            proc.stdin.write(packed.tobytes())
            if j in np.linspace(3,len(data)-4,5,dtype=int):
                a=packed[:,384:]/255.
                previews.append(cv.resize(np.uint8(packed[:,:384]*a+plate*(1-a)),(192,224),interpolation=cv.INTER_AREA))
        proc.stdin.close()
        if proc.wait():raise ValueError('Encoding failed')
    streams=json.loads(run('ffprobe','-v','error','-count_packets','-show_entries','stream=duration,codec_name,nb_read_packets','-of','json',temp))['streams']
    assert [s['codec_name'] for s in streams]==['theora','vorbis'] and int(streams[0]['nb_read_packets'])==len(data) and abs(float(streams[1]['duration'])-duration)<.02
    cv.imwrite(str(p/'review.jpg'),np.hstack(previews))
    report=dict(rail=round(float(rail*scale+ty)),ranges=ranges,seconds=duration,coverage=round(coverage,3),height=round(float(scale*fh)),head=round(float(scale*top+ty)),bottom=round(float(scale*bottom+ty)))
    temp.replace(p/'take.ogv')
    (p/'review.json').write_text(json.dumps(report,indent=2))
    print(actor,id,report,flush=True)

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('names',nargs='*')
    parser.add_argument('--redo',action='store_true')
    parser.add_argument('--watch',action='store_true')
    args=parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        tool=Path(tmp)/'mask'
        sp.run(['swiftc','-O',Path(__file__).with_name('table-mask.swift'),'-o',tool],check=True)
        import time
        attempted=set()
        while True:
            for master in sorted(base.glob('production/*/table-v2/*/master.mp4')):
                p=master.parent
                if args.names and p.parents[1].name+'_'+p.name not in args.names:continue
                token=(p,master.stat().st_mtime_ns)
                if token in attempted or ((p/'review.json').exists() and not args.redo):continue
                attempted.add(token)
                try:process(p,tool)
                except Exception as e:print(p,'ERROR',e,flush=True)
            if not args.watch:break
            time.sleep(12)
