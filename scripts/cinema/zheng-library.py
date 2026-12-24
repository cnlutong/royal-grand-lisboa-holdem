"""Publish media previews and check the character's 113 inventory entries locally."""
from pathlib import Path
import csv,io,json,subprocess as sp,tempfile,os,sys,re,zipfile
root=Path(__file__).resolve().parents[2]
base=root/'docs/characters/cinema-v1'
z=base/'production/zheng-haonan'
m=z/'motion'
csvfile=base/'assets.csv'
rows=list(csv.reader(io.StringIO(csvfile.read_text(encoding='utf-8-sig'))))
items=[r for r in rows if r[0].startswith('zheng-haonan_')]
assert len(items)==len(set(r[2] for r in items))==113
movies=[]
for r in sorted(items,key=lambda r:r[2]):
 id=r[2]
 if id[0] not in 'CDT':continue
 d=m/id
 if id=='C03':
  preview=base/r[8];label='游戏定稿';note='B2 原版，已接入游戏。'
  clip=dict(frames=60,voice_ms=433,voice='V34',music='M03 + M06',loop=False)
  runtime=root/'client-godot/assets/cast/zheng-haonan/C03.ogv'
  score=preview.parent/'score.wav'
  clean=preview.parent/'clean.mp4'
 else:
  e=json.loads((d/'edit.json').read_text())
  a=json.loads((d/'recipe.json').read_text())
  clip=dict(frames=e['frames'],voice_ms=e['voice_ms'] if a['voice'] else None,voice=a['voice'],music=a['music'],loop=a['loop'])
  preview=d/e['preview'];runtime=d/(id+'.ogv');score=d/'score.wav';clean=d/'clean.mp4'
  label='独立母片';note='H3 独立镜头。'
  if e['source'].endswith('alternate.mp4'):
   label='共用补剪';note=json.loads((d/'alternate.json').read_text())['note']
  if id=='T11':label='B2 短剪';note='全下的短动作替代，与 C03 互斥。'
  if id=='T09' and e['source'].endswith('insert.mp4'):note='新拍抬眼接 A 版推筹特写，避开错误道具。'
  if id=='D05' and e.get('reverse_return'):note='抬头后回落，往返循环。'
  if id=='T12':note='只展示翻腕至牌边，公开时由客户端接真实牌面。'
  if id=='T14':note='裁去母片中固定点数的牌。'
  r[6:10]=[label+'，待审','v02',str(preview.relative_to(base)),note]
 assert all(p.exists() for p in (preview,runtime,clean))
 movies.append(dict(id=id,title=r[4],label=label,note=note,preview=str(preview.relative_to(z)),runtime=str(runtime.relative_to(root)),clean=str(clean.relative_to(z)),score=str(score.relative_to(z)) if score.exists() else None,**clip))
for r in items:
 f=base/r[8]
 assert f.is_file() and f.stat().st_size>0,(r[2],f)
 if r[2][0] not in 'CDT':
  sp.run(['ffmpeg','-v','error','-xerror','-i',f,'-f','null','-'],check=True)
assert len(movies)==31
(m/'manifest.json').write_text(json.dumps(movies,ensure_ascii=False,indent=2)+'\n')
buf=io.StringIO();csv.writer(buf,lineterminator='\n').writerows(rows)
csvfile.write_text(buf.getvalue(),encoding='utf-8-sig')
print('113 entries, 31 movies',flush=True)
if '--reel' in sys.argv:
 ff=os.getenv('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
 font=root/'client-godot/assets/fonts/NotoSansSC-Bold.otf'
 with tempfile.TemporaryDirectory() as tmp:
  t=Path(tmp);music_t=0;files=[]
  for i,v in enumerate(movies):
   id=v['id'];part=t/(id+'.mkv');files.append("file '"+part.name+"'")
   dur=v['frames']/30
   graph="scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:810:(ow-iw)/2:(720-ih)/2:color=0x081411,setsar=1,drawbox=x=44:y=749:w=4:h=33:color=0xd4aa6d:t=fill"
   for x,size,color,text in [(65,28,'dfb979',id),(155,29,'fff3dd',v['title']),(925,23,'dfb979',v['label']),(1125,22,'dbd9cc',f"{dur:.2f} s")]:
    graph+=f",drawtext=fontfile={font}:text='{text}':fontsize={size}:fontcolor=0x{color}:x={x}:y=766-text_h/2"
   ins=['-i',z/v['preview']]
   if id[0]=='C':audio=['-map','0:a']
   else:
    ins+=['-stream_loop','-1','-ss',str(music_t%48),'-i',z/'audio/M01.wav'];music_t+=dur
    audio=['-map','1:a','-af','volume=-10dB'+(f',afade=out:st={dur-.55}:d=0.55' if id=='T16' else '')]
   sp.run([ff,'-v','error','-y',*ins,'-map','0:v',*audio,'-vf',graph,'-t',str(dur),'-r','30','-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','-c:a','pcm_s16le','-ar','48000','-ac','2',part],check=True)
  (t/'parts.txt').write_text('\n'.join(files))
  sp.run([ff,'-v','error','-y','-f','concat','-safe','0','-i',t/'parts.txt','-c:v','copy','-c:a','aac','-b:a','192k','-movflags','+faststart',m/'review.mp4'],check=True)
page="""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>郑浩南 · 动作审片</title><style>
*{box-sizing:border-box}body{margin:0 auto;width:min(1240px,93%);background:#091513;color:#f2e7d0;font:15px/1.65 system-ui}a{color:#eac788;text-decoration:none}a:hover{text-decoration:underline}header{padding:42px 0 24px}h1,h2{font:600 36px/1.3 "Songti SC",serif;margin:12px 0;letter-spacing:3px}h2{font-size:26px;margin-top:45px}small,em{font:13px system-ui;color:#dab477}p{color:#a7bab1;margin:7px 0}nav{display:flex;flex-wrap:wrap;gap:12px;padding:12px 0;border-block:1px solid #405249}button{background:none;color:#b8c5bd;border:1px solid #456057;border-radius:4px;padding:7px 14px;cursor:pointer}button.on{color:#0a1a15;background:#edce95}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,285px),1fr));gap:32px 18px}#C main{grid-template-columns:repeat(auto-fit,minmax(min(100%,440px),1fr))}video{width:100%;display:block;background:#030a09;aspect-ratio:1;object-fit:contain;margin-bottom:12px}#C video{aspect-ratio:16/9}#D video{aspect-ratio:3/4}b{font-size:18px}em{float:right;padding-top:5px}article p{font-size:14px}article a{font-size:13px;margin-right:14px}footer{margin:45px 0;padding-top:15px;border-top:1px solid #485b50}
</style><header><a href="../index.html">← 郑浩南素材库</a><h1>郑浩南　<small>侠肝义胆　/　31 段</small></h1>
<a href="review.mp4">▶ 连播审片</a>　<a href="#C">电影演出</a>　<a href="#D">动态立绘</a>　<a href="#T">牌桌动作</a>　<a href="manifest.json">运行清单</a>
<p>@@SUMMARY@@立绘和牌桌动作单独播放时无声。</p></header>
<nav><button class="on" data-mode="all">全部 31</button><button data-mode="new">独立母片 14</button><button data-mode="alt">共用补剪 15</button><button data-mode="b2">B2 系列 2</button><button id="slow">半速审片</button></nav>"""
for group,name in [('C','电影演出'),('D','动态立绘'),('T','牌桌动作')]:
 page+=f'<section id="{group}"><h2>{name}</h2><main>'
 for v in movies:
  id=v['id']
  if id[0]!=group:continue
  kind={'独立母片':'new','共用补剪':'alt'}.get(v['label'],'b2')
  poster=id+'/poster.jpg' if id!='C03' else '../frames/C03.png'
  loop='loop' if v['loop'] else ''
  page+=f"""<article data-kind="{kind}"><video playsinline controls {loop} preload="none" poster="{poster}" src="../{v['preview']}"></video><em>{v['label']}</em><b>{id}　{v['title']}</b><p>{v['frames']/30:.2f} 秒　{v['frames']} 帧　{'循环' if loop else v['voice'] or ''}</p><p>{v['note']}</p><a href="../{v['preview']}">成片</a><a href="../frames/{id}.png">静帧</a>"""
  if kind=='b2':page+='<a href="../c03/performance/h3-motion/prompt.txt">B2 提示词</a>'
  else:page+=f'<a href="{id}/prompt.txt">提示词</a>'
  if kind=='alt':page+=f'<a href="{id}/alternate.json">补剪来源</a>'
  if id!='C03':page+=f'<a href="{id}/{id}.ogv">Godot</a>'
  page+='</article>'
 page+='</main></section>'
page+="""<footer>角色制作　/　01　　<a href="../../../shot-language.md">镜头设计</a></footer>
<script>
const videos=[...document.querySelectorAll('video')];
videos.forEach(v=>v.onplay=()=>videos.forEach(other=>{if(other!==v)other.pause()}));
document.querySelectorAll('[data-mode]').forEach(b=>b.onclick=()=>{
document.querySelectorAll('[data-mode]').forEach(x=>x.classList.toggle('on',x===b));
document.querySelectorAll('article').forEach(a=>{a.hidden=b.dataset.mode!=='all'&&a.dataset.kind!==b.dataset.mode;if(a.hidden)a.querySelector('video').pause()});
document.querySelectorAll('section').forEach(s=>s.hidden=!s.querySelector('article:not([hidden])'))});
const slow=document.querySelector('#slow');slow.onclick=()=>{let on=slow.classList.toggle('on');videos.forEach(v=>v.defaultPlaybackRate=v.playbackRate=on ? 0.5 : 1)};
</script></html>"""
count=sum(v['label']=='独立母片' for v in movies)
intro=f'{count} 段新拍，另有 B2 定稿和短剪。'
if count<29:
 intro+=f'还有 {29-count} 段共用补剪，原提示词供重拍。'
else:
 page=page.replace('<button data-mode="alt">共用补剪 15</button>','')
page=page.replace('@@SUMMARY@@',intro).replace('独立母片 14',f'独立母片 {count}').replace('共用补剪 15',f'共用补剪 {29-count}')
(m/'index.html').write_text(page)
if '--zip' in sys.argv:
 out=Path(sys.argv[sys.argv.index('--zip')+1])
 files={base/'shot-language.md',base/'h3-production.md',m/'index.html',m/'review.mp4',m/'manifest.json',m/'README.md',z/'index.html'}
 files.update(base/r[8] for r in items)
 for v in movies:
  id=v['id']
  files.update([root/v['runtime'],z/v['clean'],z/'frames'/(id+'.png')])
  if v['score']:files.add(z/v['score'])
  for f in ['edit.json','recipe.json','prompt.txt','poster.jpg']+(['alternate.json'] if v['label']=='共用补剪' else []):
   if (m/id/f).exists():files.add(m/id/f)
 for f in ['c03/performance/h3-motion/prompt.txt','c03/performance/h3-motion/compare.mp4','c03/performance/h3-motion/zheng-allin-h3-motion.mp4','voice-mimo-full/manifest.json']:
  files.add(z/f)
 files.update((z/'audio').glob('M??.mp3'))
 import posixpath
 with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED,compresslevel=2) as arc:
  for f in sorted(files):
   name=str(f.relative_to(root))
   if f==z/'index.html':
    arc.writestr(name,re.sub(r'<a href="(?:voice-mimo-full/index|performance|compare).html">[^<]*</a>','',f.read_text()))
   else:arc.write(f,name)
  buf=io.StringIO();csv.writer(buf).writerows([rows[0],*items])
  arc.writestr('docs/characters/cinema-v1/zheng.csv',buf.getvalue().encode('utf-8-sig'))
  arc.writestr('README.txt','郑浩南 · 侠肝义胆\n解压后打开 docs/characters/cinema-v1/production/zheng-haonan/index.html。动态演出见同目录 motion/index.html。母片及制作脚本保留在项目中。')
 with zipfile.ZipFile(out) as arc:
  assert arc.testzip() is None
  for f in arc.namelist():
   if f.endswith('.html'):
    for x in re.findall('(?:src|href|poster)="([^"]+)"',arc.read(f).decode()):
     if not x.startswith('#'):assert posixpath.normpath(posixpath.join(posixpath.dirname(f),x)) in arc.namelist(),x
  print('Verified',len(arc.namelist()),'files')
