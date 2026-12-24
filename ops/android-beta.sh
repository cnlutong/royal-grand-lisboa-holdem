#!/usr/bin/env bash
# Build the signed APK without storing credentials in Godot project files.
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-$HOME/Desktop/Godot.app/Contents/MacOS/Godot}"
tools="${ANDROID_BUILD_TOOLS:-/opt/homebrew/share/android-commandlinetools/build-tools/36.0.0}"
out="${ANDROID_OUTPUT_DIR:-$PWD/client-godot/build/android}"
mkdir -p client-godot/build
mkdir -p "$out"
touch client-godot/build/.gdignore
if [[ ! -f client-godot/android/build/src/main/jniLibs/arm64-v8a/libc++_shared.so ]] ||
   ! scripts/build-livekit-ffi.sh --verify-android ||
   ! python3 ops/check-voice-android.py client-godot/addons/godot-livekit/bin; then
  scripts/setup-livekit.sh --android
  "$godot" --headless --path client-godot --import
fi
node scripts/convert-voices-godot.mjs
tmp=$(mktemp -d "$out/.export.XXXXXX")
# AGP silently ships debug sections if the template's exact NDK is missing.
# Use an installed side-by-side NDK for stripping, leaving the template intact.
config=client-godot/android/build/config.gradle
cleanup() {
  if [[ -f "$tmp/config.gradle" ]]; then
    cp "$tmp/config.gradle" "$config"
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT
sdk="${ANDROID_HOME:-$(dirname "$tools")/..}"
python3 - "$config" "$tmp" "$sdk" <<'PY'
from pathlib import Path
import re, shutil, sys

config, tmp, sdk = map(Path, sys.argv[1:])
text = config.read_text()
version = re.search(r"ndkVersion\s*:\s*'([0-9.]+)'", text)
installed = [p.name for p in (sdk / 'ndk').glob('*')
             if re.fullmatch(r'\d+\.\d+\.\d+', p.name)
             and any(p.glob('toolchains/llvm/prebuilt/*/bin/llvm-strip*'))]
if version and installed and version[1] not in installed:
    selected = max(installed, key=lambda v: tuple(map(int, v.split('.'))))
    print(f'Using installed NDK {selected} for release stripping')
    shutil.copyfile(config, tmp / config.name)
    config.write_text(text[:version.start(1)] + selected + text[version.end(1):])
PY
apk=DP-1.1.0-beta.4-arm64.apk
code=$(sed -n 's/^config\/apk_version_code=//p' client-godot/project.godot)
name=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' client-godot/project.godot)
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$PWD/docs/private/android-release.p12" \
GODOT_ANDROID_KEYSTORE_RELEASE_USER=hjxpj \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat docs/private/android.pass)" \
"$godot" --headless --path client-godot --export-release Android "$tmp/$apk"
"$tools/apksigner" verify --verbose --print-certs "$tmp/$apk"
"$tools/zipalign" -c -P 16 4 "$tmp/$apk"
python3 ops/check-voice-android.py "$tmp/$apk"
python3 ops/check-android.py "$tmp/$apk"
"$tools/aapt2" dump badging "$tmp/$apk" > "$tmp/badging"
grep -F "android.permission.RECORD_AUDIO" "$tmp/badging"
grep -F "android.permission.MODIFY_AUDIO_SETTINGS" "$tmp/badging"
grep -F "versionCode='$code' versionName='$name'" "$tmp/badging"
mv "$tmp/$apk" "$out/"
cleanup
trap - EXIT
cd "$out"
shasum -a 256 "$apk" > "$apk.sha256"
python3 - "$apk" "$code" "$name" <<'PY'
import json, sys
from pathlib import Path

apk, code, name = sys.argv[1:]
release = {
    "versionCode": int(code),
    "versionName": name,
    "apk": apk,
    "sizeMiB": round(Path(apk).stat().st_size / 1048576),
    "sha256": Path(apk + ".sha256").read_text().split()[0],
}
Path("android.json").write_text(json.dumps(release, indent=2) + "\n")
PY
