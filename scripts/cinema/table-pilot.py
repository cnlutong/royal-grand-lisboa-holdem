"""Conform Zheng's second small-bet take. Run with uv run --with opencv-python-headless."""
from pathlib import Path
import os, subprocess as sp
import cv2 as cv
import numpy as np

root = Path(__file__).resolve().parents[2]
base = root/'docs/characters/cinema-v1'
master = base/'production/zheng-haonan/table-pilot/take2/master.mp4'
out = root/'client-godot/assets/cast/zheng-haonan/table-small.ogv'
plate = cv.imread(str(base/'dealer/table-top.png'))
ff = os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
cv.setNumThreads(2)

def polygon(shape, points):
    m = np.zeros(shape[:2], np.uint8)
    cv.fillPoly(m, [np.int32(points)], 255)
    return m

# Only repair areas hidden by the dealer. Continue leather grain from adjacent
# rail, using its local curvature. Outside this patch the live room stays visible.
dealer = polygon(plate.shape, [(370,76),(396,41),(431,35),(461,41),(488,79),
    (486,128),(454,149),(513,175),(533,280),(505,291),(483,307),(367,307),
    (337,289),(311,277),(342,179),(399,149),(371,125)])
# Include the idle dealer's moving white sleeves and hair outside the outline.
dealer = cv.dilate(dealer,cv.getStructuringElement(cv.MORPH_ELLIPSE,(19,17)))
clean = plate.copy()
clean[:280] = cv.inpaint(plate[:280], dealer[:280], 5, cv.INPAINT_TELEA)
# Extend the empty leather chair into the gap exposed by the moving elbow.
clean[206:280,309:366] = plate[206:280,252:309][:,::-1]
for x in range(302,549):
    u = 535 + int((108-abs(x-426))*.75)
    dy = round((u-426)**2*.00022-(x-426)**2*.00022)
    clean[280:317,x] = plate[280+dy:317+dy,u]
cover = cv.GaussianBlur(dealer,(11,11),2)/255.
# Rotoscope at 896x512. Left sleeve follows the reach and return.
poses = {
    2:[332,323,314,294,286,290,311,337,354],
    14:[334,326,321,307,306,309,327,345,365],
    22:[337,332,329,326,325,329,343,357,374],
    29:[337,332,329,326,325,329,343,357,374],
    33:[337,332,329,324,322,326,343,357,374],
    37:[335,327,320,306,302,305,331,351,385],
    43:[333,323,312,290,289,301,341,373,389],
    49:[332,322,309,285,286,299,331,351,379]}
ys = [212,232,248,275,302,323,345,359,364]
outline = [(337,203),(361,195),(393,180),(400,176),(394,148),(391,111),
    (403,83),(426,61),(449,54),(470,62),(490,81),(500,110),(502,140),
    (487,181),(507,193),(535,202),(546,226),(550,256),(561,285),(567,311),
    (563,334),(541,349),(510,352),(494,337)]
def cut(frame, n):
    xs = [np.interp(n,list(poses),column) for column in zip(*poses.values())]
    wrist = [(xs[-1]+20,363),(xs[-1]+34,335)] if n<36 else [(xs[-1],335)]
    body = polygon(frame.shape, list(zip(xs,ys))+wrist+[(494,335)]+outline[::-1])
    y,x = np.indices(body.shape)
    b,g,r = cv.split(frame.astype(np.int16))
    # Keep both hands and the free pair of red chips after the release.
    skin = (r-b>33)&(r-g>13)&(r>68)
    hand = (x>331)&(x<525)&(y>319)&(y<401)
    red = (x>344)&(x<455)&(y>354)&(y<400)&((r-b>24)|(r>130))
    keep = ((skin&hand)|red).astype(np.uint8)*255
    keep = cv.morphologyEx(keep,cv.MORPH_CLOSE,np.ones((4,4),np.uint8))
    cv.drawContours(keep,cv.findContours(keep,cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)[0],-1,255,-1)
    keep[353:379,482:566] = 255
    # The horizontal grey rail behind the free wrist belongs to the source room.
    body[(y>=341)&(x>425)&(x<480)] = 0
    body[(y>=341)&(x>xs[6])&(x<xs[6]+26)&(r>36)&(r-b<22)] = 0
    body[(g-r>5)&(y>355)] = 0
    mask = cv.GaussianBlur(cv.max(body,keep),(5,5),1.0)
    # Align hair and rail with table-top.png, leaving the original felt clear.
    transform = np.float32([[.875,0,34],[0,.875,-7]])
    def place(a):
        return cv.warpAffine(a,transform,(852,480))
    alpha = place(mask)/255.
    subject = place(frame)
    shadow = cv.GaussianBlur(np.roll(alpha,4,0),(15,15),3)*.65
    shadow[:278] = 0
    under = 1-(1-cover)*(1-shadow)
    a = alpha + (1-alpha)*under
    rgb = subject*alpha[:,:,None]+clean*((1-alpha)*cover*(1-shadow))[:,:,None]
    rgb /= np.maximum(.001,a[:,:,None])
    # Store a monochrome matte beside the color frame in a single decoder.
    crop = np.s_[:384,234:618]
    matte = cv.cvtColor(np.uint8(255*a[crop]),cv.COLOR_GRAY2BGR)
    return np.hstack((np.uint8(np.clip(rgb[crop],0,255)),matte))

if __name__ == '__main__':
    cap = cv.VideoCapture(str(master))
    assert abs(cap.get(cv.CAP_PROP_FPS)-24)<.01
    cap.set(cv.CAP_PROP_POS_FRAMES,2)
    temp = out.with_suffix('.part.ogv')
    cmd = [ff,'-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s','768x384','-r','24','-i','-',
        '-ss','0.083333','-i',str(master),'-map','0:v','-map','1:a','-t','2','-c:v','libtheora',
        '-q:v','10','-pix_fmt','yuv420p','-c:a','libvorbis','-q:a','6','-ar','48000',str(temp)]
    with sp.Popen(cmd,stdin=sp.PIPE) as proc:
        for i in range(2,50):
            ok,f = cap.read()
            assert ok
            proc.stdin.write(cut(cv.resize(f,(896,512),interpolation=cv.INTER_AREA),i).tobytes())
        proc.stdin.close()
        assert proc.wait()==0
    temp.replace(out)
