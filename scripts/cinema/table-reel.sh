#!/bin/bash
# Render the actual Godot table composite and original audio for a named sequence.
set -euo pipefail
cd "$(dirname "$0")/../.."
name="${1:?reel name}"
shift
[[ "$name" =~ ^[a-z0-9-]+$ && $# -gt 0 ]]
out="$PWD/docs/characters/cinema-v1/$name.mp4"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd client-godot
"${GODOT:-$HOME/Desktop/Godot.app/Contents/MacOS/Godot}" --write-movie "$work/frame.png" --fixed-fps 24 --quit-after "$((200*$#))" tests/table_reel.tscn -- "$@" | tee "$work/report"
grep -q "Table reel PASS $#" "$work/report"
ffmpeg -v error -y -framerate 24 -i "$work/frame%08d.png" -i "$work/frame.wav" -vf 'crop=426:224:2:0,scale=852:448:flags=lanczos' -c:v libx264 -pix_fmt yuv420p -crf 15 -c:a aac -b:a 192k -shortest -movflags +faststart "$out"
