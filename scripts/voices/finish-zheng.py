"""Trim MiMo studio WAVs, export dialogue clips and write the playback manifest."""
import array, json, math, subprocess, sys, wave
from pathlib import Path
base = Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1/production'
slug=next((x for x in sys.argv[1:] if not x.startswith('--')), 'zheng-haonan')
actors=json.loads((base.parent/'voice-design.json').read_text())['characters']
if slug not in actors: sys.exit('Unknown actor')
base=base/slug
encore='--encore' in sys.argv
out = base/('voice-encore' if encore else 'voice-mimo-full')
rate = 24000
step = rate//100
lines = json.loads((base/('encore.json' if encore else 'dialogue.json')).read_text())
def save(path, pcm):
    with wave.open(str(path),'wb') as f:
        f.setparams((1,2,rate,0,'NONE','NONE'))
        f.writeframes(pcm.tobytes())

def process(line):
    name = line['id']
    short = line['tier']=='日常'
    with wave.open(str(out/'raw'/(name+'.wav'))) as f:
        assert (f.getframerate(),f.getsampwidth(),f.getnchannels())==(rate,2,1)
        data = array.array('h',f.readframes(f.getnframes()))
    if 'cut' in line:
        a,b=line['cut']
        data=data[round(rate*a):round(rate*b)]
    rms = [math.sqrt(sum(v*v for v in data[i:i+step])/step) for i in range(0,len(data),step)]
    voiced = [i for i,v in enumerate(rms) if v>max(16,max(rms)*.012)]
    if not voiced: raise ValueError(name+' silent')
    start = max(0, voiced[0]-5)
    tail = min(len(rms),voiced[-1]+10)
    pcm = array.array('h')
    # Only reduce continuous quiet gaps. Keep dramatic beats for major events.
    gap = 14 if short else 28 if line['tier']=='场景' else 40
    last=start
    for a,b in zip(voiced,voiced[1:]):
        if b-a>gap+5:
            pcm.extend(data[last*step:(a+gap//2)*step])
            last=b-gap//2
    pcm.extend(data[last*step:tail*step])
    speed = min(1.12,len(pcm)/rate/1.05) if short else 1
    if speed>1.01:
        fmt=['-f','s16le','-ac','1','-ar',str(rate)]
        pcm=array.array('h',subprocess.check_output(['ffmpeg','-v','error',*fmt,'-i','pipe:0','-af',f'atempo={speed}',*fmt,'pipe:1'],input=pcm.tobytes()))
    peak=max(abs(i) for i in pcm)
    gain=min(4,28000/peak,(4800 if short else 5700)/max(rms))
    for j,x in enumerate(pcm):
        pcm[j]=round(x*gain*min(1,j/120,(len(pcm)-1-j)/300))
    save(out/(name+'.wav'),pcm)
    return dict(id=name,event=line['event'],tier=line['tier'],text=line['text'],seconds=round(len(pcm)/rate,3),file=name+'.wav')

clips=[]
for line in lines:
    if (out/'raw'/(line['id']+'.wav')).exists():
        clips.append(process(line))
if len(clips)==60:
    (out/'manifest.json').write_text(json.dumps(clips,ensure_ascii=False,indent=2)+'\n')
elif '--partial' not in sys.argv:
    sys.exit('Incomplete batch')
print(' '.join(f"{c['id']}={c['seconds']}" for c in clips))
if len(clips)!=60:
    sys.exit(0)

def playlist(name, picks, pause):
    result=array.array('h')
    for line in picks:
        with wave.open(str(out/line['file'])) as f:
            if result:result.extend(array.array('h',[0])*int(pause*rate))
            result.frombytes(f.readframes(f.getnframes()))
    save(out/(name+'.wav'),result)
    subprocess.run(['ffmpeg','-v','error','-y','-i',str(out/(name+'.wav')),'-codec:a','libmp3lame','-q:a','2',str(out/(name+'.mp3'))],check=True)
playlist('all',clips,.48)
playlist('preview',[clips[i-1] for i in [2,11,15,23,30,36,49,55,60]],.50)
# Build a file:// friendly listening page with no network or server dependency.
from html import escape
cards=[]
for clip,line in zip(clips,lines):
    cards.append(f"""<article data-tier="{clip['tier']}"><small>{line['id']}　{line['event']}　·　{clip['seconds']:.2f} s</small>
    <h3>{escape(line['text'])}</h3><audio controls preload="none" src="{clip['file']}"></audio>
    <details><summary>表演与神态</summary>{escape(line['style'])}</details></article>""")
page="""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>郑浩南 · 普通话录音室</title>
<style>
*{box-sizing:border-box}body{max-width:1180px;margin:32px auto;background:#091310;color:#f1e7d2;padding:0 20px;font:16px/1.6 "PingFang SC",sans-serif}header{display:flex;align-items:center;gap:26px}img{width:128px;border-radius:4px}small,summary,a{color:#dcb371}a{margin-right:20px;text-decoration:none}h1{font:600 36px "Songti SC",serif;margin:8px 0}h3{margin:8px 0;font-weight:500;min-height:54px;font-size:17px}nav{display:flex;gap:8px;flex-wrap:wrap;margin:24px 0}button{cursor:pointer;background:#152b22;color:inherit;padding:8px 14px;border:1px solid #536459;font:inherit}button.on{color:#121e17;background:#dcb371}main{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:26px}article{border-top:1px solid #544b39;padding-top:16px}article.now{border-color:#f9ae3e}audio{width:100%;height:38px}details{font-size:14px;color:#b5c5b7}summary{cursor:pointer}footer{margin:40px 0} @media(max-width:850px){main{grid-template-columns:repeat(2,minmax(0,1fr))}}@media(max-width:580px){main{grid-template-columns:1fr}h3{min-height:0}img{width:80px}h1{font-size:26px}body{margin-top:20px}header{gap:14px}button{font-size:14px}}</style>
<header><img src="../art/P03.png" alt="郑浩南"><div><small>侠肝义胆　/　MiMo 2.5</small><h1>郑浩南 · 普通话</h1>
<p>60 条对白　·　17 个事件</p><a href="preview.mp3">精选试听</a><a href="all.mp3">完整连听</a></div></header>
<nav><button class="on">全部</button><button>日常</button><button>高光</button><button>场景</button><button id="sequence">按顺序播放</button></nav>
<main>CARDS</main><footer><a href="../index.html">人物素材库</a><a href="manifest.json">音频清单</a><a href="../performance.html">早期试音</a></footer>
<script>
const cards=[...document.querySelectorAll('article')],seq=document.querySelector('#sequence');
let playing,continuous=false;
function reset(){continuous=false;seq.textContent='按顺序播放';if(playing){playing.pause();playing.currentTime=0}}
function play(c){if(!c){reset();return}const a=c.querySelector('audio');a.currentTime=0;a.play().catch(reset)}
seq.onclick=()=>{if(continuous){reset();return}continuous=true;seq.textContent='停止连播';play(cards.find(c=>!c.hidden))};
document.querySelectorAll('button:not(#sequence)').forEach(b=>b.onclick=()=>{reset();document.querySelector('.on').classList.remove('on');b.classList.add('on');for(const c of cards)c.hidden=b.textContent!=='全部'&&c.dataset.tier!==b.textContent});
cards.forEach((c,i)=>{const a=c.querySelector('audio');a.onplay=()=>{if(playing&&playing!==a)playing.pause();playing=a;c.classList.add('now')};a.onpause=()=>c.classList.remove('now');a.onended=()=>{if(continuous)play(cards.slice(i+1).find(x=>!x.hidden))}});
</script></html>"""
if slug!='zheng-haonan':page=page.replace('郑浩南',actors[slug]['name']).replace('侠肝义胆',dict(zip(list(actors)[1:],['义薄云天','一世风华','纵横四海','香江明月']))[slug]).replace('<a href="../performance.html">早期试音</a>','')
if encore:page=page.replace('普通话录音室','增补录音室').replace('V01','V61').replace('V60','V120')
(out/'index.html').write_text(page.replace('CARDS','\n'.join(cards)))
