# Presence 0.2.0 preview

Install only YTMusicPresence.dylib; remove MaxMusicPresenceDebug.dylib and the older Logos relay tweak first. LiveContainer uses a dedicated app-specific tweak folder. On target apps, the floating Presence button opens a scrollable preview/settings sheet. No startup popup. Local mode is the default; preview uses the app's Now Playing artwork object and raw elapsed time. The relay toggle is independent of preview, off by default, and requires a valid HTTPS origin and write key. Save does not enable transmission. Hide when paused defaults to on. Keychain stores the write key; metadata, not artwork or external IDs, is transmitted using the existing v1 relay schema. LiveContainer guests share a sandbox; only trust installed guests and use a revocable relay-specific key. No Discord tokens. Relay sends roughly every 15 seconds when the app is running; pause and disable clear on the next sample or best-effort stop, expiration is fallback. Relay publishing remains disabled; artwork is local preview only. Background timer counters report execution while backgrounded, not a guarantee of persistent execution on iOS. No logs contain credentials or music history.

## Shared apps

Official docs: https://github.com/LiveContainer/livecontainer.github.io/blob/main/docs/guides/tweaks.md and https://github.com/LiveContainer/livecontainer.github.io/blob/main/docs/guides/app-settings.md. Shared app tweak folder is read-only. Configure in primary blue LiveContainer with the app private, assign dedicated folder, test, then convert back to shared. Conversion moves guest data and associated tweak folder. Test in primary then secondary instance. Do not rely on global folder availability across instances.

A maintainer comment on https://github.com/LiveContainer/LiveContainer/issues/931 describes a version where global tweak scanning depends on an assigned app tweak folder. https://github.com/LiveContainer/LiveContainer/discussions/963 contains a report of global tweaks not working on shared apps. These are clues, not proof of the cause on this user's version. No change to LiveContainer itself.

## Hardware validation

0.1.2 user confirmed launch popup and debug button after switching to private, iOS 27.0.1, YTMusicUltimate 9.37.2, original bundle ID. Title, artist, album when supplied, artwork object, content ID, duration, elapsed, backward seek, pause and track change confirmed. Offline, resume, background and shared conversion not yet separately checked. Content ID not independently verified as a YouTube video ID.

0.2.0 test:
1. With app private, remove old tweak, import into dedicated folder and assign it. Sign as required; relaunch. Open Presence. Screenshot art, controls and progress. No VPS needed. Copy report.
2. Play track, leave app in background/lock for 30 seconds, return and copy report; compare background sample counts. Pause/seek/skip/offline test. Local report contains listening metadata, so share only intentionally.
3. Exit guest. Convert the app back to shared after assigning folder; relaunch in primary then other instance. Check Presence and fresh YTMusicPresence-launch.txt in guest Documents. If no button, check assigned folder and version, and compare with known-working private mode.
4. When VPS available, configure relay then explicitly enable it. Check authenticated read API, pause option, disable, expiration and network failures. No publishing to Discord yet.
