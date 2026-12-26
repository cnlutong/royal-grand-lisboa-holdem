"""Stage the Android HEVC project, optionally exporting a side-by-side test APK."""
import hashlib,json,shutil,subprocess as sp,sys,os,re,zipfile
from pathlib import Path
src=Path(__file__).resolve().parent
client=src.parents[2]/'client-godot'
out=client/'build/hevc'
media=out/'full'
args=sys.argv[1:]
background='--background' in args
if background:
    args.remove('--background')
demo=args==['--reel']
production=args==['--stage-release']
if args and not demo and not production:
    raise SystemExit('Use [--reel] [--background] or --stage-release')
if background:
    if sys.platform!='darwin' or production:
        raise SystemExit('--background is for local macOS test exports only')
    from background import limit_gradle, seed_stage
    # Lower the priority of staging, import and the exporter as a unit.
    if os.environ.get('DP_LOCAL_BACKGROUND')!='1':
        os.execve('/usr/sbin/taskpolicy',['taskpolicy','-c','utility',sys.executable,*sys.argv],
                  dict(os.environ,DP_LOCAL_BACKGROUND='1'))
project=out/'stage'
project.mkdir(exist_ok=True)
godot=os.getenv('GODOT',str(Path.home()/'Desktop/Godot.app/Contents/MacOS/Godot'))
if background:
    seed_stage(client,project)
# Only sync the disposable project under build/. Avoid copying private signing material.
sp.run(['rsync','-a','--delete','--exclude=/build/','--exclude=/.godot/exported/',
        '--exclude=/.godot/export_credentials.cfg','--exclude=/android/build/build/',
        '--exclude=/android/build/.gradle/','--exclude=/android/build/dataLib/build/',
        '--exclude=/android/build/dataLib/src/main/assets/',str(client)+'/',str(project)+'/'],check=True)
def edit(path,old,new):
    s=path.read_text()
    if old not in s: raise ValueError(old)
    path.write_text(s.replace(old,new,1))
catalog={}
expected={}
encoder=(src/'encode_all.py').read_bytes()
for row in json.loads((media/'results.json').read_text()):
    rel=Path(row['path'])
    if rel.is_absolute() or '..' in rel.parts or rel.suffix!='.ogv':raise ValueError(rel)
    original=project/'assets/cast'/rel
    if row['key']!=hashlib.sha256(original.read_bytes()+encoder).hexdigest():
        raise ValueError('Run encode_all.py again for '+str(rel))
    if min(row['scores'])<.978 or row['audio'] and row['scores'][-1]<.99:raise ValueError(row)
    dst=original.with_suffix('.mp4')
    shutil.copyfile((media/rel).with_suffix('.mp4'),dst)
    if row['hash']!=hashlib.sha256(dst.read_bytes()).hexdigest():raise ValueError(dst)
    expected['assets/'+str(dst.relative_to(project))]=dst
    info={k:row[k] for k in ('width','height','seconds','audio')}
    info['file']='res://'+str(dst.relative_to(project))
    catalog['res://'+str(original.relative_to(project))]=info
    original.unlink()
    original.with_suffix('.ogv.uid').unlink(missing_ok=True)
if list((project/'assets').rglob('*.ogv')) or not expected:raise ValueError("Incomplete conversion")
manifest=project/'assets/voices/hevc.json'
manifest.write_text(json.dumps(catalog))
android=project/'android/build'
if background:
    limit_gradle(project)
java=android/'src/main/java/com/godot/game/TableDecoder.java'
shutil.copyfile(src/'TableDecoder.java',java)
shutil.copyfile(src/'DisplayRate.java',java.with_name('DisplayRate.java'))
ndk=Path(os.environ.get('ANDROID_HOME','/opt/homebrew/share/android-commandlinetools'))/'ndk'
cfg=android/'config.gradle'
cfg.write_text(re.sub(r"ndkVersion\s*:\s*'[^']+'","ndkVersion : '"+max(x.name for x in ndk.iterdir() if x.is_dir() and x.name[0].isdigit())+"'",cfg.read_text()))
preset=project/'export_presets.cfg'
edit(preset,'custom_features="direct_apk"','custom_features="direct_apk,all_hevc"')
edit(preset,'include_filter="','include_filter="assets/cast/*/*.mp4, assets/cast/*/table/*.mp4, assets/voices/hevc.json, assets/voices/table-clips.json, ')
if not production:
    edit(preset,'package/unique_name="com.royalgrandlisboa.holdem"','package/unique_name="com.royalgrandlisboa.holdem.hevctest"')
    edit(preset,'package/name="皇家新葡京德扑"','package/name="DP HEVC 测试"')
if demo:
    shutil.copyfile(src/'probe.gd',project/'scripts/HevcProbe.gd')
    (project/'scenes/HevcProbe.tscn').write_text((project/'tests/table_reel.tscn').read_text().replace('tests/table_reel.gd','scripts/HevcProbe.gd'))
    edit(project/'project.godot','res://scenes/AgeGate.tscn','res://scenes/HevcProbe.tscn')
apk=out/('probe.apk' if demo else 'DP-HEVC-test.apk')
sp.run([godot,'--headless','--path',project,'--import'],check=True)
if production:
    print('HEVC release staged',len(expected),project)
    sys.exit(0)
env=os.environ.copy()
env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(Path.home()/'.android/debug.keystore'),
           GODOT_ANDROID_KEYSTORE_RELEASE_USER='androiddebugkey',GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD='android')
sp.run([godot,'--headless','--path',project,'--export-release','Android',apk],env=env,check=True)
with zipfile.ZipFile(apk) as z:
    assert not z.testzip()
    assert z.read('assets/assets/voices/hevc.json')==manifest.read_bytes()
    for name,p in expected.items():
        assert z.read(name)==p.read_bytes()
        assert name.rsplit('.',1)[0]+'.ogv' not in z.namelist()
    if any(n.endswith('.ogv') for n in z.namelist()):raise ValueError('Legacy video in archive')
    if set(expected)!={n for n in z.namelist() if n.endswith('.mp4')}:raise ValueError('Video set mismatch')
    print('HEVC archive verified',len(expected),apk,apk.stat().st_size/1048576)
