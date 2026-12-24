#!/usr/bin/env bash
# Run with Godot 4.8 and an imported client-godot project.
set -euo pipefail
cd "$(dirname "$0")/../client-godot"
godot="${GODOT:-godot}"
project=$(mktemp -d)
server=""
proxy=""
cleanup() {
    if [[ -n "$proxy" ]]; then
        kill "$proxy" 2>/dev/null || true
        wait "$proxy" 2>/dev/null || true
    fi
    if [[ -n "$server" ]]; then
        kill "$server" 2>/dev/null || true
        wait "$server" 2>/dev/null || true
    fi
    rm -rf "$project"
}
trap cleanup EXIT
for item in .godot addons assets default_bus_layout.tres icon.svg icon.svg.import scenes scripts tests; do
    ln -s "$PWD/$item" "$project/$item"
done
sed "s@^config/name=.*@config/name=\"DP-test-$(basename "$project")\"@" project.godot > "$project/project.godot"
(cd ../backend && cargo build --bin poker-server)
PORT=39671 BIND_ADDR=127.0.0.1 PLAYER_DB=:memory: ../backend/target/debug/poker-server &
server=$!
sleep .3
kill -0 "$server"
if [[ $# -eq 0 ]]; then set -- network_recovery; fi
for scene in "$@"; do
    if [[ "$scene" == weak_link ]]; then
        node ../scripts/weak-link.mjs &
        proxy=$!
        sleep .4
        kill -0 "$proxy"
    fi
    "$godot" --headless --path "$project" "res://tests/$scene.tscn"
done
