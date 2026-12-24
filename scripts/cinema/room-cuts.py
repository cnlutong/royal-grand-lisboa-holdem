"""Install the ten native portrait shots from cast-888.mjs --rooms."""
from pathlib import Path
import argparse
import json
import os
import shutil
import subprocess

root = Path(__file__).resolve().parents[2]
production = root / 'docs/characters/cinema-v1/production'
assets = root / 'client-godot/assets'
ffmpeg = os.getenv('FFMPEG') or shutil.which('ffmpeg', path='/opt/homebrew/opt/ffmpeg-full/bin') or 'ffmpeg'
cast = json.loads((assets / 'voices/cast.json').read_text())
# Original-speed two-second windows. Keep the push, or the farewell and turn.
starts = {
    'zheng-haonan': {'room_in': .23, 'room_out': .85},
    'shan-ya': {'room_in': .36, 'room_out': .53},
    'chen-yao': {'room_in': .27, 'room_out': .82},
    'da-run-fa': {'room_in': .36, 'room_out': .46},
    'li-guorong': {'room_in': .18, 'room_out': .39},
}


# Original masters contain the wrong game. Keep only the doorway in these cuts.
doorway = {
    'zheng-haonan': ((.06, .937), (.065, .778)),
    'shan-ya': ((.08, .807), (.005, .88)),
    'chen-yao': ((.11, .896), (.02, .902)),
    'da-run-fa': ((.095, .9), (.03, .864)),
    'li-guorong': ((.075, .859), (.015, .902)),
}


def install(actor, name, doorway_only=False):
    base = production / actor / 'rooms'
    source = (base if doorway_only else base / 'holdem') / name / 'master.mp4'
    target = assets / 'cast' / actor / (name + '.ogv')
    stream = json.loads(subprocess.check_output([
        'ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_streams', '-of', 'json', source
    ]))['streams'][0]
    if abs(stream['width'] / stream['height'] - 9/16) > .02:
        raise ValueError(f'Expected native portrait video: {source}')
    start = starts[actor][name]
    if start < 0 or start + 2 > float(stream['duration']):
        raise ValueError(f'Invalid two-second cut: {source}')
    # Preserve the camera move and depth of field from a single take.
    framing = ('fps=24,scale=576:1024:flags=lanczos:force_original_aspect_ratio=increase,'
               'crop=576:1024')
    if doorway_only:
        top, bottom = doorway[actor][int(name == 'room_out')]
        height = bottom - top
        framing = (f'crop=ih*{height}*9/16:ih*{height}:(iw-ow)/2:ih*{top},'
                   'scale=576:1024:flags=lanczos')
    filters = f'trim=start={start}:duration=2,setpts=PTS-STARTPTS,{framing},setsar=1,format=yuv420p'
    stage = target.with_suffix('.tmp.ogv')
    subprocess.run([ffmpeg, '-v', 'error', '-y', '-i', source, '-vf', filters,
                    '-an', '-c:v', 'libtheora', '-q:v', '7', stage], check=True)
    stage.replace(target)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--doorway-only', action='store_true', help='Reframe the original door shots')
    args = parser.parse_args()
    for actor_id in range(5):
        for shot in ('room_in', 'room_out'):
            install(cast[str(actor_id)]['slug'], shot, args.doorway_only)
