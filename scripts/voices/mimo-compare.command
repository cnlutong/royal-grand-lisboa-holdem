#!/bin/zsh
set -eu
set +x
cd "${0:A:h}/../.."
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v node >/dev/null && command -v ffmpeg >/dev/null || { echo '需要 Node 和 FFmpeg'; exit 1; }
if [[ ! -f docs/characters/cinema-v1/mimo.local.env && -z "${mimo:-}${MIMO_API_KEY:-}${MIMO:-}${Mimo:-}${XIAOMI_MIMO_API_KEY:-}${MIMO_KEY:-}" ]]; then
  read -rs 'MIMO_API_KEY?请输入小米 MiMo API Key（隐藏输入，仅此次使用） '
  print
  export MIMO_API_KEY
fi
node scripts/voices/cinema.mjs zheng-haonan --compare
unset mimo MIMO_API_KEY MIMO Mimo XIAOMI_MIMO_API_KEY MIMO_KEY
open docs/characters/cinema-v1/production/zheng-haonan/compare.html
