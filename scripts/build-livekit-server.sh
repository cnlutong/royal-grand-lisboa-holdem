#!/usr/bin/env bash
# Optional self-hosted server. Never replaces an installed livekit-server.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
version=1.14.1
sha=89382b8770c6da8e1ee1f5b61144582b152fe42ecc12ccb35b7bba9508767f73
out="${LIVEKIT_SERVER_OUT:-${XDG_CACHE_HOME:-$HOME/.cache}/dp-livekit/server-$version}"
mkdir -p "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d "$out/build.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"
curl -fsSL --retry 3 "https://codeload.github.com/livekit/livekit/tar.gz/refs/tags/v$version" -o server.tar.gz
echo "$sha  server.tar.gz" | shasum -a 256 -c -
tar -xzf server.tar.gz
cd "livekit-$version"
# Isolate git apply even when the requested output is inside another repository.
git init -q
git apply "$root/scripts/patches/livekit-server-ws-close.patch"
export GOWORK=off
go test -mod=readonly ./pkg/service -run '^Test(MarkClientCloseBeforeReply|DrainMessageSource|SignalWritesBoundedAndCloseFailure|WSSignalConnectionMessageSizeLimit)$' -docker=false
go build -mod=readonly -buildvcs=false -o "$work/livekit-server-dp" ./cmd/server
mv "$work/livekit-server-dp" "$out/livekit-server-dp"
echo "$out/livekit-server-dp"
