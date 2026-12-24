"""Render the dealer layer without the HUD, using the shipped Theora clips."""
import runpy
from pathlib import Path
globals().update(runpy.run_path(str(Path(__file__).with_name('dealer-edit.py'))))
slots=read(assets/'voices/dealer-motion.json')
edge=(1-ramp((np.arange(432,dtype=np.float32)/1.8-148)/14))[:,None,None]
mask=(1-ramp((abs(np.arange(384,dtype=np.float32)/384-.5)-.35)/.14))[None,:,None]
def render(name,clips):
    args=[]
    cues=[]
    timeline=[]
    def gap(n):timeline.extend([(None,0)]*n)
    gap(12 if clips else 522)
    for k in clips:
        spec=slots[k]
        delay=round((len(timeline)/24+spec['delay'])*1000)
        args+=['-i',str(src/k/'line.wav')]
        cues.append(f'[{len(cues)+1}:a]adelay={delay}:all=1[a{len(cues)}]')
        n=round(spec['seconds']*24)
        timeline.extend((k,ramp(min(i,n-i)/3.36)) for i in range(n))
        gap(10)
    if cues:
        mix=''.join(f'[a{i}]' for i in range(len(cues)))+f'amix=inputs={len(cues)}:normalize=0,apad[out]'
        args+=['-filter_complex',';'.join(cues+[mix]),'-map','0:v','-map','[out]','-c:a','aac','-shortest']
    p=sp.Popen([ff,'-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s','768x432','-r','24','-i','-',*args,'-c:v','libx264','-preset','fast','-crf','17','-pix_fmt','yuv420p','-movflags','+faststart',str(src/(name+'.mp4'))],stdin=sp.PIPE)
    last=None
    for i,(k,t) in enumerate(timeline):
        if i%522==0:room=cv.VideoCapture(str(dest/'room.ogv'))
        ok,f=room.read()
        assert ok
        f=blend(plate,f,edge)
        if k:
            if k!=last:action=cv.VideoCapture(str(dest/(k+'.ogv')))
            ok,frame=action.read()
            assert ok,k
            f[:384,192:576]=blend(f[:384,192:576],frame,(1-ramp((np.arange(384,dtype=np.float32)/1.8-198)/13))[:,None,None]*mask*t)
        p.stdin.write(f.tobytes())
        last=k
    p.stdin.close()
    assert p.wait()==0
render('loop',[])
render('actions',slots)
