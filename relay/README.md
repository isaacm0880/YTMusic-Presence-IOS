# Archived playback experiment

The iOS presence build no longer uses this server. The former Theos client is preserved under legacy for reference. These steps apply only to the standalone experiment, from the repository root.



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

