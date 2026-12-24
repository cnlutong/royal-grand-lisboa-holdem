"""Generate selected replacement lines. Old recordings remain in rejected/."""
from pathlib import Path
import json,shutil,subprocess as sp,sys
root=Path(__file__).resolve().parents[2]
base=root/'docs/characters/cinema-v1/production'
changes=json.loads(Path(__file__).with_name('encore-edits.json').read_text())
for a,overrides in changes.items():
 if sys.argv[1:] and a not in sys.argv[1:]: continue
 ids=['V'+n for n,change in overrides.items() if 'style' in change or 'text' in change or 'prefix' in change]
 if not ids:continue
 out=base/a/'voice-encore'
 for k in ids:
  backup=out/'rejected'/k
  if not backup.exists():
   backup.mkdir(parents=True)
   for suffix in ['.wav','.wav.hash']:
    f=out/'raw'/(k+suffix)
    if f.exists():shutil.move(f,backup/f.name)
 sp.run(['node','scripts/voices/cinema.mjs',a,'--encore','--ids='+','.join(ids)],cwd=root,check=True)
 sp.run(['python3','scripts/voices/finish-zheng.py',a,'--encore'],cwd=root,check=True)
