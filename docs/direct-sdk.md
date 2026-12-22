# 0.3.0 — direct Discord experiment

The ordinary CI dylib is an offline **preflight**. It retains the account menu, shared-app support, playback clock and opt-in relay; it does NOT contain the Discord SDK or publish to Discord. The new Direct Discord menu is safe to inspect without credentials or a VPS. Copy diagnostics before/after setting a public application ID and running preflight. Check the guest plist callback declaration and Discord query scheme; neither proves SpringBoard routes URLs to the guest. SDK counters remain zero in this build.

## Official SDK build (unvalidated until the official iOS framework is available)

1. Confirm Discord permits the intended non-game integration; create an approved developer-team application, enable OAuth2 Public Client, register `discord-APP_ID:/authorize/callback`. Request only default presence scopes. Obtain SDK 1.10+ from the developer portal under its applicable terms.
2. Extract the actual iOS device arm64 `discord_partner_sdk.framework` from the official xcframework. Keep the SDK private; do not put its files or credentials in this repo. From repo root on macOS: `bash scripts/build-presence.sh dist /absolute/path/to/ios-device-slice`.
3. Embed and sign the official framework alongside the dylib or in the host app's Frameworks directory; exact LiveContainer integration and loader signing need device validation. Configure the application that iOS actually launches with the matching `CFBundleURLTypes` entry plus `LSApplicationQueriesSchemes` containing `discord`. A guest plist alone may not register a system scheme. Do not claim ownership of a scheme belonging to another app. This project does not modify the host or automate signing.
4. Remove the previous tweak and install **one** new dylib in the assigned guest tweak folder. If the SDK-dependent build fails to load, revert to preflight; a linked framework dependency must load before any tweak diagnostics are available.
5. Disable the VPS relay, set application ID (not secret), Initialize, then Authorize. Copy diagnostic state on return. If authorization stalls or fails, relaunch and inspect scheme registration; no code or token should be copied or logged. One authorization attempt per process for this prototype.
6. When Ready, explicitly publish the fixed test activity (no track info), verify from another Discord account/device if available, then Clear and Disconnect; confirm visually. The callback acknowledges an SDK update, not guaranteed viewer visibility. Clear is a request, not a confirmed clear. No refresh token storage or background reconnection; relaunch to reauthorize. If a publish is in flight, wait for its callback before disconnecting. Discord account settings and SDK approval may affect visibility.
7. Test background pump counts with normal music playing, app switching and screen lock; counters only show execution, not connectivity. Report diagnostics with public application ID redacted if desired. Never send tokens or passwords.

SDK initialization, OAuth PKCE exchange, authenticated connection and fixed test publication are implemented behind the optional SDK build flag, but cannot be compiled or verified without the vendor framework. The preflight build does not simulate successes. No music publishing yet, no unsupported token or gateway approach.

References:
- https://docs.discord.com/developers/discord-social-sdk/development-guides/account-linking-on-mobile
- https://docs.discord.com/developers/discord-social-sdk/getting-started/using-c%2B%2B
- https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence
- https://livecontainer.github.io/docs/guides/multiple-livecontainers
