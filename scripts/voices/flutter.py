#!/usr/bin/env python3
"""Detect the 50 Hz volume flutter left by the old pause-squeeze bug.

Decodes every clip in the manifest (macOS afconvert) and compares the 50 Hz
component of its 1 ms loudness envelope with the neighbouring frequencies.
Clean clips sit around 1; affected ones are 5-15. Prints the bad files as a
comma list usable with generate.mjs --files=...
"""
import cmath, json, math, os, struct, subprocess, sys, tempfile, wave

ROOT = os.path.join(os.path.dirname(__file__), '..', '..', 'packages', 'client', 'public', 'voices')
THRESH = float(sys.argv[1]) if len(sys.argv) > 1 else 3.0

def ratio(path):
    with tempfile.NamedTemporaryFile(suffix='.wav') as t:
        subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16', path, t.name], check=True)
        w = wave.open(t.name)
        sr, n, ch = w.getframerate(), w.getnframes(), w.getnchannels()
        d = struct.unpack('<%dh' % (n * ch), w.readframes(n))[::ch]
    hop = sr // 1000
    env = [sum(abs(x) for x in d[i:i + hop]) / hop for i in range(0, len(d) - hop, hop)]
    if len(env) < 200:
        return 0.0
    m = sum(env) / len(env)
    e = [x - m for x in env]
    mag = lambda f: abs(sum(v * cmath.exp(-2j * math.pi * f * t / 1000) for t, v in enumerate(e)))
    ref = sum(mag(f) for f in (38, 42, 44, 56, 58, 62)) / 6 or 1
    return mag(50) / ref

man = json.load(open(os.path.join(ROOT, 'manifest.json')))
bad = []
for cues in man['chars'].values():
    for lst in cues.values():
        for c in lst:
            r = ratio(os.path.join(ROOT, c['f']))
            if r > THRESH:
                bad.append((c['f'], r))
for f, r in sorted(bad):
    print(f'{f}\t{r:.1f}', file=sys.stderr)
print(f'{len(bad)} affected', file=sys.stderr)
print(','.join(f for f, _ in sorted(bad)))
