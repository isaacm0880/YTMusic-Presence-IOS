# Feasibility assessment — 22 December 2026

## Upstream inspection

Repository: https://github.com/Mark02-2012/MaxMusic/tree/MYmain (default branch at inspection).

- [Makefile](https://github.com/Mark02-2012/MaxMusic/blob/MYmain/Makefile) uses Theos, arm64 and MediaPlayer; [filter](https://github.com/Mark02-2012/MaxMusic/blob/MYmain/YTMusicUltimate.plist) targets the YouTube Music bundle.
- [NativePlayerIntegration.x](https://github.com/Mark02-2012/MaxMusic/blob/MYmain/Source/NativePlayerIntegration.x) hooks MPNowPlayingInfoCenter's setter and handles online activation through YTPlayerViewController's playbackController:didActivateVideo:withPlaybackData:. Reading the actual accepted Now Playing info avoids competing with MaxMusic's setter hook.
- [Offline player](https://github.com/Mark02-2012/MaxMusic/blob/MYmain/Source/Player/YTMOfflinePlayerManager.m) sets title, artist, elapsed time, duration and playback rate in MPNowPlayingInfoCenter; artwork is an image object, not a URL. The manager header also declares track/state/time notifications.
- [YTPlayerViewController header](https://github.com/Mark02-2012/MaxMusic/blob/MYmain/Source/Headers/YTPlayerViewController.h), YTPlayerResponse and YTIVideoDetails expose video IDs and metadata for a future guarded adapter. These private interfaces can change.
- [Settings.x](https://github.com/Mark02-2012/MaxMusic/blob/MYmain/Source/Settings.x) uses YTMAvatarAccountView's setAccountMenuUpperButtons:lowerButtons: and YTMAccountButton's initializer; the new tweak appends its own opt-in configuration button if both selectors exist.
- [Workflow](https://github.com/Mark02-2012/MaxMusic/blob/MYmain/.github/workflows/main.yml) builds multiple independent debs including the optional Last.fm scrobbler. The Presence tweak is standalone; no upstream files were changed or copied verbatim as implementation.

## Discord options

The official [Rich Presence guide](https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence) documents authenticated Social SDK presence with openid and sdk.social_layer_presence permissions, a connected client, application ID and UpdateRichPresence. Unauthenticated RPC requires a local supported Discord client; iOS is explicitly not supported for that route.

[Mobile Social SDK GA](https://discord.com/blog/mobile-platform-support-arrives-in-discord-social-sdk) includes authenticated iOS (15.1+) and Android. Direct in-app authenticated SDK integration is therefore worth investigating; background suspension and application eligibility still need verification.

[Official C++ setup](https://docs.discord.com/developers/discord-social-sdk/getting-started/using-c%2B%2B) documents Linux shared libraries and application onboarding through the developer portal. It does not establish that a headless Docker relay for a non-game music application is approved or works. A standard bot token cannot set a human account's activity. OAuth login itself is not a remote REST rich presence API. See [OAuth2](https://docs.discord.com/developers/topics/oauth2), [SDK terms](https://support-dev.discord.com/hc/en-us/articles/30225844245271-Discord-Social-SDK-Terms).

### Decision

Keep ingestion and publishing separate. A VPS receiver is feasible now; standalone publishing from the VPS is a candidate, not a guarantee. No unofficial personal-account Gateway implementation or user-token scraping. Do not install an SDK library from unofficial sources or misrepresent the application as a game. Next:

1. Create an application in Discord's Developer Portal; confirm with Discord whether this non-game music use and a headless Linux publisher are permitted.
2. Obtain official SDK for the target architecture if eligible. Use the documented OAuth2 account-linking flow and minimal authorized presence scopes, not Discord credentials. Keep tokens out of source and logs. Validate authorized connection, callback processing, refresh/revocation and clear semantics on Linux.
3. Integrate a single-account publisher against the read API only after successful validation; clear on stop, expiry, revoke, network failure or service shutdown. Validate actual activity type, external artwork, buttons and timestamps independently.
4. If headless is unsupported, test authenticated iOS SDK or use a desktop companion with a registered application and local RPC while the desktop Discord client is running.

No third-party Discord account/app has been configured, no SDK has been bundled and no live publishing claimed.
