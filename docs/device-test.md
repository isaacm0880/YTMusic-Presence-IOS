# First device and VPS test

- Build tweak with Theos; inspect resulting deb and confirm the filter matches the actual bundle ID.
- Start relay behind TLS, check health and smoke test with distinct tokens. The read key must never be entered in the phone.
- Load into an authorized MaxMusic test build. Verify existing account items still work and opt-in button appears; verify no outbound metadata before enabling.
- Enter an invalid endpoint and check rejection. Enter correct HTTPS origin and write key; start a song; check GET playback within 15–30s.
- Switch track, pause/resume, seek, lock screen, background app, toggle offline mode, and play an offline track. Compare received metadata to device; confirm timing limitations. If artwork or elapsed data are unavailable, record rather than guess.
- Disable; verify relay clears or expires within 75s of the last accepted heartbeat. Force-close, lose internet, or restart relay; verify no stale playback returned beyond TTL.
- Verify Keychain availability after device lock/reboot, configuration not leaked in diagnostics, and no regressions in existing MaxMusic/Last.fm settings.
- Record iOS version, MaxMusic/YouTube Music versions, device and sideload method, without logging keys or personal song data.
- Discord presence must be absent at this stage; test publishing separately only after supported authorization is available.
