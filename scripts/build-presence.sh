#!/usr/bin/env bash
set -euo pipefail
# No vendor SDK files are needed to build the runtime adapter.
out=${1:-dist}
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
common=(-arch arm64 -miphoneos-version-min=15.1 -fobjc-arc -fmodules -O2 -Wall -Wextra -Werror=format)
xcrun --sdk iphoneos clang "${common[@]}" -c tweak/Presence.m -o "$tmp/Presence.o"
xcrun --sdk iphoneos clang++ -std=c++17 "${common[@]}" -c tweak/DirectSDK.mm -o "$tmp/DirectSDK.o"
xcrun --sdk iphoneos clang++ -arch arm64 -miphoneos-version-min=15.1 -dynamiclib \
  -framework Foundation -framework UIKit -framework MediaPlayer -framework Security \
  -Wl,-rpath,/usr/lib/swift -Wl,-install_name,@rpath/YTMusicPresence.dylib \
  "$tmp/Presence.o" "$tmp/DirectSDK.o" -o "$out/YTMusicPresence.dylib"
