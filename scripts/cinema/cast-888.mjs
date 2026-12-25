import fs from 'node:fs';
import {parseEnv} from 'node:util';
import {fileURLToPath} from 'node:url';
import {setTimeout as sleep} from 'node:timers/promises';
import {execFileSync} from 'node:child_process';
process.chdir(fileURLToPath(new URL('../../',import.meta.url)));
const priv='docs/private/',base='docs/characters/cinema-v1/',prod=base+'production/';
const portraits=process.argv.includes('--portraits');
const dealer=process.argv.includes('--dealer');
const rooms=process.argv.includes('--rooms');
const pilot=process.argv.includes('--table-pilot');
import {tableJobs} from './table-shots.mjs';
const table=process.argv.includes('--table-v2');
const plates=portraits||dealer||rooms||pilot||table;
const offline=process.argv.includes('--offline');
if(offline&&!plates&&!process.argv.some(x=>x.startsWith('--actor=')))throw Error('Use --actor with --offline');
const key=offline?'offline':process.env.API888_KEY||parseEnv(fs.readFileSync(priv+'888api.env','utf8')).API888_KEY;
const safe=s=>String(s).replaceAll(key,'***').replace(/https?:\S+/g,'[URL]').slice(0,250);
async function api(path,body,mime='application/json'){
 const res=await fetch('https://888api.xin/'+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+key,...body?{'Content-Type':mime}:{}},body,redirect:'manual',signal:AbortSignal.timeout(plates&&path.startsWith("creative/")?240000:120000)});
 if(res.ok&&path.endsWith('/content'))return Buffer.from(await res.arrayBuffer());
 const j=await res.json().catch(()=>({}));
 if(!res.ok||j.error||j.success===false)throw Error('HTTP '+res.status+' '+safe(j.error?.message||j.message||j.error||'invalid response'));
 return j;
}
const model='ME-MiniMax-H3-768P',read=f=>JSON.parse(fs.readFileSync(f)),save=(f,x)=>fs.writeFileSync(f,JSON.stringify(x,null,2)+'\n');
const cast=Object.keys(read(base+'voice-design.json').characters).slice(1);
const directions=fs.readFileSync(base+'shot-language.md','utf8').split(/^## /m).slice(2,6);
const slots=Object.fromEntries(fs.readFileSync(base+'assets.csv','utf8').split(/\r?\n/).filter(s=>s.startsWith('shan-ya_')).map(s=>{let [,,id,,event,spec]=s.split(',');return [id,{event,spec}]}));
const order='C03 C06 C09 C07 C01 C10 C04 C05 C08 C02 D01 D04 D02 D03 D05'.split(' ').concat(Object.keys(slots).filter(s=>s.startsWith('T')&&s!=='T11'));
import {rotationJobs} from './rotation.mjs';
const rotation=process.argv.includes('--rotation');
const jobs=[];
const pickup=process.argv.includes('--chen-retake');
const standing=process.argv.includes('--standing-retake');
const showCards=process.argv.includes('--cards-retake');
const alt=pickup||standing||showCards;
const only=process.argv.find(a=>a.startsWith('--only='))?.slice(7).split(',');
import {finalJobs} from "./final.mjs";
const local=plates||process.argv.find(a=>a.startsWith('--actor='));
if(table){
 const batch=tableJobs(model,only);
 const count=Number(process.argv.find(a=>a.startsWith('--first='))?.slice(8)??batch.length);
 if(!Number.isSafeInteger(count)||count<=0||count>batch.length)throw Error('Invalid batch size');
 const skip=Number(process.argv.find(a=>a.startsWith('--skip='))?.slice(7)??0);
 if(!Number.isSafeInteger(skip)||skip<0||skip>=count)throw Error('Invalid batch offset');
 jobs.push(...batch.slice(skip,count));
}
else if(pilot){
 const actor='zheng-haonan',dir=prod+actor+'/table-pilot/take2/';
 const refs=[base+'dealer/table-top.png',prod+actor+'/art/P04.png'];
 const prompt=fs.readFileSync(dir+'prompt.txt','utf8').trim();
 const audio=dir+'line.wav';
 if(!fs.existsSync(audio))fs.copyFileSync(prod+actor+'/voice-mimo-full/V20.wav',audio);
 jobs.push({dir,job:priv+'888-zheng-table-pilot-2.task',actor,id:'T07',refs,audio,
  request:{model,seconds:4,ratio:'16:9',generate_audio:true,prompt}});
}
else if(rooms){
 const beats={
  'zheng-haonan':['皮衣男子单掌猛推门，长发扬起，迎面大步逼近桌沿','皮衣男子回头看桌面一眼，转身大步走进金色走廊'],
  'shan-ya':['黑衣墨镜男子用肩顶开门，侧身闪入，抬下巴致意','黑衣墨镜男子背身挥一下手，快步穿过门口'],
  'chen-yao':['黑裙女子手掌轻推黄铜门板，优雅迈入，侧目浅笑','黑裙女子回眸微笑，转身优雅走出房门'],
  'da-run-fa':['西装墨镜男子沉稳推开双门，阔步向前，微抬下颌','西装墨镜男子理平衣襟，背向镜头稳步跨出门槛'],
  'li-guorong':['白色内搭男子笑着单手推门，轻轻点头走向镜头','白色内搭男子微笑欠身，转身走进灯火通明的走廊'],
 };
 const selectedActor=process.argv.find(a=>a.startsWith('--actor='))?.slice(8);
 if(selectedActor!==undefined){
  if(!/^[a-z][a-z0-9-]+$/.test(selectedActor))throw Error('Invalid room actor');
  const file=prod+selectedActor+'/room-directions.json';
  if(fs.existsSync(file)){
   const plan=read(file);
   beats[selectedActor]=['room_in','room_out'].map(id=>plan[id]?.action?.trim());
  }
  const pair=beats[selectedActor];
  if(!pair?.every(Boolean)||pair[0]===pair[1])throw Error('Check '+file);
  for(const name of Object.keys(beats))if(name!==selectedActor)delete beats[name];
 }
 for(const [actor,pair] of Object.entries(beats))for(const [i,id] of ['room_in','room_out'].entries()){
  if(only&&!only.includes(actor+'_'+id))continue;
  const dir=prod+actor+'/rooms/holdem/'+id+'/',refs=['client-godot/assets/cast/'+actor+'/P01.png'];
  const prompt='参考图只锁定唯一主角脸型、发型、服饰和配饰。9:16写实电影长镜头，澳门酒店豪华私人德州扑克室，深绿墙面，深色胡桃木黄铜双开门，走廊琥珀色逆光。真实场景内只有一张标准美式德州扑克桌 Texas Hold’em poker table，椭圆酒红色绒毡，弧形黑色皮革软扶手，几小叠红蓝白圆形赌场筹码和两张平放的薄纸扑克牌。禁止麻将、方桌、白色方块和自动洗牌机。摄影机在桌子侧边略高于桌面斜拍，画面右下角自然带到一部分近处的弧形桌沿和虚焦筹码，左下可见地毯。人物居中清晰，脸始终可见至转身。镜头轻微横移，前景桌沿与远处门框产生真实视差，桌面接收人物移动的影子，光线和焦距统一。'+
   (i?'开场主角已站在桌边，一手轻触皮革桌沿，背后门已打开，立刻松手，':'首帧人物在门缝中，立即从外面向内推开房门，清楚看见接触和门绕铰链旋转，')+
   pair[i]+(i?'，身后双门缓缓合拢。':'，走近桌边，手轻搭弧形扶手。')+'四秒一镜到底，主要动作前两秒完成，正常步速。无其他人，无台词，无声，无文字，无水印，禁止贴图和分屏。';
  if(!fs.existsSync(refs[0]))throw Error('Missing '+actor);
  fs.mkdirSync(dir,{recursive:true});
  jobs.push({dir,job:priv+'888-'+actor+'-holdem-'+id+'.task',actor,id,refs,request:{model,seconds:4,ratio:'9:16',prompt}});
 }
 if(!jobs.length)throw Error('Check room selection');
}
else if(dealer){
 const home=base+'dealer/';
 for(const id of read(home+'shots.json')){
  if(only&&!only.includes(id))continue;
  if(!/^[a-z]+_[abc]$/.test(id))throw Error('Invalid dealer shot');
  const dir=home+id+'/',r=read(dir+'recipe.json');
  const prompt=fs.readFileSync(dir+'prompt.txt','utf8').trim();
  const audio=r.variant===null?null:dir+'line.wav';
  if(!prompt||![4,8].includes(r.seconds)||!fs.existsSync(home+'table-top.png')||(audio&&!fs.existsSync(audio)))throw Error('Check '+id);
  jobs.push({dir,job:priv+'888-dealer-'+id+'.task',actor:'dealer',id,refs:[home+'table-top.png'],audio,request:{model,seconds:r.seconds,ratio:'16:9',prompt}});
 }
 if(!jobs.length)throw Error('Check dealer selection');
 if(!offline)fs.mkdirSync(priv,{recursive:true});
}
else if(portraits){
 const castData=read('client-godot/assets/voices/cast.json');
 for(const {slug:actor} of Object.values(castData)){
  for(const id of ['P01','P01B','P02']){
   if(only&&!only.includes(actor+'_'+id))continue;
   const dir=prod+actor+'/portraits/'+id+'/';
   const {voice}=read(dir+'recipe.json');
   const line=castData[Object.keys(castData).find(k=>castData[k].slug===actor)].voices.select.find(l=>l.id===voice);
   const prompt=fs.readFileSync(dir+'prompt.txt','utf8').trim();
   const refs=[dir+'anchor.png'],audio=dir+'line.wav';
   if(!line||!prompt.includes(line.t)||!fs.existsSync(refs[0])||!fs.existsSync(audio))throw Error('Missing '+actor+id);
   jobs.push({dir,job:priv+'888-'+actor+'-portrait-'+id+'.task',actor,id,refs,audio,request:{model,seconds:4,ratio:'9:16',prompt}});
  }
 }
 if(!jobs.length)throw Error('Check portrait selection');
 if(!offline)fs.mkdirSync(priv,{recursive:true});
}
else if(local){
 const actor=local.slice(8);
 if(!/^[a-z][a-z0-9-]+$/.test(actor))throw Error('Invalid actor');
 const root=prod+actor+'/';
 const list=read(root+'h3.json');
 for(const id of list){
  if(!/^[CDT]\d{2}[B-F]?$/.test(id)||id==='T11')throw Error('Invalid take');
  if(only&&!only.includes(id))continue;
  const dir=root+(id.length===3?'motion/':'variants/')+id+'/';
  const {seconds,ratio,refs,audio}=read(dir+'recipe.json');
  const prompt=fs.readFileSync(dir+'prompt.txt','utf8').trim();
  if(!prompt||!Number.isInteger(seconds)||seconds<3||seconds>15||!refs.length||
     [...refs,...(audio?[audio]:[])].some(f=>!f.startsWith(root)||f.includes('..')||!fs.existsSync(f)))throw Error('Incomplete '+id);
  jobs.push({dir,job:priv+'888-'+actor+'-'+id+'.task',actor,id,refs,audio,request:{model,seconds,ratio,prompt}});
 }
 if(!jobs.length||new Set(jobs.map(j=>j.id)).size!==jobs.length)throw Error('Check selected shots');
 if(!offline)fs.mkdirSync(priv,{recursive:true});
}
else if(process.argv.includes("--final"))jobs.push(...finalJobs({actors:Object.keys(read(base+"voice-design.json").characters),base,prod,priv,model,only,fs,read,save}));
else if(rotation)jobs.push(...rotationJobs({actors:Object.keys(read(base+'voice-design.json').characters),base,prod,priv,model,only,fs,read,save}));
else for(const id of order)for(const [i,actor] of cast.entries()){
 if(showCards&&(id!=='T12'||actor==='li-guorong'))continue;
 if(standing&&(id!=='D02'||!['chen-yao','da-run-fa'].includes(actor)))continue;
 if(pickup&&(actor!=='chen-yao'||id!=='C03'))continue;
 if(only&&!only.includes(actor+'_'+id))continue;
 const root=prod+actor+'/',dir=root+'motion/'+id+(alt?'/take2/':'/'),job=priv+'888-'+actor+'-'+id+(alt?'-take2':'')+'.task';
 const rec=id==='C03'?{id,seconds:4,length:2,ratio:'16:9',loop:false,voice:'V34',music:'M03'}:read(prod+'zheng-haonan/motion/'+id+'/recipe.json');
 // The short H3 pickup was accepted at 3 billed seconds. Keep loops at their full lengths.
 if(pickup||(!rec.loop&&rec.length<=2.9&&(!id.startsWith('C')||id==='C02')))rec.seconds=3;
 const {seconds,length,ratio,loop,voice}=rec, {event,spec}=slots[id],text=voice?read(root+'dialogue.json').find(l=>l.id===voice).text:null;
 const pose=['黑立领，短刺发细长辫，始终戴窄墨镜，动作抢半拍，突然刹住','黑色金链挂颈礼服，红唇，短斜刘海，珍珠耳钉，动作精准克制','灰色粗花呢西装酒红领带，始终戴金框墨镜，宽肩松弛，动作大方从容','黑西装白立领，额前卷发，目光温暖，动作有音乐的节奏'][i];
 const table=!(id[0]==='D'&&id!=='D04'||['C10','C01','C07'].includes(id));
 const refs=[base+'portraits/0'+(2+i)+'.png'];if(table)refs.unshift(root+'table.png');
 if(!id.startsWith('C')&&fs.existsSync(root+'frames/'+id+'.png'))refs.splice(0,refs.length,root+'frames/'+id+'.png',base+'portraits/0'+(2+i)+'.png');
 if(showCards)refs.splice(0,refs.length,root+'table.png',base+'portraits/0'+(2+i)+'.png');
 if(standing)refs.splice(0,refs.length,root+'motion/D02/reference.png');
 const audio=voice?root+'voice-mimo-full/'+voice+'.wav':null;
 const shot=id[0]==='C'?directions[i].split('\n').find(s=>s.startsWith('| '+id)).split('|')[2].trim().replace('旧歌浮起','安静下来'):(table?'50mm 平视固定半身，桌沿占下方三分之一，手指清楚。':'65mm 竖幅中景，人物居中，背景虚焦。')+event+'，'+spec+'。';
 const action=id==='D03'?['两指压低镜框后松开','指尖碰一下耳钉再落回身侧','提正领带，松指','手掌轻按心口向观众颔首'][i]+'。':id==='T12'?'从牌背朝上到向对手摊开，镜头只看见牌背。':'';
 const gesture={
 D01:'只有胸口起伏和一缕背景烟雾，身体不走动。',D02:'全身入镜，双脚不动，慢慢将重心移到另一侧再回正。',D04:'双手停在桌沿，视线短暂落在筹码上再看向对面。',D05:'保留已有的胜利笑意，略微扬起下颌再回落。',
 T01:'从椅子上方俯身落座，双手搭住桌沿，肩膀下沉。',T02:'头转向画面左侧的荷官，短暂停留再回正。',T03:'掌心遮住两张底牌，仅朝自己掀起近身两个牌角，松手压平。',T04:'沉思，视线短移又回来，表情中性，手不离开原位。',
 T05:'食中指并拢关节弯曲，在空白桌毡上轻敲一次再抬起，不碰筹码。',T06:'一根食指贴着一枚筹码平推一个手掌距离，手指收回。',T07:'从身前抽出少量筹码，向桌心送出，干脆松手。',T08:'先停顿半拍，再捏住一摞筹码送到前方，松手回收。',T09:'双手同时把两小摞筹码加到池中，保留其余筹码。',T10:'两张牌背朝上，指腹平贴牌背，向前滑出弃牌后空手收回。',T13:'单边嘴角微扬，短暂低头看向桌面。',T14:'瞬间挑眉，身体向后靠半寸，然后停住。',T15:'轻咬后槽牙，手指微收紧，克制怒意。',T16:'从紧绷到呼气松肩，双手平放，恢复中性目光。'
 }[id]||'';
 const timing=loop?'起止同一姿势，固定机位，一次自然轻呼吸回到原位。':'开头0.35秒蓄势，随后'+(id==='C03'?'向对面果断推尽桌前全部红蓝筹码，筹码贴桌滑行，掌指自然离开，肩膀卸力，':id==='C02'?'向前单推一摞，保留其余筹码，':'')+'主要动作在'+Math.max(.55,length-.42).toFixed(2)+'秒内完成一次，剩余时间保持落点，仅轻微呼吸，禁止重复。';
 let prompt='单镜头，'+ratio+'，九十年代澳门老舞厅，港片写实质感，暗绿阴影暖金轮廓光，细腻胶片颗粒。严格按参考图锁定同一张脸、发型、服装、配饰。'+pose+'。'+(id[0]!=='C'?'图一提供动作与场景，图二锁定人物脸型和衣饰。':table?'图一提供绿绒牌桌和坐姿，图二核对人物。':'')+'剧情为'+event+'。'+shot+action+gesture+timing+(voice?'完全按照参考干声用普通话只说一次“'+text+'”，口型同步。':'全程闭口无对白。')+'手指结构自然，物件连续，不露牌点。无音乐无字幕无文字无切镜无数字变焦。';
 if(pickup)prompt='3秒，16:9，澳门旧舞厅暖金光，墨绿暗部，九十年代港片写实摄影。图1只看坐姿与桌沿，图2锁定同一女性脸型、短发、金扣礼服、耳钉、红唇。50毫米桌面平视，机位固定。一开始桌上只有紧挨着的三摞筹码。她沉静垂眸，左右手同时从两边合拢包住全部三摞。0.6秒抬眼只说一次普通话“全押”，同步参考原声，双掌一次猛推把所有筹码整体送出画面下沿。1.6秒双手空空收回，镜头停在完全空白的绿色桌面和她冷静的脸上。最后一秒嘴闭合，只有呼吸。必须清空台面，禁止逐摞推，禁止剩余筹码，禁止字幕、音乐和转场。';
 if(showCards)prompt='单一固定平视中景，正方形。九十年代港片，暖金逆光和暗绿色背景。图一锁定脸、衣着与绿色绒面桌，图二锁定人物，'+pose+'。双手特写清晰，画面底部留足空间。唯一道具为两张相同大小的暗红色精细菱纹牌背扑克牌，没有筹码。开场，人物双手在胸口持牌，两张牌重叠。人物郑重地向桌边对手展示手牌，左右手同时向两侧拉开两张牌，像展开一把小扇子，两张红纹牌背始终正对摄影机，完整可见。停顿，抬眼看向对手。全程恰好两张，左手一张右手一张，不得翻向镜头，不露任何数字和花色，不出现白色纸片。无文字无旁白无音乐，嘴唇闭合。';
 if(standing)prompt='绝对固定的三脚架全身远景，纵向9:16，角色馆无缝待机循环，6秒。图一为首帧和最后一帧，锁定构图和景别，地面和整个头顶及鞋尖始终在画面内。精确复刻参考角色，'+pose+'。双脚像拍摄全身定妆照一样站在地板同一位置，身体保持静止，胸口轻轻起伏，肩膀缓慢放松，下颌抬起一厘米再复位。侧后方金色灯光在发梢闪动。由始至终人物在画面大小恒定，背景人群静止。禁止迈步、走近、推拉、变焦、摇镜、说话、字幕、音乐。';
 fs.mkdirSync(dir,{recursive:true});
 if(!fs.existsSync(job)&&!fs.existsSync(dir+'master.mp4')){
 save(dir+'recipe.json',{...rec,text,refs,audio,model});fs.writeFileSync(dir+'prompt.txt',prompt);
 }
 jobs.push({dir,job,actor,id,refs,audio,request:{model,seconds,ratio,prompt}});
}
const cache=new Map();
function upload(f){
 if(!cache.has(f))cache.set(f,sendReference(f).catch(e=>{cache.delete(f);throw e}));
 return cache.get(f);
}
async function sendReference(f){
 let wav=f.endsWith('.wav');
 const media=wav?f.replace('.wav','.h3.wav'):f;
 if(wav)execFileSync('ffmpeg',['-v','error','-y','-i',f,'-af','adelay=350:all=1,apad=pad_dur=1.8',media]);
 const jpg=plates&&!wav&&process.argv.includes('--compact');
 const bytes=jpg?execFileSync('ffmpeg',['-v','error','-i',media,'-frames:v','1','-q:v','2','-f','mjpeg','pipe:1']):fs.readFileSync(media);
 const j=await api('creative/api/reference'+(wav?'-media':''),bytes,wav?'audio/wav':jpg?'image/jpeg':'image/png');
 if(!j.url?.startsWith('https://'))throw Error('Missing media');
 return j.url;
}
async function collect(j){
 if(fs.existsSync(j.dir+'master.mp4'))return true;
 const uid=fs.readFileSync(j.job,'utf8').trim();if(!/^[a-zA-Z0-9_-]+$/.test(uid))throw Error('Check task receipt');
 const path='v1/videos/'+uid;
 const r=await api(path);
 if(r.status==='completed'){
 const bytes=await api(path+'/content'),out=j.dir+'master.mp4';
 fs.writeFileSync(out+'.part',bytes);execFileSync('ffprobe',['-v','error','-select_streams','v','-show_entries','stream=width,height',out+'.part']);fs.renameSync(out+'.part',out);console.log(j.actor,j.id,'saved');return true;
 }
 if(['failed','cancelled','canceled','error'].includes(r.status))throw Error(r.status);
 return false;
}
async function main(){
 if(offline){
  console.log('Offline verified',jobs.length,'shots,',jobs.reduce((sum,j)=>sum+j.request.seconds,0),'seconds');
  return;
 }
 const submit=process.argv.includes('--submit'),q=(await api('v1/pricing?model='+model)).data[0];
 if(q.model_name!==model||q.unit!=='second'||q.price>.055||q.status!=='quoted')throw Error('Quote changed');
 let money=Number((await api('v1/wallet/balance')).data.available_balance);console.log('Available',money);
 const pending=jobs.filter(j=>!fs.existsSync(j.dir+'master.mp4')),active=pending.filter(j=>fs.existsSync(j.job));
 const todo=pending.filter(j=>!fs.existsSync(j.job));const sec=todo.reduce((s,j)=>s+j.request.seconds,0);
 console.log('Queue',active.length,todo.length,'seconds',sec,'CNY',(q.price*sec).toFixed(3));
 if(!submit&&!process.argv.includes('--resume'))return;
 const limit=Number(process.argv.find(a=>a.startsWith('--max-cny='))?.slice(10));
 if(local&&submit&&(!(limit>0)||!Number.isFinite(limit)||!(q.price>0)||sec*q.price>limit+1e-6||sec*q.price>money+1e-6))throw Error('Check --max-cny or balance');
 const deadline=Date.now()+(table?240:45)*60*1000;
 do{
 if(local&&Date.now()>deadline)throw Error('Polling timed out. Use --resume');
 await Promise.all([...active].map(async j=>{
 try{if(!await collect(j))return}catch(e){
 if(table&&/fetch failed|terminated|timeout|aborted|HTTP 5/i.test(e.message)&&(j.failures??0)<8){
  j.failures=(j.failures??0)+1;console.log(j.actor,j.id,'retry read',j.failures);return;
 }
 console.error(j.actor,j.id,safe(e.message));if(local)process.exitCode=1;else if(e.message.includes('media duration must be between'))fs.renameSync(j.job,j.job+'.short')}
 active.splice(active.indexOf(j),1);
 }));
 const batch=[];
 while(submit&&(!local||!process.exitCode)&&active.length+batch.length<8&&(!plates||batch.length<3)){
 let ix=todo.findIndex(j=>(!process.argv.includes('--cinema')||j.id.startsWith('C'))&&(!j.audio||fs.existsSync(j.audio))&&money+1e-6>=j.request.seconds*q.price);
 if(ix<0)break;
 const j=todo.splice(ix,1)[0];
 money-=j.request.seconds*q.price;
 batch.push(j);
 }
 await Promise.all(batch.map(async j=>{
 try{
 const images=await Promise.all(j.refs.map(upload));
 if(!plates&&j.id[0]!=='C')fs.copyFileSync(j.refs[0],j.dir+'reference.png');
 const audios=j.audio?[await upload(j.audio)]:undefined;
 fs.writeFileSync(j.job,'',{flag:'wx',mode:0o600});
 let r;
 for(let retry=0;;retry++){
  try{r=await api('v1/videos',JSON.stringify({...j.request,images,audios}));break}
  catch(e){
   // A definite admission rejection has no job. Never resubmit ambiguous network failures.
   if(!plates||!e.message.startsWith('HTTP 503 system cpu overloaded'))throw e;
   if(retry>=5){fs.renameSync(j.job,j.job+'.refused-'+Date.now());throw e}
   console.log(j.actor,j.id,'provider busy, backing off');
   await sleep((retry+1)*15000+Math.random()*8000);
  }
 }
 if(!(r.id||r.task_id))throw Error('Verify task receipt');
 fs.writeFileSync(j.job,r.id||r.task_id);active.push(j);console.log(j.actor,j.id,'accepted');
 }catch(e){console.error(j.actor,j.id,safe(e.message));process.exitCode=1}
 }));
 if(active.length)await sleep(15000);
 }while(active.length||batchPending());
 function batchPending(){return submit&&(!local||!process.exitCode)&&todo.some(j=>(!process.argv.includes('--cinema')||j.id.startsWith('C'))&&(!j.audio||fs.existsSync(j.audio))&&money+1e-6>=j.request.seconds*q.price)}
}
main().catch(e=>{console.error(safe(e.message));process.exitCode=1});
