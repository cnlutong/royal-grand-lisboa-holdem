#!/usr/bin/env bash
# Requires the imported Godot project and cached Cargo dependencies.
set -euo pipefail
if [[ $# -eq 0 ]]; then set -- network_recovery; fi
exec python3 "$(dirname "$0")/verify-table-next.py" --network "$@"
