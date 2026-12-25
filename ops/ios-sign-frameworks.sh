#!/bin/bash
# Godot converts dylibs to frameworks. Xcode can preserve the old dylib
# identifiers when re-signing them, which fails App Store Connect validation.
set -euo pipefail
app=${1:?Pass the archived .app path in a working copy}
identity=${2:?Pass the Apple Development signing identity}
codesign --verify --deep --strict "$app"
entitlements=$(mktemp)
trap 'rm -f "$entitlements"' EXIT
codesign -d --entitlements :- "$app" >"$entitlements"
plutil -lint "$entitlements"
for framework in "$app"/Frameworks/*livekit*.framework; do
  bundle=$(plutil -extract CFBundleIdentifier raw "$framework/Info.plist")
  codesign --force --sign "$identity" --identifier "$bundle" "$framework"
  codesign -dv "$framework" 2>&1 | grep -Fx "Identifier=$bundle"
done
codesign --force --sign "$identity" --entitlements "$entitlements" --generate-entitlement-der "$app"
codesign --verify --strict --deep "$app"
codesign -d --entitlements :- "$app" | cmp "$entitlements" -
