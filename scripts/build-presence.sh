#!/usr/bin/env bash
set -euo pipefail
# Run from the repository root on macOS. Optional argument is the official
# device framework directory (NOT the simulator slice or full xcframework).
out=${1:-dist}
sdk=${2:-}
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
common=(-arch arm64 -miphoneos-version-min=15.1 -fobjc-arc -fmodules -O2 -Wall -Wextra -Werror=format)
sdkflags=(-DMMP_WITH_SOCIAL_SDK=0)
linkflags=(-Wl,-rpath,@loader_path)
if [[ -n "$sdk" ]]; then
  [[ -f "$sdk/discord_partner_sdk.framework/Headers/discordpp.h" ]] || { echo "Expected official iOS device framework inside supplied directory" >&2; exit 1; }
  xcrun lipo "$sdk/discord_partner_sdk.framework/discord_partner_sdk" -verify_arch arm64
  sdkflags=(-DMMP_WITH_SOCIAL_SDK=1 -F "$sdk")
  linkflags=(-F "$sdk" -framework discord_partner_sdk -Wl,-rpath,@loader_path -Wl,-rpath,@executable_path/Frameworks)
fi
xcrun --sdk iphoneos clang "${common[@]}" -c tweak/Presence.m -o "$tmp/Presence.o"
xcrun --sdk iphoneos clang++ -std=c++17 "${common[@]}" "${sdkflags[@]}" -c tweak/DirectSDK.mm -o "$tmp/DirectSDK.o"
xcrun --sdk iphoneos clang++ -arch arm64 -miphoneos-version-min=15.1 -dynamiclib \
  -framework Foundation -framework UIKit -framework MediaPlayer -framework Security \
  "${linkflags[@]}" -Wl,-install_name,@rpath/YTMusicPresence.dylib \
  "$tmp/Presence.o" "$tmp/DirectSDK.o" -o "$out/YTMusicPresence.dylib"
