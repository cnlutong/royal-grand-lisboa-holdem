"""Flag short/absent voicing for listening. Only analyze the original audio, never reconstruct."""
import json,subprocess as sp
from pathlib import Path
import numpy as np
root=Path(__file__).resolve().parents[2]
src=root/'docs/characters/cinema-v1/production'
def voiced(file):
    samples=np.frombuffer(sp.check_output(['ffmpeg','-v','error','-i',file,'-vn','-ar','8000','-ac','1','-f','f32le','-']),np.float32)
    windows=np.lib.stride_tricks.sliding_window_view(samples,320)[::80].copy()
    windows-=windows.mean(axis=1,keepdims=True)
    windows=np.diff(windows,axis=1)
    power=np.abs(np.fft.rfft(windows,640))**2
    acf=np.fft.irfft(power)
    pitch=acf[:,18:121].max(axis=1)/(acf[:,0]+1e-8)
    return int(((pitch>.34)&(acf[:,0]>.00008)).sum())
for path in sorted(src.glob('*/table-v2/*/take.ogv')):
    recipe=json.loads((path.parent/'recipe.json').read_text())
    if not recipe['line']:continue
    report=path.parent/'audio-check.json'
    if report.exists() and report.stat().st_mtime>path.stat().st_mtime:
        data=json.loads(report.read_text())
    else:
        data=dict(reference=voiced(path.parent/'line.wav'),take=voiced(path))
        report.write_text(json.dumps(data))
    if data['take']<max(7,data['reference']*.4): print(recipe['actor'],recipe['id'],recipe['text'],data,flush=True)
