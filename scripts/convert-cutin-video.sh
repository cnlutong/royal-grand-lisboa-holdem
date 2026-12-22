#!/usr/bin/env bash
set -euo pipefail

# Convert any AI-generated MP4/MOV/WebM Cut-In clip into a mobile-friendly
# Godot 4 native Ogg Theora (.ogv) asset:
# - Strips audio (-an) so Godot AudioManager owns voice & SFX timing
# - Center-crops to 9:16 portrait (default 720x1280 @ 24fps)
# - Supports optional playback speed-up (e.g. 1.22) and start offset
# - Targets compact file size (~1.2–2.4 MB for a 3s clip)
#
# Usage:
#   ./scripts/convert-cutin-video.sh <input.mp4> <hero_id> [kind] [src_duration] [speed] [start_sec]
# Examples:
#   ./scripts/convert-cutin-video.sh docs/characters/cutin_poc/hero_0/raw_gemini.mp4 0 ult 3.75 1.22 0
#   ./scripts/convert-cutin-video.sh ~/Downloads/longge_allin.mp4 0 allin 3.2

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <input_video> <hero_id> [kind=ult|allin|win|win3|win4|lose] [src_duration=3.5] [speed=1.0] [start_sec=0]"
  exit 1
fi

INPUT="$1"
HERO_ID="$2"
KIND="${3:-ult}"
SRC_DUR="${4:-3.5}"
SPEED="${5:-1.0}"
START_SEC="${6:-0}"

# Prefer Homebrew ffmpeg-full (includes libtheora), fallback to PATH ffmpeg
if [[ -x "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg" ]]; then
  FFMPEG="/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
elif [[ -x "/usr/local/opt/ffmpeg-full/bin/ffmpeg" ]]; then
  FFMPEG="/usr/local/opt/ffmpeg-full/bin/ffmpeg"
elif command -v ffmpeg >/dev/null 2>&1; then
  FFMPEG="$(command -v ffmpeg)"
else
  echo "Error: ffmpeg not found. Install via: brew install ffmpeg-full"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="$ROOT_DIR/client-godot/assets/videos/cutin"
mkdir -p "$OUT_DIR"
OUT_PATH="$OUT_DIR/hero_${HERO_ID}_${KIND}.ogv"

VF="setpts=PTS/${SPEED},scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,fps=24"

echo "Converting $INPUT -> $OUT_PATH (start=${START_SEC}s, src_dur=${SRC_DUR}s, speed=${SPEED}x, 720x1280 @ 24fps, silent)..."
"$FFMPEG" -y -ss "$START_SEC" -t "$SRC_DUR" -i "$INPUT" \
  -an \
  -vf "$VF" \
  -c:v libtheora \
  -q:v 7 \
  -pix_fmt yuv420p \
  "$OUT_PATH"

SIZE_KB=$(du -k "$OUT_PATH" | cut -f1)
echo "Done! Saved $OUT_PATH (${SIZE_KB} KB)"
