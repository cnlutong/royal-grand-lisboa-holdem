#!/usr/bin/env bash
# Review only. Two 54-frame shots, synchronized in one video, repeated at half speed.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=docs/characters/cinema-v1/production/zheng-haonan/c03/performance
f="${FFMPEG:-/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg}"
[[ -x "$f" ]] || f=ffmpeg
font=client-godot/assets/fonts/NotoSansSC-Bold.otf
label="drawtext=fontfile=$font:fontsize=27:fontcolor=0xffe6b2:x=24:y=14"
speed="drawtext=fontfile=$font:fontsize=22:fontcolor=0xb3c3b9:x=w-tw-25:y=17"
"$f" -hide_banner -loglevel error -y -i "$d/h3/zheng-allin-h3.mp4" -i "$d/h3-motion/zheng-allin-h3-motion.mp4" \
-filter_complex "
[0:v]scale=960:540,setsar=1,pad=960:596:0:56:color=0x0b1917,$label:text='A    原版   /   固定机位'[a];
[1:v]scale=960:540,setsar=1,pad=960:596:0:56:color=0x0b1917,$label:text='B    增强版   /   电影特写'[b];
[a][b]vstack=inputs=2:shortest=1,split=3[fast][second][slow];
[fast]setpts=PTS-STARTPTS,$speed:text='原速    听 A 版'[normal];
[second]setpts=PTS-STARTPTS,$speed:text='原速    听 B 版'[normalb];
[slow]setpts=2*(PTS-STARTPTS),fps=30,tpad=stop_mode=clone:stop=2,trim=end_frame=108,$speed:text='慢放   0.5×'[half];
[normal][normalb][half]concat=n=3:v=1:a=0,format=yuv420p[out];
[0:a]atrim=end=1.8,asetpts=PTS-STARTPTS[aa];
[1:a]atrim=end=1.8,asetpts=PTS-STARTPTS[bb];
[aa][bb]concat=n=2:v=0:a=1,apad=whole_dur=7.2[sound]" \
-map '[out]' -map '[sound]' -t 7.2 -r 30 -c:v libx264 -crf 15 -c:a aac -b:a 192k -movflags +faststart "$d/h3-motion/compare.mp4"
