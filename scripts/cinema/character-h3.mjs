// Node 22+, ffmpeg and ffprobe. Dry run by default. --submit creates one billable job.
// A saved job is resumed without creating a second task. --resume never creates one.
import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import {execFileSync} from 'node:child_process';
import {setTimeout as sleep} from 'node:timers/promises';
import {parseEnv} from 'node:util';

const root=fileURLToPath(new URL('../../',import.meta.url));
const [mode='--dry-run',actor='zheng-haonan',take='h3']=process.argv.slice(2);
if(!['--dry-run','--submit','--resume','--retry-credit'].includes(mode)) throw Error('Expected --dry-run, --submit or --resume');
if(!['zheng-haonan','shan-ya','chen-yao','da-run-fa','li-guorong'].includes(actor) || !/^h3(-[a-z0-9]+)*$/.test(take))
 throw Error('Invalid character or take');
const dir=root+'docs/characters/cinema-v1/production/'+actor+'/';
const batch=actor==='zheng-haonan' && /^h3-[cdt]\d{2}$/.test(take);
const code=take.slice(3).toUpperCase();
const out=batch ? dir+'motion/'+code+'/' : dir+'c03/performance/'+take+'/';
const api='https://api.minimax.io/v2/';
const secret=root+'docs/private/minimax.env';
const jobId=actor==='zheng-haonan' && take==='h3' ? 'zheng-c03-h3' : actor+(batch?'-':'-c03-')+take;
const job=root+'docs/private/'+jobId+'.task';
function reference(type,mime,path){
 const key=type+'_url';
 return {type:key,role:'reference_'+type,[key]:{url:'data:'+mime+';base64,'+fs.readFileSync(path).toString('base64')}};
}
function request(){
 const prompt=fs.readFileSync(out+'prompt.txt','utf8').trim();
 if(!prompt || /【.*?】/.test(prompt)) throw Error('Finish the shot prompt first');
 if(batch){
  const {seconds,ratio,refs,voice}=JSON.parse(fs.readFileSync(out+'recipe.json','utf8'));
  const content=[{type:'text',text:prompt},...refs.map(id=>reference('image','image/png',dir+'frames/'+id+'.png'))];
  if(voice){
   const wav=out+'reference.wav';
   execFileSync('ffmpeg',['-v','error','-y','-i',dir+'voice-mimo-full/'+voice+'.wav','-af','adelay=300:all=1,apad','-ar','48000','-ac','1','-t',String(seconds),wav]);
   content.push(reference('audio','audio/wav',wav));
  }
  console.log(code,seconds,ratio,refs,voice);
  return JSON.stringify({model:'MiniMax-H3',duration:seconds,resolution:'768P',ratio,generate_audio:!!voice,content});
 }
 const voice=out+'reference.wav';
 if(!fs.existsSync(voice)){
  // Pad both ends without changing the speed of the character's original Mandarin line.
  const source=dir+'voice-mimo-full/V34.wav';
  if(!fs.existsSync(source))throw Error('Provide '+source+' or '+voice);
  execFileSync('ffmpeg',['-v','error','-n','-i',source,'-af','adelay=240:all=1,apad','-ar','48000','-ac','1','-t','4',voice]);
 }
 const duration=Number(execFileSync('ffprobe',['-v','error','-show_entries','format=duration','-of','csv=p=0',voice]));
 if(!(duration>=2 && duration<=15)) throw Error('Reference audio must be 2–15s');
 const payload={model:'MiniMax-H3',duration:4,resolution:'768P',ratio:'16:9',generate_audio:true,content:[
  {type:'text',text:prompt},reference('image','image/png',dir+'frames/T09.png'),
  reference('image','image/png',dir+'frames/T11.png'),reference('audio','audio/wav',voice)
 ]};
 const body=JSON.stringify(payload);
 if(Buffer.byteLength(body)>64e6) throw Error('Body too large');
 console.log(actor,take,'MiniMax-H3 768P 16:9 4s · T09 + T11 + reference.wav ·',Buffer.byteLength(body),'bytes');
 return body;
}
async function run(){
 if(mode==='--dry-run'){request();return}
 const file=out+'master.mp4';
 if(fs.existsSync(file)){console.log('Master already saved.');return}
 const local=fs.existsSync(secret)?parseEnv(fs.readFileSync(secret,'utf8')):{};
 // Explicit environment settings take precedence. Never switch billing pools on failure.
 const key=mode==='--retry-credit' ? (process.env.MINIMAX_SUBSCRIPTION_KEY||local.MINIMAX_SUBSCRIPTION_KEY||'').trim() : (process.env.MINIMAX_SUBSCRIPTION_KEY || process.env.MINIMAX_API_KEY ||
            local.MINIMAX_SUBSCRIPTION_KEY || local.MINIMAX_API_KEY || '').trim();
 if(!key)throw Error('Missing MINIMAX_SUBSCRIPTION_KEY or MINIMAX_API_KEY. No task submitted.');
 async function call(path,body){
  const res=await fetch(api+path,{method:body?'POST':'GET',redirect:'error',signal:AbortSignal.timeout(90000),headers:{Authorization:'Bearer '+key,'Content-Type':'application/json'},body});
  if(res.status===402)throw Error('MiniMax HTTP 402: check Credits for a subscription key or Balance for a pay-as-you-go key.');
  const data=await res.json();
  if(!res.ok||data.error)throw Error('MiniMax HTTP '+res.status+' '+(data.error?.type||'request failed'));
  return data;
 }
 if(mode==='--retry-credit'){
  if(!batch||!fs.existsSync(job))throw Error('Missing previous task');
  const history=fs.readdirSync(root+'docs/private').filter(name=>name.startsWith(jobId+'.task.1008-'));
  if(history.length)throw Error('Credit retry already recorded. Use --resume to query.');
  const old=fs.readFileSync(job,'utf8').trim();
  if(!/^\d+$/.test(old))throw Error('Invalid saved task');
  const {task}=await call('query/video_generation/'+old);
  if(task.status!=='failed'||String(task.error?.code)!=='1008')throw Error('Not a confirmed credit failure. No submission.');
  fs.renameSync(job,job+'.1008-'+Date.now());
 }
 let id;
 if(fs.existsSync(job))id=fs.readFileSync(job,'utf8').trim();
 else {
  if(mode==='--resume')throw Error('No saved task');
  fs.mkdirSync(root+'docs/private',{recursive:true,mode:0o700});
  const body=request();
  fs.writeFileSync(job,'',{flag:'wx',mode:0o600});
  try {id=(await call('video_generation',body)).task_id}
  catch(e){if(/^MiniMax HTTP 4/.test(e.message))fs.unlinkSync(job);throw e}
  if(!id)throw Error('Missing task_id. Check MiniMax task history before retrying.');
  fs.writeFileSync(job,String(id));
 }
 if(!id)throw Error('Submission pending or uncertain. Check MiniMax task history before retrying.');
 for(let i=0;i<120;i++){
  const {task}=await call('query/video_generation/'+encodeURIComponent(id));
  console.log(task.status);
  if(task.status==='succeeded'){
   const url=new URL(task.content.url);
   if(url.protocol!=='https:')throw Error('Unexpected media URL');
   const res=await fetch(url,{signal:AbortSignal.timeout(120000)});
   if(!res.ok)throw Error('Download failed');
   fs.writeFileSync(file+'.part',Buffer.from(await res.arrayBuffer()));
   const meta=JSON.parse(execFileSync('ffprobe',['-v','error','-show_entries','stream=codec_type,width,height,duration','-of','json',file+'.part']));
   if(!meta.streams.some(s=>s.codec_type==='video'&&s.width>0))throw Error('No video stream');
   fs.renameSync(file+'.part',file);
   console.log(meta);
   return;
  }
  if(['failed','cancelled','canceled','expired'].includes(task.status))throw Error('Task ended without video: '+String(task.error?.code||task.status));
  await sleep(10000);
 }
 throw Error('Still processing. Use --resume.');
}
run().catch(e=>{console.error(e.message);process.exitCode=1});
