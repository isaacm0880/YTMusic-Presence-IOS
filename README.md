# MaxMusic Discord Presence

## iOS development build 0.5.0

[Setup and phone tests](docs/direct-sdk.md) · [Download from a successful iOS workflow](../../actions/workflows/presence.yml)

Direct Discord sharing is opt-in. Open Music Presence and switch on **Share on Discord**. The default public application ID is `1584941315244957759`. Each user authorizes their own Discord account. Existing overrides and saved sessions are preserved. The separate Docker relay stores playback only and is optional.

Version 0.4.2 was tested with YTMusicUltimate 9.37.2 in a shared LiveContainer guest. Artwork, playback timing, automatic login after restart and deferred SDK loading worked. MaxMusic and 0.5.0 device testing remain open. The CI artifact contains the presence adapter only. Obtain Discord Social SDK 1.11.25943 separately.

## Status

- [x] Inspect upstream playback and settings interfaces
- [x] Scaffold opt-in iOS metadata capture and HTTPS transport
- [x] Single-account Docker relay with separate read/write keys, validation, no history and 75-second expiry
- [x] Local relay unit tests
- [ ] Compile and device-test tweak with MaxMusic (including sideloaded bundle IDs)
- [ ] Validate Discord Social SDK eligibility for this music integration and run a Linux/headless presence proof of concept
- [ ] Add authorized Discord publisher, artwork, video IDs, buttons and reliable progress timestamps

## Run the relay

On your VPS:

```sh
git clone -b develop https://github.com/isaacm0880/MaxMusic-Discord-Presence.git
cd MaxMusic-Discord-Presence
cp .env.example .env
chmod 600 .env
openssl rand -hex 32
openssl rand -hex 32
# Edit .env: set RELAY_WRITE_KEY and RELAY_READ_KEY to the two different outputs.
docker compose up -d --build
curl http://127.0.0.1:8768/health
```

The port is loopback-only by default. For Nginx Proxy Manager running in Docker, host localhost is NOT accessible from the NPM container as its own localhost. Prefer an existing private Docker proxy network: attach the relay and NPM to that same network, use upstream host `relay` port `8080`, remove the host port mapping if unnecessary. If NPM runs on the host, use `127.0.0.1:8768`. Configure HTTPS with a valid certificate; do not expose the raw HTTP listener publicly. Set a proxy body limit and request-rate limit for defence in depth. Do not log Authorization headers or payloads.

Only a single replica/worker is supported because state is process-local. Restarting clears all state. The relay never fetches remote URLs or stores Discord credentials. Track metadata is personal information: run privately and only enable when you intend to share it.

### Smoke test (before installing the tweak)

Set the two keys in your shell privately (do not paste them into chat or commit them):

```sh
BASE=https://presence.example.com
curl -fsS -X POST "$BASE/v1/playback" \
  -H "Authorization: Bearer $RELAY_WRITE_KEY" \
  -H 'Content-Type: application/json' \
  -d '{"state":"playing","title":"Test Track","artist":"Test Artist","position":15,"duration":180,"rate":1}'
curl -fsS "$BASE/v1/playback" -H "Authorization: Bearer $RELAY_READ_KEY"
curl -fsS -X POST "$BASE/v1/playback" \
  -H "Authorization: Bearer $RELAY_WRITE_KEY" \
  -H 'Content-Type: application/json' -d '{"state":"stopped"}'
```

The read response includes `discord_publisher: disabled`. This is expected.

## Build the independent tweak

With a functioning Theos environment and iOS SDK:

```sh
cd tweak
make clean package FINALPACKAGE=1
# For rootless jailbreak packaging: make clean package ROOTLESS=1 FINALPACKAGE=1
```

The package is intended for separate integration with your own authorized app build. No IPA, upstream bypasses, download code or third-party tweak binaries are included. The filter targets the original YouTube Music bundle ID; confirm injection with your specific sideload environment before assuming compatibility.

Once loaded, open the YouTube Music Account menu, tap **Music presence**, enter the HTTPS origin (no path) and the write key, and choose Save and enable. The read key remains on the VPS or a future authorized consumer. Disable and forget clears local configuration and attempts to clear the relay, with automatic expiry as fallback. The write key is stored in the app-accessible Keychain, not in preferences. If the sideloaded app cannot write to Keychain the tweak will refuse to enable.

Music metadata is sampled approximately every 15 seconds while the process is running; paused or missing playback clears activity. iOS background scheduling, private account-menu compatibility, playback-rate availability and elapsed-time freshness need device testing. No artwork or video URL is sent in this version.

## Developer tests

```sh
python -m unittest discover -s relay -v
```

See [feasibility](docs/feasibility.md), [API contract](docs/api.md), and [device test checklist](docs/device-test.md).


