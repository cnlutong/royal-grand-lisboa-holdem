#!/usr/bin/env bash
# One continuous take. Timing is specific to the first approved-for-review H3 render.
set -euo pipefail
cd "$(dirname "$0")/../../docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3"
ff(){ ffmpeg -y -loglevel error "$@"; }
# Keep the entire height. Extend each side with a narrow edge for exact 16:9.
ff -i master.mp4 -an -vf 'trim=start_frame=6:end_frame=60,settb=1/30,setpts=N,scale=1324:756,pad=1344:756:10:0,fillborders=left=10:right=10:mode=smear,setsar=1' -r 30 -pix_fmt yuv420p -c:v libx264 -crf 14 -movflags +faststart clean.mp4
ff -i ../../../audio/M03.wav -i ../../../audio/M06.wav -i master.mp4 \
-filter_complex '[0:a]volume=-9dB,afade=in:d=0.07,afade=out:st=1.35:d=0.45[m];[1:a]volume=-1dB,adelay=450:all=1[c];[2:a]atrim=start=1.15:end=1.49,asetpts=PTS-STARTPTS,afade=out:st=0.25:d=0.08,adelay=425:all=1[b];[m][c][b]amix=inputs=3:normalize=0,afade=out:st=1.6:d=0.2' -t 1.8 -ar 48000 -ac 2 score.wav
# Source frame 42 opens on "ya" around 1.20s after retiming; V34 opens ~0.40s in.
ff -i clean.mp4 -i score.wav -i ../../../voice-mimo-full/V34.wav \
-filter_complex '[2:a]adelay=800:all=1,volume=3dB[v];[1:a][v]amix=inputs=2:duration=first:normalize=0[a]' -map 0:v -map '[a]' -c:v copy -c:a aac -b:a 192k -movflags +faststart zheng-allin-h3.mp4
