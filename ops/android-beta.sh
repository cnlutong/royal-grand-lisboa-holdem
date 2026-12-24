#!/usr/bin/env bash
# Build the signed APK without storing credentials in Godot project files.
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-$HOME/Desktop/Godot.app/Contents/MacOS/Godot}"
tools="${ANDROID_BUILD_TOOLS:-/opt/homebrew/share/android-commandlinetools/build-tools/36.0.0}"
out="$PWD/client-godot/build/android"
mkdir -p "$out"
touch client-godot/build/.gdignore
node scripts/convert-voices-godot.mjs
tmp=$(mktemp -d "$out/.export.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
apk=DP-1.1.0-beta.1.apk
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$PWD/docs/private/android-release.p12" \
GODOT_ANDROID_KEYSTORE_RELEASE_USER=hjxpj \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat docs/private/android.pass)" \
"$godot" --headless --path client-godot --export-release Android "$tmp/$apk"
"$tools/apksigner" verify --verbose --print-certs "$tmp/$apk"
"$tools/zipalign" -c -P 16 4 "$tmp/$apk"
python3 ops/check-android.py "$tmp/$apk"
mv "$tmp/$apk" "$out/"
cd "$out"
shasum -a 256 "$apk" > "$apk.sha256"
