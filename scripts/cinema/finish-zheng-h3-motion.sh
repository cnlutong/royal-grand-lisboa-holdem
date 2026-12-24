#!/usr/bin/env bash
# H3 motion take, source at 24 fps. No API calls or runtime changes.
set -euo pipefail
cd "$(dirname "$0")/../../docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3-motion"
ff(){ ffmpeg -loglevel error -y "$@"; }
# Keep all speech frames, alternate frames for the lead-in and shove.
ff -i master.mp4 -an -vf "select='lt(n,86)*(between(n,24,45)+not(mod(n,2)))',settb=1/30,setpts=N,scale=1324:756,pad=1344:756:10:0,fillborders=left=10:right=10:mode=smear,setsar=1" -r 30 -pix_fmt yuv420p -c:v libx264 -crf 14 -movflags +faststart clean.mp4
# Match the approved cut's music and effects bed. Source frame 38 becomes 26.
ff -i clean.mp4 -i ../h3/score.wav -i ../../../voice-mimo-full/V34.wav \
-filter_complex '[2:a]adelay=467:all=1,volume=3dB[v];[1:a][v]amix=inputs=2:duration=first:normalize=0[a]' -map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -movflags +faststart zheng-allin-h3-motion.mp4
