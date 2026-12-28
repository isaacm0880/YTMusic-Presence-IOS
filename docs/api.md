# Relay API v1

Single configured account, one writer, one reader. TLS terminates at your reverse proxy. Every response is JSON with Cache-Control: no-store.

- GET /health: public health and disabled publisher state, no listening details.
- POST /v1/playback: Authorization: Bearer <write key>, Content-Type: application/json, max body 4096 bytes. Fields: state (playing/paused), title (required), artist, album (each max 256 chars), optional position/duration in seconds (0–86400), optional rate (0–4). Stop with exactly {"state":"stopped"}. The tweak chooses to clear on pause.
- GET /v1/playback: Authorization: Bearer <read key>. Returns {"playback":null,"discord_publisher":"disabled"} when stopped or expired, or playback object with server received_at Unix seconds. No history. Expiry is evaluated on read after 75 seconds. Readers should poll no faster than necessary and treat missing or unreachable data as clear.

Status 200 indicates relay acceptance only. 400 invalid payload, 401 missing/wrong credential, 405 unsupported method, 411 missing length, 413 oversized/empty body, 415 unsupported type, 429 writes less than two seconds apart (stop is exempt). TLS, network isolation, random distinct keys and proxy rate limits are operator responsibilities. No unauthenticated playback access.

Timing is sampled iOS Now Playing metadata and may be stale between track or seek events; do not interpret received_at as a guaranteed playback start time. A future publisher should verify freshness before showing progress.
