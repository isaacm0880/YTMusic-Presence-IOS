# Phone-only LiveContainer debug preview

This **separate** diagnostic build does not use Theos or ElleKit hooks. It is an arm64 iOS dynamic library compiled with the Apple device SDK, targeting iOS 15+. It only reads the current process's public Now Playing metadata; it does not transmit anything, read credentials, change playback or publish to Discord.

1. Download the `MaxMusicPresenceDebug-iOS-arm64` ZIP artifact from the successful iOS phone debug dylib workflow on develop.
2. In Files, extract the ZIP. Assign a dedicated tweak folder to MaxMusic in LiveContainer's app settings.
3. Copy `MaxMusicPresenceDebug.dylib` into that folder. Enable the guest app's tweak loader and sign tweaks as required by LiveContainer.
4. Fully close and reopen MaxMusic. Look for the small RPC Debug button on the right side. Tap to open the moving diagnostic snapshot.
5. Play, pause, seek and change tracks; compare the current song and raw playback time with your player. Test downloaded songs too. The snapshot refreshes every second while open.
6. Tap Copy to copy the current report if comfortable sharing the song metadata and device/app version. No network access is needed.
7. To remove the preview, close the guest app, remove the dylib from its private tweak folder, and relaunch.

Use only the dedicated guest tweak folder, not LiveContainer's global folder. Do not load both the original relay tweak and this separate debug version for initial testing. The debug build has a floating button instead of modifying the account menu to reduce the risk of conflict with other injected tweaks. No private playback interfaces are used. External content ID is not necessarily a YouTube video ID; Now Playing position can be stale; the test will establish what metadata is available. Background capture cannot be verified by a UI-only view while the phone is locked. LiveContainer injection, actual app compatibility and background behaviour must be verified on device. The artifact is ad-hoc signed; LiveContainer may need to re-sign it.

LiveContainer documentation: https://github.com/LiveContainer/livecontainer.github.io/blob/main/docs/guides/tweaks.md
