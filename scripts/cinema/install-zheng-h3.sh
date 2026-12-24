#!/usr/bin/env bash
# Install the reviewed short take only. No API requests.
set -euo pipefail
cd "$(dirname "$0")/../.."
src=docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3-motion/b2
dst=client-godot/assets/cast/zheng-haonan
F="${FFMPEG:-/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg}"
[[ -x "$F" ]] || F=ffmpeg
mkdir -p "$dst"
temp=$(mktemp -d)
trap 'rm -f "$temp/clip.ogv"; rmdir "$temp"' EXIT
"$F" -loglevel error -i "$src/clean.mp4" -an -vf scale=1024:576:flags=lanczos -c:v libtheora -q:v 9 -pix_fmt yuv420p "$temp/clip.ogv"
[[ "$(ffprobe -v error -select_streams v -count_frames -show_entries stream=width,height,r_frame_rate,nb_read_frames -of csv=p=0 "$temp/clip.ogv")" == "1024,576,30/1,60" ]]
[[ "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$src/score.wav")" == "2.000000" ]]
cp "$temp/clip.ogv" "$dst/C03.ogv"
cp "$src/score.wav" "$dst/B2.wav"
