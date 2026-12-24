#!/bin/bash
# Keep the two ICE ports mapped on the default gateway. Leave all other rules alone.
set -euo pipefail
read -r gateway address < <(ip -4 route get 1.1.1.1 | awk '/via/ {print $3,$7; exit}')
test -n "$gateway" && test -n "$address"
status=$(upnpc -m "$address" -s)
url=$(awk -v prefix="http://$gateway:" '$1=="desc:" && index($2,prefix)==1 {print $2; exit}' <<<"$status")
test -n "$url"
external=$(awk '/^ExternalIPAddress = / {print $3}' <<<"$status")
python3 -c 'import ipaddress,sys; assert ipaddress.IPv4Address(sys.argv[1]).is_global' "$external"
for rule in '7882 UDP' '7881 TCP'; do
    read -r port proto <<<"$rule"
    upnpc -u "$url" -e 'HJXPJ LiveKit' -a "$address" "$port" "$port" "$proto" 3600 |
        grep -Fq ":$port $proto is redirected to internal $address:$port "
done
printf 'LIVEKIT_NODE_IP=%s\n' "$external" > /run/hjxpj-ice/next
mv /run/hjxpj-ice/next /run/hjxpj-ice/node.env
