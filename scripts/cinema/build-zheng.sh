#!/usr/bin/env bash
# From repo root. Requires Blender 5, Node, ffmpeg with libtheora + libx264.
set -euo pipefail
export C03_TMP="${C03_TMP:-/tmp/dp-c03}"
mkdir -p "$C03_TMP"
T="$C03_TMP"
F="${FFMPEG:-/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg}"
D=docs/characters/cinema-v1/production/zheng-haonan
R="$T/legacy-runtime" # Archived storyboard only. Never overwrite the H3 release.
mkdir -p "$D/c03" "$R"
if [[ "${REUSE_FRAMES:-0}" != 1 ]]; then
 npm install --prefix "$T" @napi-rs/canvas@1.2.1
 blender -b --python-exit-code 1 -P scripts/cinema/chips.py
 NODE_PATH="$T/node_modules" node scripts/cinema/zheng.cjs
fi
ff(){ "$F" -loglevel error -y "$@"; }
ff -framerate 30 -i "$T/frame%04d.png" -pix_fmt yuv420p -c:v libtheora -q:v 8 -an "$R/hero_0_allin.ogv"
# Hit on the cut to the clay stacks, sub drop on the title. No voice in the SFX stem.
ff -i "$D/audio/M03.wav" -i "$D/audio/M06.wav" -f lavfi -i "aevalsrc=0.46*sin(2*PI*(50*t+4*(1-exp(-38*t))))*exp(-9*t):d=0.6:s=48000" -f lavfi -i "anoisesrc=color=pink:duration=0.48:seed=73" \
-filter_complex "[0:a]volume=-7dB,afade=t=out:st=1.36:d=0.44[m];[1:a]volume=-4dB,adelay=600:all=1[c];[2:a]adelay=1133:all=1[b];[3:a]lowpass=f=1800,afade=in:d=0.32,afade=out:st=0.32:d=0.16,volume=-5dB,adelay=267:all=1[w];[m][c][b][w]amix=inputs=4:normalize=0,afade=out:st=1.60:d=0.20" -t 1.8 -ar 48000 -ac 2 "$R/zheng_c03.wav"
ff -framerate 30 -i "$T/frame%04d.png" -i "$R/zheng_c03.wav" -i client-godot/assets/voices/zheng/V34.wav -filter_complex "[1:a][2:a]amix=inputs=2:normalize=0:duration=first" -vf 'fade=in:nb_frames=2,fade=out:start_frame=50:nb_frames=4' -c:v libx264 -pix_fmt yuv420p -crf 15 -c:a aac -b:a 192k -movflags +faststart "$D/c03/zheng-allin.mp4"
