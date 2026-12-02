# PipeWire checks log

Confirms what the iOS app assumes about PipeWire's `module-rtp-sink` output
(see [`docs/protocol.md`](../../../docs/protocol.md)). Run on Omarchy with the
config from [`linux/README.md`](../../README.md) and the app open on a charging
phone. When a result is in, record it below and update `docs/protocol.md`
where it was "to be confirmed".

## Changelog

- 2026-12-01 — Sink didn't appear ("no target node available"); fixed by
  `stream.props.media.class = "Audio/Sink"`. Checks a–c not run yet.

## Checks

### a. Packets go to the phone, and their format

```bash
sudo tcpdump -n -i any -T rtp udp port 46000 -c 20
```

While something plays, note:
- the destination IP and port (should be the phone, 46000)
- `pt` (payload type): expected 127
- the UDP payload length: expected about 1200–1280 bytes, a multiple of 4
  after the 12-byte RTP header

Result: _not run yet._

### b. What happens when nothing plays

Start the `tcpdump` above without `-c 20`, play a sound, let it finish, and
watch for 30 seconds. Does PipeWire stop sending (packets stop a few seconds
after the sound ends) or keep sending silence?

Result: _not run yet._ The app handles both.

### c. Does it resume cleanly

After (b), play again. Do packets resume without restarting PipeWire?

Result: _not run yet._

## Findings

### 2026-12-01 — `media.class` is required

Without `stream.props.media.class = "Audio/Sink"`, `module-rtp-sink` creates a
capture stream (`Stream/Input/Audio`), not an output device: it isn't listed
under Sinks in `wpctl status`, doesn't show in the sound menu, and the log
says "no target node available". With it, "Omispeaker (iPhone)" is a normal
sink.
