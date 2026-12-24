// node scripts/voices/cinema.mjs zheng-haonan [--check | --audition]
// Keep cinema voices separate from legacy numeric IDs. Never log headers or response bodies.
import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
const base=fileURLToPath(new URL('../../docs/characters/cinema-v1/',import.meta.url));
const json=file=>JSON.parse(fs.readFileSync(file,'utf8'));
const config=json(base+'voice-design.json');
const take=process.argv.find(x=>x.startsWith('--take='))?.slice(7);
if(take&&!['v2','v3'].includes(take))throw Error('Use --take=v2 or --take=v3');
const compare=!!take||process.argv.includes('--compare');
if(compare && process.argv[2]!=='zheng-haonan') throw Error('Comparison only supports zheng-haonan');
const slug=process.argv[2]||'zheng-haonan';
if(process.argv.includes('--local-actor')){
 if(compare||!/^[a-z][a-z0-9-]+$/.test(slug))throw Error('Invalid local actor');
 const draft=json(base+'production/'+slug+'/character.json');
 if(!draft.name||!draft.desc||!draft.ref)throw Error('Missing local voice design');
 config.characters[slug]=draft;
}
const full=!compare;
const encore=process.argv.includes('--encore');
if(encore&&compare)throw Error('Use full mode');
const selected=process.argv.find(x=>x.startsWith('--ids='))?.slice(6).split(',');
if(config.provider==='OpenAI Sound'&&!compare&&!full){
 console.error('当前电影版使用 OpenAI Sound，已停用旧版 MiMo 请求。');
 process.exit(2);
}
if(!Object.hasOwn(config.characters,slug)) throw Error('Unknown character');
const dir=base+'production/'+slug+'/';
const actor=config.characters[slug], lines=json(dir+(compare?'dialogue-pilot.json':encore?'encore.json':'dialogue.json'));
if(lines.length!==60||lines.some((l,i)=>l.id!=='V'+String(i+(encore?61:1)).padStart(2,'0')||!l.text||!l.style)) throw Error('Invalid script');
const test=compare?json(dir+'comparison.json'):null;
const performance=take?json(dir+'performance.json'):null;
const cues=compare?test.lines.map(({id,text})=>{
 const row=lines.find(l=>l.id===id);
 if(!row||row.text!==text||!fs.existsSync(dir+'voice/'+id+'.wav'))throw Error('Missing or changed comparison line '+id);
 if(!take)return row;
 const version=performance[take][id];
 if(!version?.cue)throw Error('Missing direction '+id);
 return {...row,text:(version.prefix??"")+(version.text??text),direction:performance.common+version.cue};
}):lines;
const localFile=base+'mimo.local.env';
function localCredential(){
 if(!fs.existsSync(localFile))return '';
 const st=fs.lstatSync(localFile);
 if(!st.isFile()||st.uid!==process.getuid()||(st.mode&0o077)!==0)throw Error('Check owner and chmod 600 on mimo.local.env');
 return fs.readFileSync(localFile,'utf8').match(/^MIMO_API_KEY=([^\s]+)$/m)?.[1]??'';
}
const key=process.env.mimo||process.env.MIMO_API_KEY||process.env.Mimo||process.env.MIMO||process.env.XIAOMI_MIMO_API_KEY||process.env.MIMO_KEY||localCredential();
if(process.argv.includes('--check')||!key){
 console.log(actor.name,cues.length,'lines. MiMo credential',key?'available':'not injected');
 process.exit(process.argv.includes('--check')?0:2);
}
const voiceDir=dir+(encore?'voice-encore/raw/':full?'voice-mimo-full/raw/':take?'voice-mimo-'+take+'/':compare?'voice-mimo/':'voice/');
fs.mkdirSync(voiceDir,{recursive:true});
const hash=x=>createHash('sha256').update(x).digest('hex');
async function render(id,model,description,text,voice){
 const path=(id==='design'?dir+'voice-mimo/':voiceDir)+id+'.wav';
 const body=JSON.stringify({model,messages:[{role:'user',content:description},{role:'assistant',content:text}],audio:{format:'wav',voice}});
 const stamp=hash(body);
 if(fs.existsSync(path)){
  if(!fs.existsSync(path+'.hash')||fs.readFileSync(path+'.hash','utf8')!==stamp)throw Error(id+' has changed. Archive prior take first.');
  return fs.readFileSync(path);
 }
 const res=await fetch('https://api.xiaomimimo.com/v1/chat/completions',{method:'POST',redirect:'error',headers:{'api-key':key,'Content-Type':'application/json'},body,signal:AbortSignal.timeout(90000)});
 if(!res.ok)throw Error(id+' HTTP '+res.status);
 const bytes=Buffer.from((await res.json()).choices?.[0]?.message?.audio?.data||'','base64');
 if(bytes.length<1000||bytes.toString('ascii',0,4)!=='RIFF'||bytes.toString('ascii',8,12)!=='WAVE')throw Error('Missing WAV '+id);
 execFileSync('ffmpeg',['-v','error','-xerror','-i','pipe:0','-f','null','-'],{input:bytes,stdio:['pipe','ignore','ignore']});
 fs.writeFileSync(path+'.hash',stamp);
 fs.writeFileSync(path,bytes,{flag:'wx'});
 console.log(id,'saved');
 return bytes;
}
try{
 fs.mkdirSync(dir+'voice-mimo/',{recursive:true});
 const ref=(encore||(full&&slug==='zheng-haonan')||take)?fs.readFileSync(dir+'voice-mimo/design.wav'):await render('design',test?.designModel??config.model,test?.description??actor.desc,test?.script_hint??actor.ref);
 const voice='data:audio/wav;base64,'+ref.toString('base64');
 for(const line of cues){
  if(!compare&&process.argv.includes('--audition')&&!['V14','V34','V52'].includes(line.id))continue;
  if(full){
   if(selected&&!selected.includes(line.id))continue;
   const style='标准普通话，保持参考音色，近讲电影对白。只说给眼前的人听，逐字只说一遍，不加词。'+(line.tier==='日常'?'一句带过，干净简短，稍快，无停顿，不拖音。':'自然换气，不用播音腔。')+line.style+'。';
   for(let attempt=0;;attempt++){
    try {await render(line.id,'mimo-v2.5-tts-voiceclone',style,(line.prefix??'')+line.text,voice);break}
    catch(e){if(attempt>=3||!/(429|50[0234])$/.test(e.message))throw e;await new Promise(r=>setTimeout(r,5000*2**attempt))}
   }
   continue;
  }
  await render(line.id,test?.speechModel??'mimo-v2.5-tts-voiceclone',take ? line.direction : compare ? test.direction+test.lines.find(l=>l.id===line.id).cue+'。' : actor.name+'：'+line.style,line.text,voice);
 }
}catch(e){
 console.error(/^(V\d+|design) (HTTP \d+|has changed\. Archive prior take first\.)$/.test(e.message)?e.message:'MiMo request or WAV verification failed. Existing takes retained.');
 process.exitCode=1;
}
