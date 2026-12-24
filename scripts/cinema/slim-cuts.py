"""Stage smaller Theora encodes from the approved frame edits. Use --install to apply."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp

ROOT = Path(__file__).resolve().parents[2]
MASTER = ROOT / 'docs/characters/cinema-v1/production'
CAST = ROOT / 'client-godot/assets/cast'
OUT = ROOT / 'client-godot/build/slim-cuts'
INDEX = Path(__file__).with_name('native-cuts.json')
FF = os.getenv('FFMPEG', '/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg')
if not Path(FF).is_file():
    FF = 'ffmpeg'


def encode(record):
    relative = Path(record['actor']) / (record['take'] + '.ogv')
    old, new = CAST / relative, OUT / relative
    new.parent.mkdir(exist_ok=True, parents=True)
    if hashlib.sha256(old.read_bytes()).hexdigest() != record['sha256']:
        raise ValueError(f'Unexpected edit in {old}')
    width, height = sp.check_output([
        'ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries',
        'stream=width,height', '-of', 'csv=p=0', old], text=True).strip().split(',')
    cmd = [FF, '-nostdin', '-v', 'error', '-y', '-filter_complex_threads', '1']
    graph = []
    for i, cut in enumerate(record['cuts']):
        cmd.extend(['-threads', '2', '-i', MASTER / record['actor'] / cut['source']])
        start = cut['first']
        filters = [f'trim=start_frame={start}:end_frame={start + cut["count"]}',
                   'setpts=PTS-STARTPTS', *cut['filters']]
        if filters[-1] != 'format=yuv420p':
            filters += [f'scale={width}:{height}:flags=lanczos', 'setsar=1', 'format=yuv420p']
        graph.append(f'[{i}:v]' + ','.join(filters) + f'[v{i}]')
    label = '[v0]'
    if len(graph) == 2:
        graph.append('[v0][v1]concat=n=2:v=1:a=0[out]')
        label = '[out]'
    sp.run(cmd + ['-filter_complex', ';'.join(graph), '-map', label, '-an',
                  '-fps_mode', 'passthrough', '-c:v', 'libtheora', '-q:v', '6', new], check=True)
    log = sp.run([FF, '-nostdin', '-xerror', '-threads', '1', '-i', old,
                  '-threads', '1', '-i', new, '-filter_complex_threads', '1',
                  '-filter_complex', 'ssim=shortest=1', '-f', 'null', '-'],
                 stderr=sp.PIPE, text=True, check=True).stderr
    score = float(re.findall(r'All:([0-9.]+)', log)[-1])
    stream = json.loads(sp.check_output([
        'ffprobe', '-v', 'error', '-show_streams', '-of', 'json', new]))['streams'][0]
    if (stream['r_frame_rate'] != f"{record['fps']}/1" or
            abs(float(stream['duration']) * record['fps'] - record['frames']) > .01 or
            (stream['width'], stream['height']) != (int(width), int(height))):
        raise ValueError(f'Timing or dimensions changed for {relative}')
    saved = old.stat().st_size - new.stat().st_size
    return relative, score, saved


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--install', action='store_true')
    args = parser.parse_args()
    records = json.loads(INDEX.read_text())
    selected = []
    with ThreadPoolExecutor(6) as pool:
        for record, (path, score, saved) in zip(records, pool.map(encode, records)):
            print(path, score, saved, flush=True)
            if score >= .97 and saved > 0:
                selected.append((record, path, saved))
    print(len(selected), 'clips saving', sum(s for _, _, s in selected), 'bytes')
    if args.install:
        for record, path, _ in selected:
            shutil.copyfile(OUT / path, CAST / path)
            record['sha256'] = hashlib.sha256((CAST / path).read_bytes()).hexdigest()
        INDEX.write_text(json.dumps(records, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
