# 0.4.0 — direct Discord runtime experiment

Unlike 0.3.0, this build can load the separately installed official iOS SDK
1.11.25943 at runtime. The repository and CI artifact contain only our code,
not the proprietary framework or its headers. The ABI table was checked
against the supplied official device C header. Actual iPhone loading and OAuth
remain device tests.

## 0.4.0 Live music presence

0.3.4 phone test confirmed real OAuth callback, authenticated Ready status,
successful SDK publish callback, and visible Listening to YTMusic fixed test
activity on the Discord profile. No relay was used. Add live music opt-in
after Ready: Direct Discord > Enable live music presence. The track, artist,
album and playback timestamps are sent to Discord. No tokens or listening
history persisted. Sharing is off on each launch; Stop sharing / clear
activity disables it immediately and requests clear when connected. The
existing hide-when-paused switch clears activity on pause, otherwise the
paused track is labeled and transmitted without timestamps. Updates dedupe
metadata and timestamp anchors, with five-second minimum send interval and
15-second retry backoff; clears are requested separately. SDK callbacks
acknowledge updates but viewer visibility, timestamp rendering and clears
must be verified physically. Artwork and track URL are not included;
the local artwork object and external content ID are not verified public URLs.
No automatic auth refresh after restart and no guarantee of network activity
during iOS suspension.

## 0.3.4 YTMusicUltimate sign-in conflict

The user observed the exact YTMusicUltimate "Workaround activated" warning
during Discord authorization. Upstream's Sideloading.x hooks the first
SFAuthenticationViewController appearance, dismisses it, then shows the
RETRY_LOGIN warning. Our previous one-attempt-per-launch restriction made
that behavior especially problematic. A failed or cancelled SDK authorization
callback before token exchange now allows a fresh manual PKCE attempt in the
same process. Concurrent authorization, token exchange and active sessions
are still blocked; there is no automatic retry. Once token exchange has been
attempted, relaunch to start over. The warning itself is not modified.
After the first warning dismiss it, wait for the failed callback, then tap
Authorize again without restarting YouTube Music.

Upstream reference: https://github.com/dayanch96/YTMusicUltimate/blob/e5530b1a1323d6ae48dd4fe0f1f2b932d59962ba/Source/Sideloading.x

## 0.3.3 Authorization diagnostics

Device test on 0.3.2 confirmed SDK version 1.11.25943 loads and initializes
with foreground/background callbacks. Authorization returned a failure.
This update reports each completed SDK operation's error type, error code,
HTTP status and a coarse message category, plus authorization callback timing
and whether a code/redirect was present (yes/no only). Never logs raw SDK
messages or authorization credentials. No new authorization route is enabled.

## 0.3.2 Swift dependency experiment

On 0.3.1 the device found the SDK binary but dyld failed to resolve
`@rpath/libswiftCoreMedia.dylib`. The adapter now embeds `/usr/lib/swift`
as a runpath and tries to load Apple's existing CoreMedia Swift runtime by
absolute path immediately before the explicit SDK load. The diagnostic report
includes the result. No changes to the vendor binary or user-supplied SDK,
and no system library redistribution. LiveContainer's automatic initial SDK
load can still report an error before the manual retry; dismiss it if the
music app remains usable, then initialize from settings. If it still fails,
copy both Loader and Swift CoreMedia runtime diagnostics. This is an
unverified on-device compatibility test, not proof of OAuth availability.

## Phone test

- Download the official native C++ SDK for your developer application, release
  1.11.25943. Extract the real iOS arm64 slice, NOT the simulator.
- In `ios-arm64/discord_partner_sdk.framework/`, copy the actual binary
  `discord_partner_sdk` to Files and rename the copy `discord_partner_sdk.dylib`.
  Import it and the new `YTMusicPresence.dylib` in the same dedicated
  LiveContainer tweak folder assigned to the guest. Remove older Presence
  builds first. LiveContainer must sign/load the official SDK binary; this
  packaging approach is experimental and not yet proven. If this crashes at
  launch, disable/remove the SDK dylib and run the presence dylib alone.
- With VPS relay disabled, open Account > Discord Presence > Direct Discord,
  set your public application ID and tap Initialize Discord SDK. Copy the
  report. Expect SDK version 1.11.25943 and initialization completed.
- An initialized SDK does not mean authentication works. Confirm Discord
  allows the intended non-game integration, enable OAuth2 Public Client and
  register `discord-APP_ID:/authorize/callback` in your own application.
  The iOS host must declare the corresponding URL scheme and `discord` query
  scheme. LiveContainer guest declarations do not prove system routing.
- Tap Authorize Discord only when ready; inspect callback status. No secrets
  or raw tokens are needed. Manual retries after failed authorization before token exchange are supported. If Ready, publish the fixed
  test activity, verify from Discord, then clear and disconnect. The fixed test does not share music by itself; live music requires the separate opt-in. No token storage, refresh or automatic reauthorization. Clear is a request, not confirmation. Background pump counts
  are execution evidence only.
- If the OAuth callback never returns, stop and report the results. Do not
  extract Discord user tokens or implement an unofficial gateway.

The loader checks already-loaded images of the expected names, adjacent files
and the guest Frameworks path. It resolves every required symbol and rejects
other SDK versions before initializing a client. SDK dependencies, signing,
and LiveContainer behavior are still unknown. SDK loading cannot be guaranteed
safe if a third-party binary crashes during its initializer; disable the SDK
to recover. No new hook to the Discord mobile app.

## Verify C ABI privately

`cc -std=c11 -Wall -Wextra -Werror -I/path/to/device/framework/Headers tests/verify_direct_abi.c -o /tmp/verify-direct-abi && /tmp/verify-direct-abi`

## References
- https://docs.discord.com/developers/discord-social-sdk/development-guides/account-linking-on-mobile
- https://docs.discord.com/developers/discord-social-sdk/getting-started/using-c%2B%2B
- https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence
