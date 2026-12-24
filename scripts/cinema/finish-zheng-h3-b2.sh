#!/usr/bin/env bash
# Rebuild approved B2 from the original H3 take. Install separately.
set -euo pipefail
cd "$(dirname "$0")/../../docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3-motion"
ff(){ ffmpeg -y -loglevel error "$@"; }
mkdir -p b2
# 11 + 22 + 24 + 3 frames. Keep the final 3 frames at single steps to ease out.
ff -i master.mp4 -an -vf "select='between(n,2,95)*(not(mod(n,2))+between(n,24,45)+gte(n,93))',settb=1/30,setpts=N,scale=1324:756,pad=1344:756:10:0,fillborders=left=10:right=10:mode=smear,setsar=1" -r 30 -pix_fmt yuv420p -c:v libx264 -crf 14 -movflags +faststart b2/clean.mp4
ff -i ../../../audio/M03.wav -i ../../../audio/M06.wav -i ../h3/master.mp4 \
-filter_complex '[0:a]volume=-9dB,afade=in:d=0.07,afade=out:st=1.48:d=0.52:curve=hsin[m];[1:a]volume=-1dB,adelay=545:all=1[c];[2:a]atrim=start=1.15:end=1.49,asetpts=PTS-STARTPTS,afade=out:st=0.25:d=0.08,adelay=392:all=1[b];[m][c][b]amix=inputs=3:normalize=0,afade=out:st=1.83:d=0.17' -t 2 -ar 48000 -ac 2 b2/score.wav
# Source frame 38 becomes 25. Align the vowel 400ms into V34.
ff -i b2/clean.mp4 -i b2/score.wav -i ../../../voice-mimo-full/V34.wav \
-filter_complex '[2:a]adelay=433:all=1,volume=3dB[v];[1:a][v]amix=inputs=2:duration=first:normalize=0[a]' -map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -movflags +faststart b2/zheng-allin-b2.mp4
