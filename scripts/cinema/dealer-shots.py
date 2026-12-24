"""Plan upper-table plates from the live table and Lisa's licensed project bank."""
import json,re,subprocess
from pathlib import Path
root=Path(__file__).resolve().parents[2]
assets=root/'client-godot/assets'
dest=root/'docs/characters/cinema-v1/dealer'
dest.mkdir(exist_ok=True)
voices=json.loads((assets/'voices/manifest.json').read_text())['chars']['99']
shots={
'idle_a':(None,'荷官低头看牌，胸肩轻微呼吸，慢眨眼，指尖轻轻理齐牌叠后复位。右侧远处侍者缓缓侧身，左边宾客低头交谈。'),
'idle_b':(None,'荷官眼睛轻轻扫向左侧来客，嘴角浮现一点笑意，再回看手中牌，肩膀放松。左侧宾客小幅抬手交谈，远处侍者点头。'),
'idle_c':(None,'荷官慢慢抬眼看向桌前，短暂停留，眨眼后低头回到最初姿势，双手始终托住整副牌。右侧两位客人转头交谈，吊灯散景轻柔闪动。'),
'deal_a':(0,'荷官目光跟随手指，左手稳住牌叠，右手拇指推出顶牌，食中指夹住一张牌背朝上的牌，沿桌沿向画面左下方发出，右手迅速收回。'),
'deal_b':(2,'荷官抬眼微笑示意开局，右手从牌叠顶部抽出一张牌，手腕轻快一转，朝画面右下角沿桌面发出一张背面朝上的牌，手掌收回。'),
'flop_a':(0,'荷官略微前倾，右手将三张紧贴的牌背在桌沿处轻轻错开成小扇形，沿桌面向正前方送出，抬眼示意。'),
'flop_b':(2,'荷官低头以右手指腹沿牌堆上沿滑动，取出背面向上的小叠牌，一气呵成横向扫开送出，收手示意看桌面。'),
'turn_a':(0,'荷官右手捏起最上一张牌的一角，顺着牌桌轻推单张牌向前，指尖稍停，目光转到桌面中央。'),
'turn_b':(2,'荷官指尖轻敲牌背，凝视牌桌，再用右手平移最上面单张牌到一旁，干脆松手后抬眉示意。'),
'river_a':(0,'荷官抬眼屏息半拍，右手缓缓抽出最后一张牌贴着桌沿送出，眼神从牌背移向来客，轻轻点头。'),
'river_b':(1,'荷官低头，单张牌背在右手指尖停顿一瞬，目光挑向桌前，手腕下压将牌背朝上送向画面右下，再平静收手。'),
'win_a':(1,'荷官左手持牌，右手向桌面前方摊开手掌，点头微笑致意恭喜胜者，手指再收回牌叠。'),
'split_a':(0,'荷官一手持牌，另一手掌心朝上，左右各示意一次，表示平分，点头后回正。'),
'wink_a':(0,'荷官抬眼看向镜头，俏皮地眨一下单眼，带笑低头，牌叠原地不动。'),
'wink_b':(3,'荷官抬眼温柔一笑，头稍微向右倾，轻轻颔首致意，再低头望向牌叠。')}
anchor=dest/'table-top.png'
if not anchor.exists():
 subprocess.run(['ffmpeg','-v','error','-i',str(assets/'cinema/table.png'),'-vf','crop=852:480:0:0','-frames:v','1',str(anchor)],check=True)
for k,(idx,action) in shots.items():
 p=dest/k
 if (p/'master.mp4').is_file() or (root/'docs/private'/f'888-dealer-{k}.task').exists():continue
 p.mkdir(exist_ok=True)
 cue=k.split('_')[0]
 seconds=8 if idx is None else 4
 line=voices[cue][idx] if idx is not None else None
 text=re.sub(r'^\([^)]*\)','',line['t']) if line else ''
 if line:
  subprocess.run(['ffmpeg','-v','error','-y','-i',str(assets/'voices'/line['f']),'-c:a','pcm_s16le',str(p/'line.wav')],check=True)
 prompt=f'{seconds}秒，16:9横屏固定机位单镜头。图一为首帧和最后一帧，严格锁定图中成年女荷官的面孔、盘发、白衬衣黑马甲领结、打光、绿色牌桌和皮革桌沿。位置和大小保持一致，桌沿绝对静止。金色澳门复古大厅，暖色散景，原画电影质感。'+action
 prompt+=('0.35秒开始伴随动作按参考录音只说一次普通话“'+text+'”，口型准确。主手势在前1.6秒完成，2.5秒前回到首帧位置，双手在正中持牌，背景宾客轻微自然活动。' if line else '全程闭口安静无对白，背景有生命力但虚焦。动作节奏缓慢错开，末尾所有人自然回到首帧的姿势和位置，可无缝循环。')
 prompt+='禁止推拉摇移、切镜、物体凭空出现、露出扑克牌正面、点数、花色、字幕文字、水印、音乐或额外音效。'
 (p/'prompt.txt').write_text(prompt)
 (p/'recipe.json').write_text(json.dumps(dict(id=k,event=cue,variant=idx,seconds=seconds,text=text),ensure_ascii=False,indent=2))
(dest/'shots.json').write_text(json.dumps(list(shots),indent=2))
