import fs from 'node:fs';
const actors=[
 ['郑浩南','黑皮夹克长发，守诺的大哥。低沉短句，稳稳直视，手掌贴桌，话落收腕','皮衣轻响','赢时先看兄弟再点头','输时下颌收紧，坦然认账'],
 ['山鸭','黑西装黑墨镜全程戴好，机灵嘴快，肩膀先动，指尖利落，带点挑衅','袖口短促擦响','咧嘴笑，朝大哥方向扬眉','笑容卡住，压低下巴'],
 ['陈瑶','短斜刘海红唇珍珠耳钉黑挂颈礼服，宴会女主人。轻声而笃定，手腕悬起，指尖精准','手链细响','微抬下颌，含笑环视','抿唇一瞬，礼貌颔首'],
 ['大润发','深色西装领带墨镜全程戴好，大亨。浑厚慢声，先停半拍，宽掌稳压','西装厚袖摩擦','低笑，掌心向上向老友致意','理平袖口，朝空座停一眼'],
 ['李国荣','黑西服白内搭，舞厅歌手，温润有节奏的说话，手腕有舞台感，绝不唱歌','衬袖窸窣','眼神越过人群，笑着欠身','笑意散去，轻轻吐气'],
 ['深田很美','日语东京口音，短发眼镜黑针织衫，眼镜始终戴好。偶像台下冷静观察，语尾轻挑，动作突然停住','针织袖摩擦','眼睛先笑，朝前排小幅挥指','扶镜框收起笑容'],
 ['三下有芽','自然柔和东京日语，栗色低盘发银耳坠粉紫裙，旅行中的模特。先观察再行动，指腹轻柔','轻微衣料声','先看同桌才露出惊喜笑容','缓缓呼气，歪头自嘲']
];
const scenes={
 T07:['bet','小注，右手已捏两枚红筹，贴毡向前推一掌松指收回，左侧保留三摞','两枚硬筹轻碰、短滑、咔哒','食中指并排把两枚横向排列的筹码送前，身前留三摞','从小摞顶上取一枚，以拇指弹前，保留其余'],
 C02:['raise','大注，掌根同时向前推出两整摞高筹码，身体前倾，身前明确保留第三摞','成摞滑动，重叠两响，长摩擦尾音'],
 T05:['check','过牌，食中指并拢在空毡上轻敲两次，绝不动筹码或牌','精确对应触毡的短闷敲声','手握松拳，用指关节敲桌一下，筹码静止','手指悬停，食指单独点桌示意过牌','手腕翻转指背轻叩桌面后展开空手'],
 T10:['fold','弃牌，压住两张暗红背朝上底牌，斜推离手，收腕后靠，筹码静止','两张薄纸擦过桌毡','拇指并齐两张底牌背面，向左轻甩弃牌','捏两张牌短边向前滑出，空手缩回','两指夹牌低平横送向右侧弃牌，扭头'],
 C03:['allin','全押，双臂合拢所有筹码一把向前推尽，收手摊开','全部筹码密集滚撞逐渐停稳','右臂横扫全部筹码聚成堆再推尽','双手分别包住左右两堆，同步推出全部','先指向全部筹码，再一掌把所有筹码推出','身体前压，两掌夹紧整排高筹，推尽后后靠','将最后一枚叠上再一掌把所有筹码送尽'],
 C06:['win2','大赢，双手把远处大堆赢筹向胸前拢回，松肩','由远至近多层筹码碰撞','手臂大幅环抱赢筹，向内拉近后点头','双手先拉回两摞，再拍合庆祝','单臂将一长排赢筹收回，另一只手握拳','把赢筹分向自己左右两边，抬头笑出声'],
 T06:['call','跟注，将一小叠与桌前已有的一叠等高的筹码推到它旁边，留筹','小叠平滑落定一响','两指扶稳一小叠，向前贴齐已有筹码，留筹','捏起匹配的小叠筹码放到前方，留筹','手掌侧面把等量小摞横送至已有筹码旁，留筹'],
 T08:['raise','加注，从侧面取一摞叠高后向前送出，留筹','叠高轻碰、落桌实响','食指压住增高的一摞向外推，留筹','拿起一摞加一枚再放前方，留筹','将两小摞并成一摞推前，留筹'],
 T09:['reraise','再加注，正视挑战者，两手合并两叠成高塔一次送出，留筹','两层碰击后沉稳落桌','在高摞顶上补一枚，整摞快速推过已有下注，留筹'],
 T12:['reveal','亮牌，两指捏两张底牌短边，翻腕向对面示意后放平，牌面虚焦纯白','翻纸脆响','单手将两张牌扇形展开翻开，牌面虚焦纯白'],
 C07:['win3','巨赢，双臂将满桌赢筹搂回身前，抬头开怀大笑并挥手庆祝，全程坐着','大量筹码由远及近滚撞、落定'],
 C10:['bust','破产，面前空无一筹，双手慢慢摊开，再垂到桌沿以下，目光停在空桌','椅背轻响、长呼气'],
 C05:['win1','小赢，两指勾回几枚赢筹，微笑','少量筹码轻碰','捡回两枚赢筹叠好','小幅拉回一叠筹码点头','把赢来的三枚收进自己的筹堆'],
 C08:['lose','小输，空手离桌轻轻点头','克制呼气，衣料轻响','轻摆手向对方示意','指尖从空毡上缩回','目送底池远去，向对手摊掌'],
 C09:['biglose','大输，手在空中停住，落到桌沿，仍有少量余筹','压抑叹息，椅背响','手握紧再慢慢放开，留少量筹码','身体后靠看着剩下的几枚筹码','低头用手抹过眉骨，保留余筹','把剩余小摞拢回，摇头承认失利'],
 T01:['sit','刚落座，扶桌沿坐稳抬头招呼','椅脚挪动声'],
 T02:[null,'等牌，双手安放桌沿，望向发牌方向','手指轻擦皮革'],
 T03:[null,'看牌，左手遮挡，右拇指掀起两张暗红背底牌一角立即压平','短促纸张弯曲声'],
 T04:['think','思考，手托下巴观察对手，神情中性','指节轻擦','视线在桌面与对方之间移动，指尖悬停','两手交叉停顿思索再松开'],
 T13:['win1','获胜，向对方致意，收回一小摞赢筹','筹码滑回'],
 T14:[null,'看到公开强牌后惊讶，眉毛抬起，手指突然静止','轻吸气'],
 T15:['lose','失利，放松双肩向对方点头','短叹气'],
 T16:[null,'恢复平静，挺直身体，深吸气回到端坐姿势','轻呼吸'],
 D04:[null,'候场，轻转手腕，目光平静回正','衣料细响','理顺衣摆，轻轻眨眼','转头短看邻座再回正','两手交叠慢慢舒展','靠椅背放松肩膀再坐直']
};
export function tableJobs(model,only) {
 const base='docs/characters/cinema-v1/', bank='client-godot/assets/voices/';
 const cast=JSON.parse(fs.readFileSync(bank+'cast.json'));
 const jobs=[];
 for(let index=0;index<6;index++)for(const [event,[cue,action,sound,...variants]] of Object.entries(scenes))for(const [key,c] of Object.entries(cast)){
  const id=c.pools[event][index],actor=c.slug;
  if(!id||(actor==='zheng-haonan'&&id==='T07')||(only&&!only.includes(actor+'_'+id)))continue;
  const [name,style,rustle,win,lose]=actors[key];
  const move=index?variants[index-1]:action;
  if(!move)throw Error(id);
  const seconds=['C07','C10'].includes(event)?6:4;
  const target=['C02','C03'].includes(event)?3:/^T(05|06|07|08|09|10|12)$/.test(event)?2:Math.min(seconds,Math.max(2,c.movies[id].seconds));
  const lines=cue?c.voices[cue].filter(l=>l.d<target-.42):[];
  if(cue&&!lines.length)throw Error(actor+id);
  const offset=({C02:[5,6,6,7,7,1,1][key],C07:[0,5,2,1,0,1,2][key],T13:3,T15:4,T04:[0,4,1,2,2,1,2][key]})[event]||0;
  const dir=base+'production/'+actor+'/table-v2/'+id+'/';
  const attempts=fs.existsSync(dir)?fs.readdirSync(dir).filter(x=>x.startsWith('archive-')).length:0;
  let line=lines[(index+offset+(attempts?attempts+1:0))%lines.length];
  const audio=line?dir+'line.wav':null;
  const refs=[base+'dealer/table-top.png',base+'production/'+actor+'/art/P04.png'];
  const dialogue=line?'开场0.25秒按音频参考的声线语气只说一次'+(c.language||'普通话')+'“'+line.t+'”，准确口型。':'全程闭口不说话，只听到真实动作声。';
  let prompt='严格复现图一固定远景机位，移除女荷官，原位只坐图二同一个成年人'+name+'，锁定图二脸型服装发型配饰。'+style+'。九十年代港片实拍，黑暗虚焦背景，无旁人靠近。头顶距上沿9%，头至下巴占画高22%，双臂在画面中央四成内。棕色皮革桌沿在画面高度60%，前景四成深绿纯色德州扑克毡。无运镜无特写。开场立即'+move+'。'+(event==='C03'?'身前清空绝无余筹。':'')+(cue?.startsWith('win')?win:/lose|bust/.test(cue)?lose:'')+'。'+(target-.22).toFixed(1)+'秒内完成动作并收手，余下时间静止呼吸。'+dialogue+'同次现场收音，清晰生成'+sound+'，'+rustle+'，严格同步接触瞬间。禁止配乐、旁白、其他人声、字幕、水印、可辨牌点、文字数字、重复动作，多余手指。';
  const job='docs/private/888-table-v2-'+actor+'-'+id+'.task';
  if(fs.existsSync(job)){
   const saved=JSON.parse(fs.readFileSync(dir+'recipe.json'));
   prompt=saved.prompt;
   line=lines.find(l=>l.id===saved.line);
  }
  else if(line && attempts){
   prompt='角色对白电影，准确复制参考音频的人声与语言，声音清楚靠前。图二'+name+'一开场就看着对手开口说：“'+line.t+'”仅一次，表情口型匹配，必须能听到完整'+(c.language||'普通话')+'对白。边说边'+move+'。动作在'+(target-.2).toFixed(1)+'秒内完成。'+style+'。'+(cue==='allin'?'推完所有筹码后身前清空。':/lose|bust/.test(cue)?lose:'')+'以图一的澳门牌桌为固定全景，图二成年人完全取代荷官，唯一主角，手腕和双手在宽阔的深绿毡面上，桌沿在画面60%，人物脸高度占画面五分之一。镜头不动。全程同期收音，台词为主，动作接触时轻微'+(event==='C09'?'掌心触桌和衣物摩擦声':sound)+'为辅。无配乐，无字幕，禁止露牌点。';
  }
  else if(line){
   const speech='有声对白场景。画面里唯一的主角亲口清楚说出参考录音中的整句台词。'+dialogue;
   prompt=speech+prompt.replace(dialogue,'').replace('同次现场收音，清晰生成','现场对白近讲为主，伴随低一层的').replace('。。','。');
   if(['C02','T08','T09'].includes(event))prompt+='画面最右侧另有两摞自己的蓝色筹码一直留着不动，绝不是全押。';
  }
  if(!fs.existsSync(job)&&!line&&attempts)prompt='人物全程端坐在座位上，头和手始终在画面内，无起身或入座。'+prompt;
  if(!fs.existsSync(job)&&line&&attempts&&(attempts>=3||event==='T04'||event==='C03')){
   prompt='同期人声电影对白。图二的'+name+'先看向对手，大声明确开口说出完整台词“'+line.t+'”，按参考音频的声线发音，口型同步。说完再'+move+'。在'+(target-.2).toFixed(1)+'秒内完成。'+style+'。固定图一全景，图二成年人坐在原荷官位置，头高五分之一画面，双手在中央，桌沿在画面高度60%，绿毡干净。清晰人声，轻微'+sound+'。禁止配乐、字幕和露牌点。';
  }
  if(!fs.existsSync(job)&&actor==='yume'&&id==='C09E')prompt+='全程保持图二原款浅粉紫色宽肩带V领连衣裙。桌面只有几枚筹码，完全没有纸牌。';
  if(!fs.existsSync(job)&&attempts&&event==='T12')prompt=prompt.replace(move,'右手和左手各捏一张牌，同时翻腕展示两张虚焦白牌，只有两张，绝无多余牌');
  if(!fs.existsSync(job)&&attempts>=2&&event==='T12')prompt=prompt.replace('右手和左手各捏一张牌，同时翻腕展示两张虚焦白牌，只有两张，绝无多余牌','桌前只有并排的两张暗背牌，低头用指尖贴桌翻开后放下，牌面为纯白，眼镜始终戴好');
  const recipe={actor,id,event,seconds,target,line:line?.id||null,text:line?.t||'',move,sound,prompt,refs};
  if(!refs.every(f=>fs.existsSync(f))||(line&&!fs.existsSync(bank+line.f)))throw Error(actor+id+' missing references');
  fs.mkdirSync(dir,{recursive:true});
  const data=JSON.stringify(recipe,null,2)+'\n';
  if(fs.existsSync(job)&&fs.readFileSync(dir+'recipe.json','utf8')!==data)throw Error('Already submitted '+dir);
  fs.writeFileSync(dir+'recipe.json',data);
  if(line&&!fs.existsSync(audio))fs.copyFileSync(bank+line.f,audio);
  jobs.push({actor,id,dir,refs,audio,job,request:{model,seconds,ratio:'16:9',generate_audio:true,prompt}});
 }
 if(!jobs.length||only&&jobs.length!==only.length)throw Error('Check table selection');
 return jobs;
}
