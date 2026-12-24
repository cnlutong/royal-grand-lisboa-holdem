"""Combine the entire approved scope in a separate catalog. Preserve the 565 base rows."""
from pathlib import Path
import csv,json,collections
base=Path(__file__).resolve().parents[2]/'docs/characters/cinema-v1'
def read(p):return json.loads((base/p).read_text())
def csvread(p):return list(csv.reader((base/p).open(encoding='utf-8-sig')))
head,*records=csvread('assets.csv')
actors=read('voice-design.json')['characters']
types={r[2][0]:r[3] for r in records}
variants=csvread('variants.csv')[1:]
for a,name,event,label,k,path,ogv,spec,prompt in variants:
 records.append([a+'_'+k,name,k,types[k[0]],label,spec,'待实机验收','H3 768P' if ogv else 'P01B',path,prompt])
for a,name,k,event,tier,text,seconds,path,style in csvread('encore.csv')[1:]:
 if int(k[1:])>60:records.append([a+'_'+k,name,k,types['V'],event,seconds+' 秒','待听审','MiMo 2.5',path,text])
assert len(records)==len({r[0] for r in records})==1045
assert all((base/r[8]).is_file() and (base/r[8]).stat().st_size>0 for r in records)
for actor in actors:
 group=[r for r in records if r[0].startswith(actor+'_')]
 counts=collections.Counter(r[2][0] for r in group)
 print(actor,counts)
 assert counts==dict(S=8,P=9,D=9,T=28,C=29,V=120,M=6)
with (base/'cast-complete.csv').open('w',encoding='utf-8-sig',newline='') as h:
 w=csv.writer(h);w.writerow(head);w.writerows(sorted(records,key=lambda r:(list(actors).index(r[0].split('_')[0]),'SPDTCVM'.index(r[2][0]),int(r[2][1:]) if r[2].startswith('V') else r[2])))
