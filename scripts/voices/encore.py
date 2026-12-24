from pathlib import Path
import json,re
d=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
rows=[x.split() for x in Path(__file__).with_suffix('.txt').read_text().splitlines()]
assert len(rows)==60 and all(len(r)==6 for r in rows)
for i,a in enumerate(json.loads((d/'voice-design.json').read_text())['characters']):
 p=d/'production'/a
 old=json.loads((p/'dialogue.json').read_text())
 tiers={x['event']:x['tier'] for x in old}
 def key(t):return re.sub(r'\W','',t)
 seen={key(l['text']) for l in old}
 lines=[]
 for n,row in enumerate(rows,61):
  event=row[0];text=row[i+1]
  if key(text) in seen:print(a,n,text)
  seen.add(key(text))
  persona=['低沉而温厚，重承诺，不摆架子','脆亮、略带沙哑，冲劲足，抢半拍','清冷细腻，尾音干净，自信从容','宽厚松弛，胸腔共鸣，带阅历','温润通透，节奏有弹性，真诚亲近'][i]
  direction=dict(全下='决断突然爆发，咬住重音，戛然而止',大赢='惊喜后开怀，笑意冲开尾音',大输='压住失落，呼吸一沉，最后几个字落下去',破产='疲惫而体面，向同伴告别',史诗胜利='从低到高，喜悦在最后爆发',小输='带一丝遗憾，服气',小赢='松了口气，含笑',入场='像向熟人打招呼',选中='直视听者，温和有底气').get(event,'自然报出动作，短促，不喊')
  lines.append(dict(id=f'V{n}',event=event,tier=tiers[event],text=text,style=persona+'，'+direction))
 if i>=2:
  for n,prefix in {87:'(坚决，压低嗓音)',88:'(突然爆发，大声喊)',96:'(惊喜，兴奋)',98:'(高兴地笑着说)',100:'(激动地大声喊)',101:'(豪迈，激昂)',106:'(失落，叹气)',109:'(强忍失落)',117:'(大声，坚定)',120:'(激动，兴奋地高喊)'}.items():lines[n-61]['prefix']=prefix
 changes=json.loads(Path(__file__).with_name('encore-edits.json').read_text()).get(a,{})
 for n,edit in changes.items():
  lines[int(n)-61].update(edit)
 (p/'encore.json').write_text(json.dumps(lines,ensure_ascii=False,indent=2)+'\n')
