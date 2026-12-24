// Node 22+. Default: quote only. --submit creates missing jobs once. --resume never submits.
import fs from 'node:fs';
import {parseEnv} from 'node:util';
import {fileURLToPath} from 'node:url';
import {setTimeout as sleep} from 'node:timers/promises';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
process.chdir(fileURLToPath(new URL('../../',import.meta.url)));
const study=process.argv.includes('--study');
const priv='docs/private/',base='docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3-motion/',out=base+(study?'study-888/':'test-888/');
const key=process.env.API888_KEY||parseEnv(fs.readFileSync(priv+'888api.env','utf8')).API888_KEY;
const mode=process.argv[2]||'--quote';
if(!key||!['--quote','--submit','--resume'].includes(mode))throw Error('Check configuration');
const files=['../../../frames/T09.png','../../../frames/T11.png','reference.wav',study?'b2/prompt-study.txt':'prompt.txt'].map(f=>fs.readFileSync(base+f));
const hashes=files.map(b=>createHash('sha256').update(b).digest('hex'));
if(study){
 const prior=JSON.parse(fs.readFileSync(base+'test-888/768P/request.json'));
 if(hashes.slice(0,3).some((h,i)=>h!==prior.hashes[i])||prior.prompt===files[3].toString().trim())throw Error('Check study inputs');
}
const safe=s=>String(s).replaceAll(key,'***').replace(/https?:\S+/g,'[URL]').slice(0,250);
async function api(path,body,mime='application/json'){
 const res=await fetch('https://888api.xin/'+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+key,...body?{'Content-Type':mime}:{}},body,redirect:'manual',signal:AbortSignal.timeout(120000)});
 if(res.ok&&path.endsWith('/content'))return Buffer.from(await res.arrayBuffer());
 const j=await res.json().catch(()=>({}));
 if(!res.ok||j.error||j.success===false)throw Error('HTTP '+res.status+' '+safe(j.error?.message||j.message||j.error||'invalid response'));
 return j;
}
const targets=[['768P','1344x768',.055],['2K','2560x1440',.085]].filter(([r])=>study?r==='768P':mode!=='--submit'||r==='768P'||process.argv.includes('--include-2k')).map(([r,size,max])=>({r,size,max,model:'ME-MiniMax-H3-'+r,job:priv+(study?'888-b2-study-':'888-b2-')+r+'.task',dir:out+r+'/'}));
async function run(){
 const bal=async()=>console.log('Available CNY',(await api('v1/wallet/balance')).data.available_balance);
 await bal();
 for(const t of targets){
  const q=(await api('v1/pricing?model='+t.model)).data[0];
  console.log(q.model_name,q.price,q.unit);
  if(mode==='--submit'&&(!q||q.model_name!==t.model||q.unit!=='second'||q.price>t.max||q.status!=='quoted'))throw Error('Quote changed');
 }
 if(mode==='--quote')return;
 let urls=[];
 if(mode==='--submit'&&targets.some(t=>!fs.existsSync(t.job)&&!fs.existsSync(t.dir+'master.mp4'))){
  for(let i=0;i<3;i++){
   const j=await api('creative/api/reference'+(i===2?'-media':''),files[i],i===2?'audio/wav':'image/png');
   if(!j.url?.startsWith('https://'))throw Error('No reference URL');
   urls.push(j.url);console.log('Reference ready',i+1);
  }
 }
 async function make({r,size,model,job,dir}){
  if(fs.existsSync(dir+'master.mp4'))return;
  fs.mkdirSync(dir,{recursive:true});
  if(!fs.existsSync(job)){
   if(mode!=='--submit')throw Error('No job '+r);
   const request={model,prompt:files[3].toString().trim(),seconds:4,ratio:'16:9',...(r==='2K'?{resolution:'2k',size}:{})};
   fs.writeFileSync(dir+'request.json',JSON.stringify({...request,images:['T09.png','T11.png'],audios:['reference.wav'],hashes},null,2)+'\n');
   fs.writeFileSync(job,'',{flag:'wx',mode:0o600});
   const j=await api('v1/videos',JSON.stringify({...request,images:urls.slice(0,2),audios:urls.slice(2)}));
   const id=j.id||j.task_id;
   if(!id)throw Error('Missing id; verify before retry');
   fs.writeFileSync(job,id);
  }
  const id=fs.readFileSync(job,'utf8').trim();
  if(!/^[a-zA-Z0-9_-]+$/.test(id))throw Error('Verify pending submission '+r);
  const path='v1/videos/'+id;
  for(let i=0;i<80;i++){
   const j=await api(path);
   console.log(r,j.status,j.progress);
   if(j.status==='completed'){
    const tmp=dir+'master.part';
    fs.writeFileSync(tmp,await api(path+'/content'));
    const info=JSON.parse(execFileSync('ffprobe',['-v','error','-show_entries','stream=codec_type,width,height,r_frame_rate,duration,nb_frames','-of','json',tmp]));
    if(!info.streams.some(x=>x.width))throw Error('Not video');
    fs.renameSync(tmp,dir+'master.mp4');console.log(r,info);return;
   }
   if(['failed','cancelled','canceled'].includes(j.status))throw Error(safe(j.message||j.status));
   await sleep(i<8?15000:i<32?20000:30000);
  }
 }
 for(const v of await Promise.allSettled(targets.map(make)))if(v.status==='rejected'){console.error(safe(v.reason));process.exitCode=1}
 await bal();
}
run().catch(e=>{console.error(safe(e));process.exitCode=1});
