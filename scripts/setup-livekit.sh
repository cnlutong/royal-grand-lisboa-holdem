#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../client-godot"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
file=${LIVEKIT_ZIP:-$tmp/plugin.zip}
if [[ ! -f "$file" ]]; then
  curl -fLSs --retry 3 https://github.com/NodotProject/godot-livekit/releases/download/v0.4.0/godot-livekit-release.zip -o "$file"
fi
echo "8e4bb075f151b4930444baaaa4f25fe8fad8a51cbcec50c4d8692a935e589bed  $file" | shasum -a 256 -c -
# The v0.4.0 Android binaries have 4 KB LOAD segments. Do not overwrite
# a working Android installation when setting up the desktop/iOS plugin.
exclude=('*/bin/android-arm64/*' '*/bin/libgodot-livekit.android.arm64.so' '*/bin/libwebrtc.jar')
if [[ $(uname -s) == Darwin ]]; then
  # Never replace the patched Apple libraries with the release archive.
  exclude+=('*/bin/liblivekit_ffi.ios.xcframework/ios-arm64/liblivekit_ffi.dylib')
  if [[ $(uname -m) == arm64 ]]; then exclude+=('*/bin/macos-arm64/liblivekit_ffi.dylib'); fi
fi
unzip -qo "$file" 'addons/godot-livekit/*' -x "${exclude[@]}"
if [[ $(uname -s) == Darwin ]]; then
  targets=(ios)
  if [[ $(uname -m) == arm64 ]]; then targets=(macos ios); fi
  ../scripts/build-livekit-ffi.sh "${targets[@]}"
fi

if [[ ${1:-} == --android ]]; then
  revision=8dab473a1210041f02ebbba0fa4cbe3213d94d6d
  src="${LIVEKIT_ANDROID_BUILD:-$tmp/source}"
  if [[ ! -d "$src" ]]; then
    git init -q "$src"
    git -C "$src" fetch --quiet --depth=1 https://github.com/NodotProject/godot-livekit.git "$revision"
    git -C "$src" checkout --quiet --detach FETCH_HEAD
  fi
  [[ $(git -C "$src" rev-parse HEAD) == "$revision" ]] || { echo "Unexpected LiveKit revision" >&2; exit 1; }
  bin=addons/godot-livekit/bin
  if ! python3 ../ops/check-voice-android.py "$src/$bin" 2>/dev/null; then
    # NDK 30 rejects unversioned bindgen targets. Match the plugin's API 24.
    python3 - "$src/patches/client-sdk-cpp-mobile.patch" <<'PYTHON'
import sys
from pathlib import Path
patch = Path(sys.argv[1])
text = patch.read_text()
flag = "--target=aarch64-linux-android24 --sysroot="
if flag not in text:
    old = 'BINDGEN_EXTRA_CLANG_ARGS_${_target_env}} "--sysroot='
    if text.count(old) != 1:
        sys.exit("Unexpected upstream bindgen flags")
    patch.write_text(text.replace(old, old.replace("--sysroot=", flag)))
PYTHON
    (cd "$src" && ./build.sh android arm64)
    python3 ../ops/check-voice-android.py "$src/$bin"
  fi
  mkdir -p "$bin/android-arm64"
  cp "$src/$bin/libwebrtc.jar" "$src/$bin/libgodot-livekit.android.arm64.so" "$bin/"
  cp "$src/$bin/android-arm64/"*.so "$bin/android-arm64/"
  ../scripts/build-livekit-ffi.sh android
  python3 ../ops/check-voice-android.py "$bin"
fi

# A Gradle export is required for the plugin's WebRTC Java dependency.
if [[ ${1:-} == --android && ! -d android/build ]]; then
  base="${GODOT_TEMPLATES_DIR:-$HOME/Library/Application Support/Godot/export_templates/4.8.stable}"
  unzip -q "$base/android_source.zip" -d "$tmp/build"
  mkdir -p android
  mv "$tmp/build" android/build
  touch android/build/.gdignore
  echo 4.8.stable > android/.build_version
fi

if [[ ${1:-} == --android ]]; then
  # The AAR ships an older libc++. Gradle picks the app's jniLibs first.
  runtime=android/build/src/main/jniLibs/arm64-v8a
  mkdir -p "$runtime"
  cp "${ANDROID_NDK_ROOT:?Set ANDROID_NDK_ROOT to the plugin build NDK}"/toolchains/llvm/prebuilt/*/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so "$runtime/"
fi
