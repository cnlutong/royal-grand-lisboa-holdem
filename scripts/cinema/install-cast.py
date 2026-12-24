"""Install only the selected takes. No raw generations, keys or rejected media."""
import csv,json,shutil,filecmp
from pathlib import Path
root=Path(__file__).resolve().parents[2]
src=root/'docs/characters/cinema-v1'
client=root/'client-godot'
def read(path):return json.loads(path.read_text())
def copy(f,p):
 p.parent.mkdir(parents=True,exist_ok=True)
 if not p.exists() or not filecmp.cmp(f,p,shallow=False):shutil.copyfile(f,p)
actors=['zheng-haonan','shan-ya','chen-yao','da-run-fa','li-guorong']
cues=dict(zip('选中 入场 等待与思考 过牌 跟注 下注 加注 再加注 弃牌 全下 亮牌 小赢 大赢 史诗胜利 小输 大输 破产'.split(),'select sit think check call bet raise reraise fold allin reveal win1 win2 win3 lose biglose bust'.split()))
bank=read(src/'encore-bank.json')
catalog=list(csv.reader((src/'cast-complete.csv').open(encoding='utf-8-sig')))[1:]
manifest=client/'assets/voices/cast.json'
data=read(manifest) if manifest.exists() else {}
for cid,a in enumerate(actors):
 d=src/'production'/a
 dest=client/'assets/cast'/a
 char=data[str(cid)]=dict(slug=a,voices={},movies={},pools={},art={},sounds={})
 for line in bank[a]:
  k=line['id'];cue=cues[line['event']]
  rel=('zheng' if cid==0 else a)+'/'+k+'.wav'
  copy(src/line['file'],client/'assets/voices'/rel)
  char['voices'].setdefault(cue,[]).append(dict(f=rel,d=line['seconds'],t=line['text'],id=k))
 for row in catalog:
  if not row[0].startswith(a+'_'):continue
  k=row[2];kind=k[0];file=src/row[8]
  if kind=='V':continue
  if kind in 'SPM':
   f=d/'audio'/(k+'.wav') if kind=='M' else file
   assert f.suffix in ('.wav','.png')
   copy(f,dest/f'{k}{f.suffix}')
   char['sounds' if kind=='M' else 'art'][k]=row[4]
   continue
  folder=file.parent
  if cid==0 and k=='C03':
   spec=dict(seconds=2,voice='V34',music='B2',delay=13/30,tempo=1,path='res://assets/cast/zheng-haonan/C03.ogv')
  else:
   recipe=read(folder/'recipe.json');edit=read(folder/'edit.json')
   copy(folder/(k+'.ogv'),dest/(k+'.ogv'))
   spec=dict(seconds=edit['frames']/30,voice=recipe.get('voice') or '',music=recipe.get('music') or '',delay=edit.get('voice_ms',0)/1000,tempo=edit.get('voice_tempo',1),path='res://assets/cast/'+a+'/'+k+'.ogv')
  char['movies'][k]=spec
  char['pools'].setdefault(k[:3],[]).append(k)
 assert (len(char['movies']),len(char['art']),len(char['sounds']),sum(map(len,char['voices'].values())))==(66,17,6,120)
 assert all(len(char['pools'][k])==len(v) for k,v in read(src/'rotation-pools.json')['visual'][a].items() if k!='P01')
 print(cid,a,len(char['movies']))
(client/'assets/voices/cast.json').write_text(json.dumps(data,ensure_ascii=False,indent=1)+'\n')
