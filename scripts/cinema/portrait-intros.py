"""Prepare the first-frame plates and original MiMo lines for 4s H3 takes."""
from pathlib import Path
import argparse,json,subprocess
ROOT=Path(__file__).resolve().parents[2]
ASSETS=ROOT/'client-godot/assets'
PROD=ROOT/'docs/characters/cinema-v1/production'
cast=json.loads((ASSETS/'voices/cast.json').read_text())
parser=argparse.ArgumentParser()
parser.add_argument('--actor')
actor_filter=parser.parse_args().actor
if actor_filter:
 cast={k:v for k,v in cast.items() if v['slug']==actor_filter}
 if len(cast)!=1:parser.error('Unknown actor')

actions={
'zheng-haonan':[('V02','手臂靠车不动，目光坚定，眉心松开，轻轻点头安抚'),('V61','身体保持侧向，视线先移向镜头，再压低下巴，眼里有承诺'),('V03','双手保持原位，重心微微前移，侧一下头示意跟上')],
'shan-ya':[('V62','黑色窄墨镜不动，肩膀先提一下，迅速挑下巴，嘴角扬起'),('V114','手指轻轻提正墨镜一毫米，收起笑意，坚定点头，墨镜保持遮眼'),('V03','上身微微前倾，抬一下下巴，爽快一笑，双脚扎稳不移动')],
'chen-yao':[('V02','视线轻轻抬向来客，嘴角浅笑，礼貌地低头致意'),('V61','手搭帘边保持，眼神从侧面看向镜头，眉梢轻抬，露出含蓄微笑'),('V01','手臂贴身，头轻轻侧倾，优雅颔首，不迈步，裙摆静止')],
'da-run-fa':[('V114','戴稳墨镜，轻抬下巴迎客，笑纹舒展开来'),('V02','手中道具不变，身体微微后靠，嘴角露出熟稔笑意，向镜头颔首'),('V03','双手保持插袋，肩膀放松，歪头微笑，随和地点头')],
'li-guorong':[('V62','笑着侧头倾听半拍，随后轻点头答应，眼睛弯起'),('V03','双手留在身前，麦克风固定，轻吸气，眼里亮起来，带笑说话而不唱歌'),('V01','双手不动，脚步固定，笑着上身小幅欠身向观众致意')]
}
def prepare():
 for a in cast.values():
  slug=a['slug']
  keys=['P01','P01B','P02']
  source=PROD/slug/'portrait-directions.json'
  if source.exists():
   choices=json.loads(source.read_text())
   actions[slug]=[(choices[k]['voice'],choices[k]['gesture']) for k in keys]
  if slug not in actions:
   if actor_filter:raise ValueError('Missing '+str(source))
   continue
  if any(not g.strip() or v not in {l['id'] for l in a['voices']['select']} for v,g in actions[slug]):raise ValueError('Check '+str(source))
  if len({v for v,g in actions[slug]})!=3 or len({g for v,g in actions[slug]})!=3:raise ValueError(slug)
  for k,(voice,gesture) in zip(keys,actions[slug]):
   p=PROD/slug/'portraits'/k
   if (p/'master.mp4').exists() or (ROOT/'docs/private'/f'888-{slug}-portrait-{k}.task').exists():continue
   p.mkdir(parents=True,exist_ok=True)
   line=next(l for l in a['voices']['select'] if l['id']==voice)
   for source,opts,out in [(ASSETS/'cast'/slug/(k+'.png'),['-vf','crop=ih*9/16:ih:(iw-ow)/2:0,scale=768:1366:flags=lanczos,setsar=1','-frames:v','1'],'anchor.png'),(ASSETS/'voices'/line['f'],['-c:a','pcm_s16le'],'line.wav')]:
    subprocess.run(['ffmpeg','-v','error','-y','-i',str(source),*opts,str(p/out)],check=True)
   prompt=('4秒竖屏9:16，单镜头锁定三脚架。图一就是精确首帧与尾帧。严格复刻画面所有像素布局、人物脸型、比例、发型、服饰、配饰和背景灯光，保持同一幅九十年代港片风格立绘的细腻质感。'
    '全程保持图一景别，头顶、眼睛、双肩和身体在原画坐标，禁止任何镜头移动、推拉、裁切或重新构图。'
    +('全身从头到鞋始终完整可见。' if k=='P02' else '')+
    '0至0.35秒保持原姿。0.35秒起严格跟随参考音频用'+a.get('language','普通话')+'只说一次“'+line['t']+'”，嘴唇开合逐字同步。'+gesture+
    '。动作细腻而清楚，不夸大位移。第3秒闭口，3.6秒前完全回到第一帧的姿势、视线与表情，最后0.4秒静止。背景完全静止。不要额外人物、物件、音乐、字样、水印、切镜。')
   (p/'prompt.txt').write_text(prompt)
   (p/'recipe.json').write_text(json.dumps(dict(actor=slug,art=k,voice=voice,text=line['t'],music='M02' if k=='P02' else 'M01',delay=.35,seconds=4,model='ME-MiniMax-H3-768P'),ensure_ascii=False,indent=2))
if __name__=='__main__':prepare()
