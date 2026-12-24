# YTMusic Discord Presence

An opt-in iOS tweak that shows your current YouTube Music track, artist, artwork and playback progress on Discord. Runs directly on your phone.

**[Install on iPhone and obtain the required Discord SDK](docs/SETUP.md)** · [Development builds](https://github.com/isaacm0880/MaxMusic-Discord-Presence/actions/workflows/presence.yml)

The 0.5.3 download includes the arm64 presence dylib, installation instructions and checksums. Obtain the official Discord Social SDK **1.11.25943** separately. Keep the SDK switch off in LiveContainer and the presence tweak on. Each user signs in with their own Discord account. Sharing is off until enabled and resumes after restart if Keychain access succeeds.

Square artwork is experimental. The tweak prefers an existing public album image from the player and falls back to a video thumbnail when unavailable.

## Compatibility

The 0.4.2 phone test confirmed YTMusicUltimate 9.37.2 in a shared LiveContainer guest, including thumbnails and login restoration. This build, MaxMusic compatibility, independent accounts, token renewal and long background sessions still need device testing. iOS may suspend the guest. Image checks can't prove track identity.

## Development

On macOS with Xcode, run `bash scripts/build-presence.sh dist`. The iOS workflow runs the portable tests, builds and signs the adapter, and packages only the three files above. The Theos target uses the same sources and remains unverified on device. Vendor SDK files are excluded.

[Device checks](docs/device-test.md) · [Technical notes](docs/direct-sdk.md)

The earlier server experiment is archived separately in [relay](relay/README.md). The iOS build has no relay client.
