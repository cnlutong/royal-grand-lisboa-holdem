"""Offline production planner and single-character installer. Never sends requests."""
import argparse
import json
import hashlib
import os
import struct
import re
import shutil
import subprocess
import wave
from pathlib import Path

SKILL = Path(__file__).resolve().parents[1]
ROOT = SKILL.parents[2]
BASE = ROOT / 'docs/characters/cinema-v1/production'
CLIENT = ROOT / 'client-godot'
SLOTS = json.loads((SKILL / 'references/slots.json').read_text())
CUTS = ROOT/'scripts/cinema/native-cuts.json'
ROOMS = ('room_in','room_out')
MOVIES = [k for k in SLOTS if k[0] in 'CDT']
EXTRA = {'T07B','T07C','T08D','T09B','T10D','T12B'}
SIZES = {'16:9':(1024,576),'1:1':(512,512),'9:16':(576,1024)}
INTROS = ("P01", "P01B", "P02")
CUES = dict(zip('选中 入场 等待与思考 过牌 跟注 下注 加注 再加注 弃牌 全下 亮牌 小赢 大赢 史诗胜利 小输 大输 破产'.split(),
                'select sit think check call bet raise reraise fold allin reveal win1 win2 win3 lose biglose bust'.split()))


def read(path):
    return json.loads(path.read_text())


def save(path, data):
    tmp = path.with_suffix(path.suffix + '.tmp')
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=1) + '\n')
    tmp.replace(path)


def need(ok, message):
    if not ok:
        raise SystemExit(str(message))


def folder(k):
    return 'motion' if len(k) == 3 else 'variants'


def media(d, k):
    if k.startswith('V'):
        return d / ('voice-mimo-full' if int(k[1:]) <= 60 else 'voice-encore') / (k+'.wav')
    if k.startswith('M'):
        return d / 'audio' / (k+'.wav')
    if k[0]=='P':
        return d / 'art' / (k+'.png')
    return d / folder(k) / k / (k+'.ogv')


def pose_is_table(k):
    return k.startswith(('T','D04','C02','C03','C04','C05','C06','C08','C09'))


def init(d, args):
    need(args.name and args.brief and args.ref, 'Supply --name --brief --ref')
    need(all(p.is_file() for p in args.ref), 'Missing reference')
    need(all(p.suffix.lower() in ('.png','.jpg','.jpeg','.webp','.heic') for p in args.ref),'Check reference format')
    need(d.name not in {a['slug'] for a in read(CLIENT/'assets/voices/cast.json').values()} | {'dealer'}, 'Reserved slug')
    need(not d.exists(), 'Directory exists. Use status to resume.')
    d.mkdir(parents=True)
    for sub in ('refs','art','audio','voice-mimo-full/raw','voice-encore/raw'):
        (d/sub).mkdir(parents=True)
    for i, p in enumerate(args.ref, 1):
        shutil.copyfile(p, d/'refs'/f'{i:02}{p.suffix.lower()}')
    save(d/'character.json', dict(name=args.name, brief=args.brief, title='', glyph='', gender='',
        color='', accent='', dark='', identity='', desc='', ref='', language='普通话',
        profile='', tagline='', story=[]))
    for start, file in [(1,'dialogue'),(61,'encore')]:
        save(d/(file+'.json'), [dict(id=k, **SLOTS[k], text='', style='')
            for k in (f'V{i:02}' for i in range(start, start+60))])
    shots = {}
    for k, s in SLOTS.items():
        if k[0] not in 'CDT' or k == 'T11':
            continue
        pose = 'P04' if pose_is_table(k) else 'P02'
        shots[k] = dict(event=s['event'], ratio=s['ratio'], length=s['length'],
                        voice=s['voice'], refs=[pose,'P03'], camera='', action='', expression='', landing='')
    save(d/'shots.json', shots)
    save(d/'portrait-directions.json',{k:dict(voice='',gesture='') for k in INTROS})
    save(d/'room-directions.json',{k:dict(action='',first=0) for k in ROOMS})
    print(len(SLOTS)+5,'files.',len(shots)+5,'H3 tasks,',sum(s.get('seconds') or 0 for s in SLOTS.values())+20,'source seconds. T11 derives from C03.')


def actor_slots(d):
    path = d/'character.json'
    profile = read(path) if path.exists() else {}
    retired = set(profile.get('retired_voice_ids', []))
    extra = profile.get('extra_voice_events', {})
    if not retired and not extra:
        return SLOTS
    bound = {SLOTS[k]['voice'] for k in MOVIES} | {r['voice'] for r in read(d/'portrait-directions.json').values()}
    need(retired <= {k for k in SLOTS if k.startswith('V')} and not retired & bound, 'Invalid retired voice')
    need(len(retired)==len(extra), 'Keep 120 active voice slots')
    slots = {k:v for k,v in SLOTS.items() if k not in retired}
    for k,event in extra.items():
        need(re.fullmatch(r'V[1-9][0-9]{2,}', k) and int(k[1:])>120 and event in CUES, k)
        slots[k] = dict(event=event)
    for event in CUES:
        need(sum(v['event']==event for k,v in slots.items() if k.startswith('V'))>=2, event)
    return slots


def lines(d):
    rows = read(d/'dialogue.json') + read(d/'encore.json')
    need(len(rows)==120 and len({r['text'].strip() for r in rows})==120, 'Need 120 distinct lines')
    slots = actor_slots(d)
    need({r['id'] for r in rows}=={k for k in slots if k.startswith('V')}, 'Voice IDs differ')
    for r in rows:
        k = r['id']
        need(r['event']==slots[k]['event'] and r['style'].strip() and r['text'].strip(), k)
    return {r['id']:r for r in rows}


def plan(d, only=None):
    actor = read(d/'character.json')
    shots = read(d/'shots.json')
    keys = [k for k in MOVIES if k!='T11']
    if only:
        selected = set(only.split(','))
        need(selected <= set(keys),'Check shot IDs. T11 uses C03.')
        keys = [k for k in keys if k in selected]
        need(actor['identity'].strip(),'Finish identity')
        bank = {}
        for voice in {SLOTS[k]['voice'] for k in keys} - {None}:
            source = 'dialogue.json' if int(voice[1:])<=60 else 'encore.json'
            row = next((r for r in read(d/source) if r['id']==voice),None)
            need(row and row['text'].strip() and row['style'].strip() and row['event']==SLOTS[voice]['event'],voice)
            bank[voice] = row
    else:
        need(all(actor[k].strip() for k in ('identity','desc','ref','name','title')), 'Finish character.json')
        bank = lines(d)
        need(set(keys)==set(shots), 'Check shot IDs')
    used = set()
    for k in keys:
        s, row = SLOTS[k], shots[k]
        for field in ('camera','action','expression','landing'):
            v = row[field].strip()
            marker = (k[:3],field,v)
            need(v and marker not in used, f'{k} missing or repeated {field}')
            used.add(marker)
        need(all(row[a]==s[a] for a in ('ratio','voice','length','event')), k+' slot changed')
        need(row['refs'] and all(i in SLOTS and i[0]=='P' for i in row['refs']), k+' refs')
        refs = [str(media(d,i).relative_to(ROOT)) for i in row['refs']]
        voice = s['voice']
        audio = str(media(d,voice).relative_to(ROOT)) if voice else None
        text = bank[voice]['text'] if voice else ''
        speech = f"仅按参考干声说一次{actor.get('language','普通话')}“{text}”，对齐口型。" if voice else '闭口无对白。'
        end = '首尾同姿态，固定机位自然呼吸。' if s['loop'] else '主动作只做一次，末尾留出呼吸和卸力。'
        frame = ('脸中心约在画面横向50%、纵向37%，脸高约26%，手与筹码在中间，避开左侧字幕区。'
                 if pose_is_table(k) else '人物居中，头顶完整，避免重要细节贴边。')
        prompt = (f"九十年代港片电影质感，单镜头 {s['ratio']}，{s['seconds']} 秒。严格锁定参考图人物和画风。{actor['identity']}。"
                  f"{s['event']}。{row['camera']}。{row['action']}。{row['expression']}。{row['landing']}。"
                  + frame + end + speech + '手指及道具连续，不露牌点，不加字幕、水印、音乐、切镜或数字变焦。')
        p = media(d,k).parent
        p.mkdir(parents=True,exist_ok=True)
        recipe = dict(s,id=k,actor=d.name,refs=refs,audio=audio,text=text,model='ME-MiniMax-H3-768P')
        if (p/'master.mp4').exists() or (ROOT/'docs/private'/f'888-{d.name}-{k}.task').exists():
            need(read(p/'recipe.json')==recipe and (p/'prompt.txt').read_text()==prompt, k+' already submitted, archive before retake')
            continue
        save(p/'recipe.json',recipe)
        (p/'prompt.txt').write_text(prompt)
    index = d/'h3.json'
    if only and index.exists():
        keys_on_disk = set(read(index)) | set(keys)
        save(index,[k for k in MOVIES if k in keys_on_disk and k!='T11'])
    else:
        save(index,keys)
    print('Prepared',len(keys),'shots')


def duration(path):
    with wave.open(str(path),'rb') as wav:
        need(wav.getsampwidth()==2 and wav.getnchannels() in (1,2), path)
        return wav.getnframes()/wav.getframerate()


def finish_voice(d):
    for k in actor_slots(d):
        if k[0]!='V': continue
        out = media(d,k)
        src = out.parent/'raw'/out.name
        if not src.exists() or out.exists(): continue
        tmp = out.with_suffix('.tmp.wav')
        subprocess.run(['ffmpeg','-v','error','-y','-i',str(src),'-af',
            'silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.04,areverse,silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.07,areverse,loudnorm=I=-17:TP=-2:LRA=8',
            '-ar','24000','-ac','1','-c:a','pcm_s16le',str(tmp)],check=True)
        need(duration(tmp)>.12,k)
        tmp.replace(out)


def probe(path):
    streams = json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',str(path)]))['streams']
    video = [v for v in streams if v['codec_type']=='video']
    need(len(video)==1 and (path.suffix!='.ogv' or len(streams)==1),path)
    return video[0]


def check_video(path, size, frames, fps=24):
    v = probe(path)
    need(v['codec_name']=='theora' and v['r_frame_rate']==f'{fps}/1' and
         (v['width'],v['height'])==size and abs(float(v['duration'])-frames/fps)<.001,path)


def check_art(path, key):
    with path.open('rb') as f:
        need(f.read(8)==bytes.fromhex('89504e470d0a1a0a'),path)
        f.seek(16)
        w,h = struct.unpack('>II',f.read(8))
        tw,th = SLOTS[key]['size']
        need(w>=tw and h>=th and w*th==h*tw,f"{key} expected {tw}×{th} minimum at same aspect")
    subprocess.run(['ffmpeg','-v','error','-xerror','-i',str(path),'-frames:v','1','-f','null','-'],check=True)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def cut(d, keys):
    """Render only requested takes, never change the master or installed base."""
    options = read(d/'cuts.json') if (d/'cuts.json').exists() else {}
    for k in keys:
        room = k in ROOMS
        need(room or k in MOVIES,k)
        if room:
            installed(d)
            need((d/'room-directions.json').exists(),'Missing room-directions.json')
            source = d/'rooms/holdem'/k/'master.mp4'
            out = CLIENT/'assets/cast'/d.name/(k+'.ogv')
            spec = dict(ratio='9:16',length=2,voice=None)
            opts = read(d/'room-directions.json')[k]
        else:
            source = media(d,'C03' if k=='T11' else k).with_name('master.mp4')
            out = media(d,k)
            spec = SLOTS[k]
            opts = options.get(k,{})
        need(source.is_file(),source)
        v = probe(source)
        size = SIZES[spec['ratio']]
        need(v['avg_frame_rate']=='24/1' and abs(v['width']/v['height']-size[0]/size[1])<.04
             and v['width']>=size[0] and v['height']>=size[1],source)
        count = round(spec['length']*24)
        first = opts.get('first',int(v['nb_frames'])-count if k=='T11' else 0)
        need(isinstance(first,int) and 0<=first<=int(v['nb_frames'])-count,k+' cut range')
        voice = spec['voice'] or ''
        delay = opts.get('delay',.35) if voice else 0
        if voice:
            need(0<=delay and delay+duration(media(d,voice))+.05<=count/24,k+' adjust voice/cut')
        out.parent.mkdir(parents=True,exist_ok=True)
        tmp = out.with_suffix('.tmp.ogv')
        filters = [f'scale={size[0]}:{size[1]}:force_original_aspect_ratio=increase:flags=lanczos',
                   f'crop={size[0]}:{size[1]}','setsar=1','format=yuv420p']
        if 'crop' in opts:
            w,h,x,y = opts['crop']
            need(all(isinstance(n,int) and n>=0 and n%2==0 for n in (w,h,x,y)) and
                 w>=size[0] and h>=size[1] and x+w<=v['width'] and y+h<=v['height'] and
                 w*size[1]==h*size[0], k+' invalid crop')
            filters.insert(0,f'crop={w}:{h}:{x}:{y}')
        chain = [f'trim=start_frame={first}:end_frame={first+count}','setpts=PTS-STARTPTS']+filters
        ff = os.getenv('FFMPEG') or shutil.which('ffmpeg',path='/opt/homebrew/opt/ffmpeg-full/bin') or 'ffmpeg'
        subprocess.run([ff,'-v','error','-nostdin','-y','-i',str(source),'-vf',','.join(chain),
                        '-an','-fps_mode','passthrough','-c:v','libtheora','-q:v','8',str(tmp)],check=True)
        check_video(tmp,size,count)
        tmp.replace(out)
        row = dict(actor=d.name,take=k,frames=count,fps=24,voice=voice,delay=delay,
                   sha256=digest(out),cuts=[dict(source=str(source.relative_to(d)),first=first,count=count,filters=filters)])
        save(source.parent/'room-edit.json' if room else out.parent/'native-edit.json',row)
        print(k,count,'frames',delay,'delay')


def excluded_voices(d):
    path = d/'character.json'
    ids = set(read(path).get('excluded_voice_ids', [])) if path.exists() else set()
    if ids:
        voices = {k for k in SLOTS if k.startswith('V')}
        bound = {SLOTS[k]['voice'] for k in MOVIES} | {read(d/'portrait-directions.json')[k]['voice'] for k in INTROS}
        need(ids <= voices and not ids & bound, 'Invalid or bound voice excluded')
        for event in CUES:
            need(sum(SLOTS[k]['event']==event for k in voices-ids)>=2, event+' needs alternate takes')
    return ids


def audit(d):
    bank = lines(d)
    item = dict(slug=d.name,voices={},movies={},pools={},art={},sounds={})
    if language := read(d/'character.json').get('language'):
        item['language'] = language
    excluded = excluded_voices(d)
    for k,s in actor_slots(d).items():
        if k in excluded: continue
        f = media(d,k)
        need(f.is_file() and f.stat().st_size>100,k+' missing')
        if k.startswith('V'):
            cue = CUES[s['event']]
            sec = duration(f)
            need(sec>.12 and (cue not in ('bet','raise','fold','check','call','reraise') or sec<=1.7), k+' duration')
            item['voices'].setdefault(cue,[]).append(dict(f=d.name+'/'+f.name,id=k,d=round(sec,4),t=bank[k]['text']))
        elif k.startswith('M'):
            need(duration(f)>.1,k)
            item['sounds'][k]=s['event']
        elif k[0]=='P':
            check_art(f,k)
            item['art'][k]=s['event']
        else:
            edit = read(f.parent/'native-edit.json')
            sec = s['length']
            need(edit['actor']==d.name and edit['take']==k and edit['sha256']==digest(f) and
                 edit['frames']==round(sec*24) and edit['fps']==24 and edit['voice']==(s['voice'] or ''),k)
            if k!='T11':
                rec = read(f.parent/'recipe.json')
                need(all(rec[a]==s[a] for a in ('voice','music','ratio','length')),k+' binding')
            check_video(f,SIZES[s['ratio']],edit['frames'])
            delay = edit['delay']
            need(delay>=0 and (not s['voice'] or duration(media(d,s['voice']))+delay+.05<=sec),k+' speech timing')
            path = 'res://assets/cast/'+d.name+'/'+f.name
            item['movies'][k]=dict(path=path,seconds=sec,voice=s['voice'] or '',music=s['music'] or '',delay=delay,tempo=1)
            item['pools'].setdefault(k[:3],[]).append(k)
    print('Verified',len(SLOTS)-len(excluded),'slots. Excluded voices:',sorted(excluded))
    return item


def install(d, item):
    assets = CLIENT/'assets'
    manifest = assets/'voices/cast.json'
    cast = read(manifest)
    roster = CLIENT/'scripts/autoload/Characters.gd'
    server = ROOT/'backend/crates/poker-core/src/bot.rs'
    gd, rust = roster.read_text(), server.read_text()
    actors, tail = gd.split('const DEALER: Dictionary',1)
    ids = list(map(int,re.findall(r'"id": (\d+)',actors)))
    n = len(ids)
    names = re.findall(r'"name": "([^"]+)"',actors)
    bot = re.search(r'pub const BOT_NAMES: \[&str; (\d+)\] = (\[.*?\]);',rust,re.S)
    need(bot and int(bot[1])==n and len(names)==n and
         json.loads(re.sub(r',\s*\]',']',bot[2]))==names and
         ids==list(range(n)) and set(cast)==set(map(str,ids)) and n<99,'Review Godot/Rust roster numbering')
    a = read(d/'character.json')
    enc = lambda x: json.dumps(x,ensure_ascii=False)
    if any(v['slug']==d.name for v in cast.values()):
        need(any(v==item for v in cast.values()),'Existing character differs. Review original before replacement.')
        print('Already installed')
        return
    need(enc(a['name']) not in actors and str(n) not in cast,'Name or ID exists')
    need(a['name'].strip() and len(a['glyph'])==1 and a['title'].strip() and a['gender'] in ('m','f'),'Check fighter metadata')
    need(a.get('profile') and a.get('tagline') and isinstance(a.get('story'),list) and
         len(a['story'])>=2 and all(t.strip() for t in a['story']),'Finish character biography')
    fields = dict(id=n, **{k:a[k] for k in ('glyph','name','profile','tagline','story','title','gender')})
    records = read(CUTS)
    need(all(r['actor']!=d.name for r in records),'Existing native cuts')
    records.extend(read(media(d,k).parent/'native-edit.json') for k in MOVIES)
    block = '\t{\n'+''.join(f'\t\t"{k}": {enc(v)},\n' for k,v in fields.items())
    for k in ('color','accent','dark'):
        need(re.fullmatch('#[0-9a-fA-F]{6}',a[k]),k)
        block += f'\t\t"{k}": Color("{a[k]}"),\n'
    block += '\t},\n'
    need(actors.endswith(']\n\n'),'Unexpected roster format')
    excluded = excluded_voices(d)
    for k in actor_slots(d):
        if k in excluded: continue
        f=media(d,k)
        out=assets/('voices' if k.startswith('V') else 'cast')/d.name/f.name
        out.parent.mkdir(parents=True,exist_ok=True)
        if out.exists():
            need(out.read_bytes()==f.read_bytes(),out)
        else:
            shutil.copyfile(f,out)
    cast[str(n)]=item
    save(CUTS,records)
    save(manifest,cast)
    roster.write_text(actors[:-3]+block+']\n\nconst DEALER: Dictionary'+tail)
    updated = f'pub const BOT_NAMES: [&str; {n+1}] = '+enc(names+[a['name']])+';'
    server.write_text(rust[:bot.start()]+updated+rust[bot.end():])
    print('Assigned',n,'Run Godot import and client/server tests.')


def installed(d):
    cast = read(CLIENT/'assets/voices/cast.json')
    matches = [a for a in cast.values() if a['slug']==d.name]
    need(len(matches)==1, 'Install the base pack first')
    return matches[0]


def verify(d):
    """Check the installed library, including the original five without draft files."""
    item = installed(d)
    assets = CLIENT/'assets'
    media_root = assets/'cast'/d.name
    files = [media_root/(k+'.png') for k in item['art']]
    files += [media_root/(k+'.wav') for k in item['sounds']]
    files += [CLIENT/m['path'].removeprefix('res://') for m in item['movies'].values()]
    files += [assets/'voices'/v['f'] for lines in item['voices'].values() for v in lines]
    legacy = d.name in ('zheng-haonan','shan-ya','chen-yao','da-run-fa','li-guorong')
    expected = set(MOVIES)-EXTRA if legacy else set(MOVIES)
    art = {k for k in SLOTS if k.startswith('P')}
    if legacy:
        art.update([f'S{i:02}' for i in range(1,9)]+['P06','P07','P08'])
    need(set(item['art'])==art and set(item['sounds'])=={k for k in SLOTS if k.startswith('M')},'Art/sound slots')
    need(set(item['movies'])==expected and len(files)==len(set(files)), 'Movie slots or duplicate paths')
    for f in files:
        need(f.is_file() and f.stat().st_size>100, f)
    if not legacy:
        for k in art:
            check_art(media_root/(k+'.png'),k)
    rows = [r for r in read(CUTS) if r['actor']==d.name]
    cuts = {r['take']:r for r in rows}
    need(set(cuts)==expected and len(rows)==len(expected),'Native cut records')
    voice_dir = 'zheng' if d.name=='zheng-haonan' else d.name
    excluded = excluded_voices(d)
    slots = actor_slots(d)
    for cue in set(CUES.values()):
        pool = item['voices'][cue]
        need(sorted(v['id'] for v in pool)==sorted(k for k in slots if k not in excluded and k[0]=='V' and CUES[slots[k]['event']]==cue),cue)
        for v in pool:
            need(v['f']==voice_dir+'/'+v['id']+'.wav' and v['t'].strip() and
                 abs(duration(assets/'voices'/v['f'])-v['d'])<.03,v['id'])
    for event in {k[:3] for k in expected}:
        need(sorted(item['pools'][event])==sorted(k for k in expected if k.startswith(event)),event+' pool')
    for k in sorted(expected):
        m, row, spec = item['movies'][k],cuts[k],SLOTS[k]
        path = media_root/(k+'.ogv')
        music = 'B2' if d.name=='zheng-haonan' and k=='C03' else spec['music'] or ''
        need(m['music']==music,k+' music')
        need(m['path']==f'res://assets/cast/{d.name}/{k}.ogv' and m['tempo']==1 and
             m['seconds']==row['frames']/24 and row['fps']==24 and m['delay']==row['delay'] and
             m['voice']==row['voice']==(spec['voice'] or '') and row['sha256']==digest(path),k+' native edit')
        if not legacy or k.startswith(('T05','T06','T07','T08','T09','T10','T11','C02','C03')):
            need(m['seconds']==spec['length'],k+' timing')
        check_video(path,SIZES[spec['ratio']],row['frames'])
    for k in ROOMS:
        check_video(media_root/(k+'.ogv'),SIZES['9:16'],48)
    index = assets/'voices/portraits.json'
    bindings = read(index).get(d.name,{}) if index.is_file() else {}
    missing = [k for k in INTROS if k not in bindings or not (media_root/(k+'-intro.ogv')).is_file()]
    need(not missing,'Missing portrait videos: '+', '.join(missing))
    choices = {v['id']:v for v in item['voices']['select']}
    used = set()
    for k in INTROS:
        p = d/'portraits'/k
        m = bindings.get(k,{})
        need(m.get('path')==f'res://assets/cast/{d.name}/{k}-intro.ogv', k+' not bound')
        need((p/'recipe.json').is_file() and (p/'check.json').is_file(), k+' missing review records')
        rec,check = read(p/'recipe.json'),read(p/'check.json')
        voice = m['voice']
        need(voice in choices and voice not in used and rec['voice']==voice and
             rec['text']==choices[voice]['t'] and rec['actor']==d.name and rec['art']==k, k+' dialogue mismatch')
        used.add(voice)
        need(m['music']==rec['music']==('M02' if k=='P02' else 'M01'), k+' score mismatch')
        need(m['seconds']==4 and m['tempo']==1 and 0<=m['delay'] and
             m['delay']+choices[voice]['d']<=4 and abs(m['delay']-check['delay'])<.01,k+' voice timing')
        need(check['frames']==120 and max(check['first'],check['last'])<7 and
             check['peak']>check['first']+.3,k+' edge frames')
        for f, types in [(media_root/(k+'-intro.ogv'),['video']), (p/'preview.mp4',['audio','video'])]:
            need(f.is_file(),f)
            streams = json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',str(f)]))['streams']
            need(sorted(v['codec_type'] for v in streams)==types and all(abs(float(v['duration'])-4)<.06 for v in streams),f)
            if f.suffix=='.ogv':
                need(streams[0]['codec_name']=='theora' and streams[0]['r_frame_rate']=='30/1',f)
        if not legacy:
            check_video(media_root/(k+'-intro.ogv'),(682,1024),120,30)
    print(d.name,len(files)+5,'installed:',len(files),'base + 3 voiced portraits + 2 room transitions. Review motion and lip sync separately.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command',choices=['init','status','plan','voice','cut','art','audit','install','verify'])
    parser.add_argument('slug')
    parser.add_argument('--only',help='Comma-separated take IDs for plan/cut, or image IDs for art')
    parser.add_argument('--ref',type=Path,action='append')
    parser.add_argument('--name')
    parser.add_argument('--brief')
    args = parser.parse_args()
    need(re.fullmatch('[a-z][a-z0-9-]{1,55}',args.slug),'Use an ASCII slug')
    if args.only is not None:
        need(args.command in ('plan','cut','art') and args.only.strip(),'Use --only with plan, cut or art')
    d=BASE/args.slug
    need(not d.is_symlink(),'Check production directory')
    if args.command=='cut':
        need(args.only,'Choose --only=T07,C03,T11 or --only=room_in,room_out')
        keys = MOVIES if args.only=='base' else args.only.split(',')
        need(all(k in MOVIES or k in ROOMS for k in keys),'Unknown take')
        if any(k in MOVIES for k in keys):
            need((d/'character.json').is_file(),'Do not recut legacy actors')
        cut(d,keys)
        return
    if args.command=='init': init(d,args)
    if args.command=='verify':
        verify(d)
        return
    if not (d/'character.json').is_file():
        need(args.command=='status','Check character folder')
        installed(d)
    if args.command=='art':
        for k in args.only.split(',') if args.only else [k for k in SLOTS if k[0]=='P']:
            need(k in SLOTS and k.startswith('P'),k)
            check_art(media(d,k),k)
            print(k,'checked')
        return
    if args.command=='plan': plan(d,args.only)
    if args.command=='voice': finish_voice(d)
    if args.command in ('audit','install'):
        item=audit(d)
        if args.command=='install': install(d,item)
    if (d/'character.json').is_file():
        draft_status(d)
    index=CLIENT/'assets/voices/portraits.json'
    bindings=read(index).get(d.name,{}) if index.exists() else {}
    missing=[k for k in INTROS if k not in bindings or not (CLIENT/'assets/cast'/d.name/(k+'-intro.ogv')).is_file()]
    print('Portraits',3-len(missing),'/ 3 missing',','.join(missing))
    missing=[k for k in ROOMS if not (CLIENT/'assets/cast'/d.name/(k+'.ogv')).is_file()]
    print('Rooms',2-len(missing),'/ 2 missing',','.join(missing))


def draft_status(d):
    for group in ('P','DCT','V','M'):
        keys=[k for k in actor_slots(d) if k[0] in group]
        missing=[k for k in keys if not media(d,k).is_file()]
        print(group,len(keys)-len(missing),'/',len(keys),'missing',','.join(missing))


if __name__=='__main__':
    main()
