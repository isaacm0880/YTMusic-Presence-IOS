# Direct Discord 0.5.1

[Current setup and SDK download](SETUP.md) · [Device checks](device-test.md)

The release build has no playback relay. Old relay preferences and write keys are unused. The sections below describe earlier builds and investigations.

# Direct Discord on iOS · 0.5.0

For existing 0.4.2 installations, replace only YTMusicPresence.dylib. Leave the SDK switch off. See the deferred loading instructions below for a fresh setup. Use **Share on Discord** to sign in or resume a saved login. Sharing stays off until requested. Previously saved preferences take priority over defaults. Advanced settings contains the application override, sign-out, diagnostics and the optional storage-only relay in 0.5.0.

The public default application ID is 1584941315244957759. No developer credentials are bundled. A second account still needs to verify access to that application.

- Standard thumbnails are the default. Turning off smaller thumbnails requests maxresdefault with hqdefault fallback. Discord controls the final crop and some videos include black bars. A 64-entry memory cache stores successful URL choices only.
- The optional Listen button starts off. It uses a candidate video ID only after a successful thumbnail check. This cannot prove track identity. The link can reveal a video ID, including unlisted content. With both artwork and the button off the adapter skips thumbnail checks. With just the button enabled it still checks the standard thumbnail.
- The redundant artwork tooltip is removed. Retry after a terminal disconnect starts at five seconds and backs off to two minutes. The SDK handles its own reconnecting state. Transient refresh failures retry after two minutes. iOS suspension may delay these operations.

## Distribution review

Discord Social SDK Terms section 2(a) permits compliant distribution integrated into an application. Section 2(b) restricts separate redistribution. No public confirmation was found covering this specific injected integration or a separately importable SDK file bundled alongside it. Keep vendor binaries and headers outside GitHub and CI artifacts pending clarification from Discord. The independently built presence adapter contains dynamic API bindings only.

https://support-dev.discord.com/hc/en-us/articles/30225844245271-Discord-Social-SDK-Terms

## Phone checks still needed

1. Upgrade without reauthorizing, then stop sharing and restart. Confirm it remains off. Enable again and check the profile.
2. Try an independent Discord account with the default ID. Check the optional button from another account, including its destination. Compare both image modes and a track without artwork.
3. Lose connectivity during playback, then reconnect and change songs. Check that the current track replaces the old one. Lock the phone across multiple songs and test after access-token expiry. Inspect advanced diagnostics without sharing credentials.
4. Repeat in MaxMusic. Check pause, seek, skip, logout and restart.


Unlike 0.3.0, this build can load the separately installed official iOS SDK
1.11.25943 at runtime. The repository and CI artifact contain only our code,
not the proprietary framework or its headers. The ABI table was checked
against the supplied official device C header. Actual iPhone loading and OAuth
remain device tests.

## 0.4.2 Deferred SDK loading in LiveContainer

The startup error mentioning `@rpath/libswiftCoreMedia.dylib` comes from
LiveContainer loading the SDK as an independent tweak before the adapter has
prepared Apple's Swift runtime. Current upstream TweakLoader skips files
ending in `.disabled`; its signer still handles disabled dylib files.
The adapter now searches for the exact sibling dependency
`discord_partner_sdk.dylib.disabled` first, after preparing the Swift runtime.
The original filename remains supported for other installs.

1. Replace only `YTMusicPresence.dylib` with the new build.
2. In the selected guest's tweak folder, turn OFF the switch beside
   `discord_partner_sdk.dylib` (LiveContainer renames it with a
   `.disabled` suffix). Leave the presence dylib ON. Do not delete the SDK.
3. Re-sign the tweak folder if necessary, and relaunch the guest completely.
4. With the saved login enabled, the adapter loads the SDK when needed.
   Verify no startup alert and `Loader: All required symbols resolved`
   in diagnostics, along with the authenticated status.

This switch disables **LiveContainer's independent injection**, not the
presence adapter's use of its explicitly chosen dependency. Use Stop sharing
or Disconnect in Presence to disable presence itself. No vendor binaries,
Swift runtimes, or LiveContainer files are patched. No global errors are
suppressed. If the installed LiveContainer version does not sign disabled
dylibs, sign while enabled and then switch it off; version-specific behavior
and the actual startup fix need phone verification.

Upstream:
- https://github.com/LiveContainer/LiveContainer/blob/main/TweakLoader/TweakLoader.m
- https://github.com/LiveContainer/LiveContainer/blob/main/LiveContainerSwiftUI/Utilities/LCUtilsExtensions.swift

## 0.4.1 Remember login and artwork

0.4.0 was verified on iPhone with a real listening activity and progress bar.
Replace only the tweak dylib; keep the matching official SDK installed.
Tap **Connect Discord & enable** once (existing 0.4.0 sessions were not saved).
This initializes the SDK, starts official PKCE authorization, and enables live
sharing on successful token application. If the host workaround dismisses the
first authorization, retry manually. The OAuth access and refresh tokens and
expiry are stored together in an iOS Keychain item, scoped by application ID,
with after-first-unlock, device-only accessibility. Preferences store consent
but no token. On later app launches, the SDK initializes and restores the
saved token without opening login, or refreshes it if near expiry; while
running it checks for expiry. Failed token restore/refresh requires manual
reconnect; Keychain failures leave a session-only login and are diagnosed.
No password, client secret or unofficial Discord token is needed.

Stop sharing persists the disabled state and clears activity; resume uses the
remembered login. Disconnect disables sharing and deletes the saved Keychain
entry. Relay remains mutually exclusive. Keep the application ID unchanged.
If using multiple LiveContainer hosts, their Keychain scopes may differ.

Discord accepts public external image URLs in activity assets. The external
content ID is treated as a candidate YouTube video ID only if it has eleven
URL-safe characters. The tweak checks the public i.ytimg.com thumbnail with
an ephemeral, cookieless HTTPS request and rejects invalid or tiny images;
only the thumbnail URL is passed to Discord. No local artwork is uploaded.
The thumbnail may be video art, not square album art, and an image response
does not prove track identity. Missing or unavailable thumbnails are omitted.
Artwork appearance, automatic restore, refresh, and Keychain compatibility
still need phone testing. iOS suspension can interrupt callbacks.

References:
- https://docs.discord.com/developers/discord-social-sdk/getting-started/using-c%2B%2B
- https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence

## 0.4.0 Live music presence (historical)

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
  builds first. LiveContainer must sign the official SDK binary. Turn off
  only the SDK toggle to defer its load to the presence adapter (see 0.4.2).
  If this crashes at launch, remove the SDK and run the presence dylib alone.
- With VPS relay disabled, open Account > Discord Presence > Direct Discord,
  use the default ID or configure your own, then enable Share on Discord. Copy the
  report if initialization or authorization fails. Expect SDK version
  1.11.25943.
- An initialized SDK does not mean authentication works. Confirm Discord
  allows the intended non-game integration, enable OAuth2 Public Client and
  register `discord-APP_ID:/authorize/callback` in your own application.
  The iOS host must declare the corresponding URL scheme and `discord` query
  scheme. LiveContainer guest declarations do not prove system routing.
- Inspect callback status after Connect Discord & enable. No secrets
  or raw tokens are needed. Manual retries after failed authorization before token exchange are supported. If Ready, verify your live song and thumbnail from Discord, close and reopen the guest, and check automatic login. Stop sharing and confirm no automatic sharing on the next launch. Clear is a request, not confirmation. Background pump counts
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


