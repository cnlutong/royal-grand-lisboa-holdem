"""Re-encode the complete Android video catalog. Keep approved edits and source assets intact."""
import concurrent.futures as cf, hashlib,json,os,re,subprocess as sp
from pathlib import Path
src=Path(__file__).resolve().parent
client=src.parents[2]/'client-godot'
out=client/'build/hevc/full'
ff=os.environ.get('FFMPEG','/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
fingerprint=Path(__file__).read_bytes()
def run(*args):
    return sp.check_output(list(map(str,args)),text=True)
def probe(path):
    return json.loads(run('ffprobe','-v','error','-count_packets','-show_streams','-of','json',path))['streams']
def encode(p):
    rel=p.relative_to(client/'assets/cast')
    dest=(out/rel).with_suffix('.mp4')
    dest.parent.mkdir(parents=True,exist_ok=True)
    report=dest.with_suffix('.json')
    key=hashlib.sha256(p.read_bytes()+fingerprint).hexdigest()
    if report.exists() and dest.exists():
        r=json.loads(report.read_text())
        if r['key']==key and r['hash']==hashlib.sha256(dest.read_bytes()).hexdigest():return r
    streams=probe(p)
    v=streams[0]
    w,h=v['width'],v['height']
    fps=v['r_frame_rate']
    n=int(v['nb_read_packets'])
    a,b=map(int,fps.split('/'))
    seconds=n*b/a
    table='table' in rel.parts or p.name=='table-small.ogv'
    if table!=(len(streams)==2): raise ValueError(str(p))
    audio=['-map','0:a','-c:a','aac','-b:a','96k','-ar','48000','-ac','2'] if table else ['-an']
    for crf in (23,21,19,17):
        run(ff,'-v','error','-nostdin','-threads','1','-y','-i',p,'-map','0:v','-vf',f'fps={fps},tpad=stop_mode=clone:stop=3,trim=end_frame={n}',
            '-c:v','libx265','-pix_fmt','yuv420p','-profile:v','main','-preset','medium','-crf',crf,
            '-x265-params','log-level=error:keyint=48:pools=2:frame-threads=2','-tag:v','hvc1','-movflags','+faststart',*audio,dest)
        result=probe(dest);s=result[0]
        if (s['codec_name'],s['profile'],s['pix_fmt'],s['width'],s['height'],s['r_frame_rate'],int(s['nb_read_packets']))!=('hevc','Main','yuv420p',w,h,fps,n):
            raise ValueError((str(p),w,h,fps,n,s))
        if table and (result[1]['codec_name']!='aac' or abs(float(result[1]['duration'])-seconds)>.03):
            raise ValueError(('audio',p,result[1]['duration'],seconds))
        scores=[]
        regions=['180:170:102:26','320:180:32:188',f'384:{h}:384:0'] if table else ['iw:ih:0:0']
        for crop in regions:
            graph=f'[0:v]fps={fps},crop={crop}[a];[1:v]crop={crop}[b];[a][b]ssim=shortest=1'
            log=sp.run([ff,'-nostdin','-threads','1','-i',p,'-threads','1','-i',dest,'-filter_complex_threads','1','-filter_complex',graph,'-an','-f','null','-'],stderr=sp.PIPE,text=True,check=True).stderr
            scores.append(float(re.findall(r'Y:([0-9.]+)',log)[-1]))
        if min(scores)>=.978 and (not table or scores[-1]>=.99):break
    r=dict(path=str(rel),key=key,hash=hashlib.sha256(dest.read_bytes()).hexdigest(),width=w,height=h,seconds=seconds,
           frames=n,fps=fps,audio=table,old=p.stat().st_size,new=dest.stat().st_size,crf=crf,scores=scores)
    report.write_text(json.dumps(r))
    print(rel,crf,scores,r['old']-r['new'],flush=True)
    return r
if __name__=='__main__':
    files=sorted((client/'assets/cast').rglob('*.ogv'))
    with cf.ThreadPoolExecutor(5) as pool:
        results=list(pool.map(encode,files))
    (out/'results.json').write_text(json.dumps(results,indent=2))
    print(len(results),sum(r['old']-r['new'] for r in results))
