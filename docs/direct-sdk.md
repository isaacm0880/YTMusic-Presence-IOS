# 0.3.3 — direct Discord runtime experiment

Unlike 0.3.0, this build can load the separately installed official iOS SDK
1.11.25943 at runtime. The repository and CI artifact contain only our code,
not the proprietary framework or its headers. The ABI table was checked
against the supplied official device C header. Actual iPhone loading and OAuth
remain device tests.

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
  or raw tokens are needed. One attempt per launch. If Ready, publish the fixed
  test activity, verify from Discord, then clear and disconnect. This does not
  publish actual music metadata, store tokens, refresh tokens or reconnect
  automatically. Clear is a request, not confirmation. Background pump counts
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
