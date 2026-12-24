#!/usr/bin/env bash
# Rebuild only the native FFI paired with client-sdk-cpp v1.13.1.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
bin="$root/client-godot/addons/godot-livekit/bin"
patches=(scripts/patches/livekit-ffi-close.patch scripts/patches/livekit-audio-queue.patch scripts/patches/livekit-offer-close.patch)
receipt="$root/client-godot/addons/godot-livekit/.android-ffi.sha256"
android_digest() {
  (cd "$root" && shasum -a 256 "${patches[@]}" client-godot/addons/godot-livekit/bin/android-arm64/liblivekit_ffi.so)
}
if [[ ${1:-} == --verify-android ]]; then
  android_digest | cmp - "$receipt"
  exit
fi
revision=88705b15086ecbe2c26ee91ede6203f974a0fc62
cache="${LIVEKIT_FFI_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/dp-livekit/$revision}"
mkdir -p "$cache"
cache=$(cd "$cache" && pwd)
# Keep previously patched checkouts intact when the patch set changes.
patch_hash=$(cd "$root" && cat "${patches[@]}" | shasum -a 256 | cut -c1-16)
src="${LIVEKIT_FFI_SRC:-$cache/rust-sdks-$patch_hash}"
if [[ ! -e "$src" ]]; then
  git init -q "$src"
  git -C "$src" fetch --quiet --depth=1 https://github.com/livekit/rust-sdks.git "$revision"
  git -C "$src" checkout --quiet --detach FETCH_HEAD
  git -C "$src" submodule update --init --depth 1
fi
cd "$src"
[[ $(git rev-parse HEAD) == "$revision" ]] || { echo "Unexpected LiveKit Rust revision" >&2; exit 1; }
for patch in "${patches[@]}"; do
  if git apply --check "$root/$patch" 2>/dev/null; then git apply "$root/$patch"; fi
  git apply --reverse --check "$root/$patch"
done
export CARGO_TARGET_DIR="${LIVEKIT_FFI_TARGET:-$cache/target}"
export RUSTUP_TOOLCHAIN="${LIVEKIT_RUST_TOOLCHAIN:-1.100.1}"
if [[ -z ${PROTOC:-} ]]; then
  case "$(uname -s)-$(uname -m)" in
    Darwin-*) host=osx-universal_binary; sha=c06b6c5527c9b11a30a9c103400ee59eb6882f1766ea786fe4bdbb7f55ee5e6f ;;
    Linux-x86_64) host=linux-x86_64; sha=f853e691868d0557425ea290bf7ba6384eef2fa9b04c323afab49a770ba9da80 ;;
    *) echo "Set PROTOC to a local protoc binary" >&2; exit 1 ;;
  esac
  zip="$cache/protoc-$host.zip"
  if [[ ! -f "$zip" ]]; then
    curl -fsSL --retry 3 "https://github.com/protocolbuffers/protobuf/releases/download/v25.3/protoc-25.3-$host.zip" -o "$zip"
  fi
  echo "$sha  $zip" | shasum -a 256 -c -
  unzip -qo "$zip" -d "$cache/protoc"
  export PROTOC="$cache/protoc/bin/protoc"
fi

for platform in "$@"; do (
  flags=(--no-default-features --features room-apis,rustls-tls-webpki-roots)
  case "$platform" in
    macos)
      export MACOSX_DEPLOYMENT_TARGET=12.3
      target=aarch64-apple-darwin
      dest="$bin/macos-arm64/liblivekit_ffi.dylib"
      id=@rpath/liblivekit_ffi.dylib
      flags=()
      ;;
    ios)
      export IPHONEOS_DEPLOYMENT_TARGET=14.0
      target=aarch64-apple-ios
      dest="$bin/liblivekit_ffi.ios.xcframework/ios-arm64/liblivekit_ffi.dylib"
      id=@rpath/liblivekit_ffi.framework/liblivekit_ffi
      ;;
    android)
      target=aarch64-linux-android
      dest="$bin/android-arm64/liblivekit_ffi.so"
      export ANDROID_NDK_HOME="${ANDROID_NDK_ROOT:?Set ANDROID_NDK_ROOT}"
      ndk=$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*)
      export CC_aarch64_linux_android="$ndk/bin/aarch64-linux-android24-clang"
      export CXX_aarch64_linux_android="$CC_aarch64_linux_android++"
      export AR_aarch64_linux_android="$ndk/bin/llvm-ar"
      export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$CC_aarch64_linux_android"
      export BINDGEN_EXTRA_CLANG_ARGS_aarch64_linux_android="--target=aarch64-linux-android24 --sysroot=$ndk/sysroot"
      export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384"
      ;;
    *) exit 2 ;;
  esac
  rustup target add "$target"
  cargo build --locked --release -p livekit-ffi --target "$target" ${flags[@]+"${flags[@]}"}
  mkdir -p "${dest%/*}"
  cp "$CARGO_TARGET_DIR/$target/release/${dest##*/}" "$dest.new"
  if [[ "$platform" != android ]]; then
    install_name_tool -id "$id" "$dest.new"
    if [[ "$platform" == ios ]]; then install_name_tool -add_rpath @loader_path/.. "$dest.new"; fi
    codesign -fs - "$dest.new"
  fi
  mv "$dest.new" "$dest"
  if [[ "$platform" == android ]]; then
    android_digest > "$receipt.new"
    mv "$receipt.new" "$receipt"
  fi
); done
