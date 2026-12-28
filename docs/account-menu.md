# 0.2.2 native account menu

Device testing: user confirmed 0.2.1 works in shared LiveContainer, iOS 27.0.1, YouTube Music 9.37.2. Playback clock accepted at roughly one-second accuracy. Installs YTMusicPresence in dedicated app-specific tweak folder; shared mode no longer considered a known incompatibility.

The native account menu entry uses the same class and selectors observed in upstream Source/Settings.x. Native Objective-C runtime interception chains the current setter implementation (including other installed hooks), appends a single marked button, and preserves existing upper/lower items. No Theos/ElleKit linkage added. The floating button is removed when the hook installs; if native classes/selectors are unavailable for 15 seconds, retain the previous floating UI as compatibility fallback. Menu hook ordering with existing tweaks depends on device load order; this is the first native menu test.

Testing:
- Remove 0.2.1 dylib; import 0.2.2 to assigned guest folder and relaunch.
- Open account profile; confirm Discord Presence and YTMusicUltimate both appear exactly once.
- Open Discord Presence, verify close, copy, playback details/clock and switches.
- Repeatedly reopen account menu; ensure other menu items work.
- If missing, inspect YTMusicPresence-launch.txt for Native account menu hook installed / Native account entry added. If native selectors were unavailable, fallback button appears after 15 s.
- Shared app retest; no VPS required.
