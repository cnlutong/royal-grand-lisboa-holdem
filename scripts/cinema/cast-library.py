"""Publish only assets that actually exist. No assets in client-godot are modified."""
from pathlib import Path
import csv,json,html
from collections import Counter
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
def read(p):return json.loads(p.read_text())
def write(p,x):p.write_text(json.dumps(x,ensure_ascii=False,indent=2)+'\n')
v=read(base/'voice-design.json')
cast=v['characters']
sheet=base/'assets.csv'
rows=list(csv.reader(sheet.open(encoding='utf-8-sig')))
assert len(rows)==566 and len(set(r[0] for r in rows))==566
home=(base/'index.html').read_text()
missing=[]
for n,(actor,c) in enumerate(cast.items(),1):
 if n==1:continue
 root=base/'production'/actor
 lines={l['id']:l['text'] for l in read(root/'dialogue.json')}
 count=0
 for row in rows[1:]:
  if not row[0].startswith(actor+'_'):continue
  id=row[2];kind=id[0];note='';ver='v01'
  if kind=='S':f=base/'standard'/actor/(id[1:]+'.png')
  elif kind=='P':f=root/'art'/(id+'.png')
  elif kind=='M':f=root/'audio'/(id+'.wav');ver='Sound 01'
  elif kind=='V':f=root/'voice-mimo-full'/(id+'.wav');ver='MiMo 01';note=lines[id]
  else:
   p=root/'motion'/id
   f=p/(id+'.mp4' if kind=='C' else 'clean.mp4')
   ver='888API H3 768P';note='由全下镜头短剪' if id=='T11' else '独立母片'
   if actor=='chen-yao' and id=='C02':note='全下首拍改剪为加注'
   if not (p/'edit.json').exists() or not (p/(id+'.ogv')).exists() or not f.exists():
    row[6:]=['待剪辑' if (p/'master.mp4').exists() else '待生成','','','']
    if id!='T11' and not (p/'master.mp4').exists():missing.append((actor,id,read(p/'recipe.json')['seconds']))
    continue
  if f.is_file() and f.stat().st_size>100:
   row[6:]=['补拍待审' if kind in 'DTC' and ((actor=='chen-yao' and id in ('C03','T11')) or (p/'take1').is_dir()) else '初稿待审',ver,str(f.relative_to(base)),note]
   if kind=='V':count+=1
  else:row[6:]=['待制作','','',note]
 c.update(provider=v['provider'],reference=f'production/{actor}/voice-mimo/design.wav',voice_status=f'已合成 {count}/60，待试听')
 anchor=f'<a href="production/{actor}/index.html">素材库与试听 ↗</a>'
 needle=f'<aside><a href="portraits/0{n}.png"><img src="portraits/0{n}.png" alt="{c["name"]}定妆"></a>'
 if anchor not in home:home=home.replace(needle,needle+'\n'+anchor)
 (root/'index.html').write_text(f'<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=../../review.html#{actor}"><a href="../../review.html#{actor}">{c["name"]} · 素材库</a>')
write(base/'voice-design.json',v)
for r in rows[1:]:
 if r[8]:assert (base/r[8]).exists(),r[0]
with sheet.open('w',encoding='utf-8-sig',newline='') as h:csv.writer(h,lineterminator='\n').writerows(rows)
if 'review.html' not in home:home=home.replace('<nav>', '<p><a href="review.html">五人素材审片室 ↗</a></p><nav>',1)
(base/'index.html').write_text(home)
page="""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>最后一排 · 五人审片室</title>
<style>
*{box-sizing:border-box}body{margin:0 auto;max-width:1460px;padding:36px 5%;font:15px/1.6 system-ui;color:#eee5d4;background:#091311}a,small,em{color:#d8b27e;text-decoration:none;font-style:normal}a:hover{text-decoration:underline}h1{font:500 38px Songti SC,serif;margin:12px 0}nav,aside{display:flex;flex-wrap:wrap;gap:8px;margin:18px 0}button{background:#122521;border:1px solid #2e433b;padding:9px 16px;color:#dfded1;font:inherit;cursor:pointer;border-radius:4px}button.on{color:#0a1815;background:#dfb77e}nav button{display:flex;gap:10px;align-items:center;text-align:left;flex:1;white-space:nowrap}nav img{width:44px;height:56px;object-fit:cover;object-position:50% 20%}main{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(320px,100%),1fr));gap:22px}article{padding:14px;background:#10201c;border-radius:6px;min-width:0}article img,video{width:100%;height:auto;max-height:430px;object-fit:contain;background:#08100d}audio{width:100%;height:34px}p{margin:8px 0}small{display:block;margin:4px 0}header{display:flex;flex-wrap:wrap;gap:20px;align-items:center}h2{font-size:18px;font-weight:500}summary{cursor:pointer}article a{margin-right:12px}nav button.on small{color:#283b33}
</style>
<header><a href="rotation.html">轮换增补 ↗</a><a href="index.html">人物设定</a><a href="all-in-review.mp4">全押连看 · 10 秒</a><a href="assets.csv">制作清单</a><a href="shot-language.md">镜头设计</a><a href="portraits-review.mp4">动态立绘对比</a><a href="table-review.mp4">牌桌动作对比</a><em id="total"></em></header><h1>最后一排　五人审片室</h1>
<nav></nav><aside></aside><h2></h2><main></main>
<script>
const rows=DATA, people=CAST, $=s=>document.querySelector(s),groups={C:'电影演出',D:'动态立绘',T:'牌桌动作',V:'普通话',M:'配乐与拟音',S:'标准设定',P:'立绘与海报',X:'待补素材'};
let actor=people.includes(location.hash.slice(1))?location.hash.slice(1):people[0],g='C';
$('#total').textContent=rows.filter(r=>r[8]).length+' / '+rows.length+' 项已有文件';
function btn(el,title,on,cb){let b=document.createElement('button');b.innerHTML=title;b.className=on?'on':'';b.onclick=cb;$(el).append(b)}
function show(){
for(let s of ['nav','aside','main'])$(s).replaceChildren();
for(let [n,a] of people.entries()){let all=rows.filter(r=>r[0].startsWith(a+'_'));btn('nav','<img src="portraits/0'+(n+1)+'.png"><div>'+all[0][1]+'<small>'+all.filter(r=>r[8]).length+' / 113</small></div>',actor===a,()=>{actor=a;location.hash=a;show()})}
let all=rows.filter(r=>r[0].startsWith(actor+'_')),dir='production/'+actor+'/';
for(let [k,t] of Object.entries(groups))btn('aside',t,g===k,()=>{g=k;show()});
$('h2').innerHTML=all[0][1]+'　'+groups[g]+(g==='V'&&all.filter(r=>r[2][0]==='V'&&r[8]).length===60?'　<a href="'+dir+'voice-mimo-full/index.html">连播试听 ↗</a>':'');
if(g==='X'&&all.every(r=>r[8]))$('main').textContent='本角色全部 113 项均已归档。';
for(let r of all.filter(r=>g==='X'?!r[8]:r[2][0]===g)){
 let [,,id,,event,spec,status,ver,f,note]=r,m=dir+'motion/'+id+'/',art=document.createElement('article');
 art.innerHTML='<small>'+id+'　'+status+'　'+ver+'</small><p>'+event+'　'+(g==='V'||note==='全下首拍改剪为加注'?note:'')+'</p>';
 if(f){
 if(f.endsWith('.png'))art.innerHTML+='<a href="'+f+'"><img loading="lazy" src="'+f+'"></a>';
 else if(f.endsWith('.wav'))art.innerHTML+='<audio controls preload="none" src="'+f+'"></audio>';
 else {
 const repeat=['D01','D02','D04','D05','T02','T04'].includes(id);
 art.innerHTML+='<video controls playsinline '+(repeat?'loop ':'')+(actor===people[0]?'preload="metadata"':'preload="none" poster="'+m+'poster.jpg"')+' src="'+f+'"></video>';
 if(repeat)art.innerHTML+='<small>循环预览</small>';
 }
 art.innerHTML+='<small>'+spec+'</small><a href="'+f+'">打开文件</a>';
 if(actor!==people[0]&&'DTC'.includes(g))art.innerHTML+='<a href="'+m+id+'.ogv">Godot</a>'+(id==='T11'?'':'<a href="'+m+'prompt.txt">分镜</a><a href="'+m+'master.mp4">母片</a>');
 }else{art.innerHTML+='<small>'+spec+'</small>';if('DTC'.includes(id[0])&&id!=='T11')art.innerHTML+='<a href="'+m+'prompt.txt">查看分镜</a>';if('DT'.includes(id[0])&&actor!==people[0]&&STILLS)art.innerHTML+='<a href="'+dir+'frames/'+id+'.png">静态参考</a>'}
 $('main').append(art)
}}
window.onhashchange=()=>{if(people.includes(location.hash.slice(1))){actor=location.hash.slice(1);show()}};
document.addEventListener('play',e=>document.querySelectorAll('audio,video').forEach(x=>{if(x!==e.target)x.pause()}),true);show()</script></html>"""
stills=all((base/'production'/a/'frames'/f'T{i:02}.png').exists() for a in list(cast)[1:] for i in range(1,17)) and all((base/'production'/a/'frames'/f'D{i:02}.png').exists() for a in list(cast)[1:] for i in range(1,6))
(base/'review.html').write_text(page.replace('STILLS',json.dumps(stills)).replace('CAST',json.dumps(list(cast))).replace('DATA',json.dumps(rows[1:],ensure_ascii=False)))
print(Counter(r[1] for r in rows[1:] if r[8]),'未取得母片',len(missing),'计费秒数',sum(x[2] for x in missing))
