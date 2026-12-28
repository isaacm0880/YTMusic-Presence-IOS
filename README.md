# YTMusic Discord Presence

Show your current YouTube Music track, artist, artwork and progress on your Discord profile from an iPhone. The tweak connects directly to Discord. No desktop client or VPS is required.

![A friend's view of the Discord activity for Shape Shifting by Skepta, with artwork, progress and the Listen on YouTube Music button](docs/images/otherview.webp)

When you enable **Listen on YouTube Music**, other people can see the button on your Discord profile. Discord hides it when you view your own profile.

**0.5.3 beta · iOS arm64 · LiveContainer**  
Download `YTMusicPresence-0.5.3-iOS-arm64.zip` from the release assets. Extract the ZIP in Files. GitHub's automatic source archives do not contain the compiled tweak.

This download contains YTMusicPresence.dylib, this guide and SHA256SUMS.txt. **Discord Social SDK 1.11.25943 is required and excluded from this download.** We haven't received permission to redistribute it. Obtain your own copy from Discord using the steps below. No server is required.

## Updating from 0.4.2 or 0.5.x

Replace only `YTMusicPresence.dylib` in your existing guest tweak folder. Keep your working Discord SDK 1.11.25943 and its switch off. Close the guest completely and reopen it. Saved Discord login and sharing preferences are reused when accessible. Old relay settings are ignored.

## Get the official runtime

1. Sign in to the [Discord Developer Portal](https://discord.com/developers/applications) on Wi-Fi. Open a developer application you manage. If you have none, follow Discord's team and application setup in its [C++ guide](https://docs.discord.com/developers/discord-social-sdk/getting-started/using-c%2B%2B). Portal access to SDK downloads is separate from authorizing your listening activity.
2. In the application's sidebar open **Discord Social SDK → Getting Started** and find SDK downloads. Select **1.11.25943**. Choose the native C++ archive **DiscordSocialSdk-1.11.25943.zip**. Skip the Unity, Unreal and sample packages. This build checks the exact version. If you cannot access this exact SDK version, this build cannot connect to Discord.
3. In Files, tap the ZIP to extract it. Find the **Release** copy of **discord_partner_sdk.xcframework** for iOS. If it is another ZIP, extract it too. Inside, follow this exact device path.

   `discord_partner_sdk.xcframework/ios-arm64/discord_partner_sdk.framework/discord_partner_sdk`

4. Copy the extensionless file at the end of that path (about 7 MB) into a separate folder and rename the copy **discord_partner_sdk.dylib**. Avoid the simulator folder, headers, Info.plist and the framework directory itself. If Files won't open a bundle, use an archive manager that lets you browse its contents.

## Install in LiveContainer

1. Extract the presence download. In LiveContainer → Tweaks, create or open a dedicated folder assigned to the YouTube Music guest. For a shared guest, use its shared tweak location. Avoid the global folder.
2. Import both dylibs into that same folder. Remove duplicate older copies of the presence tweak. Sign the folder if required by your LiveContainer setup.
3. Leave **YTMusicPresence.dylib ON** and turn **discord_partner_sdk.dylib OFF**. Keep the SDK file installed. This prevents premature injection. The presence tweak loads it after the Swift runtime is ready.
4. Fully close and reopen the guest. Tap your YouTube Music profile picture → **Discord Presence** (or the fallback **Presence** button). Turn on **Share on Discord** and authorize your own Discord account. If YTMusicUltimate shows “Workaround activated”, dismiss it, wait for the failed login to finish and retry once.
5. Play a song and check Discord. The built-in application ID is 1584941315244957759. Leave it unchanged for normal use. Never enter passwords, client secrets or tokens into the tweak.

<details>
<summary>View Music Presence settings on iPhone</summary>

<img src="docs/images/iosview.webp" width="320" alt="Music Presence on iPhone with sharing, hide when paused, artwork, smaller thumbnails and the YouTube Music button enabled">

</details>

## Controls and troubleshooting

- Square album artwork is preferred automatically. The resolution switch requests 320 × 320 when on and 640 × 640 when off. The tweak checks a query-free Google cover URL from the YouTube Music player when its video ID matches playback. If unavailable, a video thumbnail is used and can contain black bars. The artwork indicator reports the source and dimensions. No local bitmap is uploaded. Cached sizes refer to the original image response.

- Sharing sends song metadata and timing to Discord. Artwork and the optional Listen button use public YouTube thumbnail checks. A link can reveal an unlisted video ID. Turn both off to skip thumbnail requests.
- Turn off Share on Discord to stop updates and request a clear. Advanced settings and diagnostics → Discord account and application → Disconnect / forget login removes the saved local Discord login.
- For a missing SDK, check the exact filename, folder, architecture and version. If the Swift CoreMedia alert appears, check for another enabled SDK copy. If signing fails, sign the folder with both toggles on, then turn the SDK off before opening the guest.
- For other failures, check Advanced settings and diagnostics. Redact personal information, paths and listening details before posting reports. Never share OAuth codes or credentials.

## Compatibility and privacy

Earlier builds were tested with YTMusicUltimate 9.37.2 in a shared LiveContainer guest. Square covers in this beta, MaxMusic compatibility, sign-in with other accounts, long background sessions and token renewal still need wider testing. iOS can suspend background activity.

Sharing starts only after you enable it. The tweak saves your authorization in the iOS Keychain when available and resumes sharing on later launches. Only use a guest and tweaks you trust. This project is independent of Discord, Google and YouTube.

## Development

On macOS with Xcode, run `bash scripts/build-presence.sh dist`. The iOS workflow runs the portable tests, builds and signs the adapter, and packages only the three files above. The Theos target uses the same sources and remains unverified on device. Vendor SDK files are excluded.

[Device checks](docs/device-test.md) · [Technical notes](docs/direct-sdk.md)

The earlier server experiment is archived separately in [relay](relay/README.md). The iOS build has no relay client.
