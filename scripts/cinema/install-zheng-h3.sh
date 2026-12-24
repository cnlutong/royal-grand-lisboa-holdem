#!/usr/bin/env bash
# Refresh only the reviewed score. No API requests.
set -euo pipefail
cd "$(dirname "$0")/../.."
src=docs/characters/cinema-v1/production/zheng-haonan/c03/performance/h3-motion/b2
dst=client-godot/assets/cast/zheng-haonan
# C03 is published together with its timing by native-cuts.py.
[[ "$(ffprobe -v error -select_streams v -show_entries stream=width,height,r_frame_rate,duration -of csv=p=0 "$dst/C03.ogv")" == "1024,576,24/1,3.000000" ]]
[[ "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$src/score.wav")" == "2.000000" ]]
cp "$src/score.wav" "$dst/B2.wav"
