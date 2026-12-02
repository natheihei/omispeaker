# Omispeaker

Use an iPhone as a wireless speaker for an Omarchy (Arch + PipeWire) desktop.
PipeWire sends raw audio over RTP to the phone's IP; the iOS app receives it,
buffers it briefly and plays it. The app only runs while it's switched on and
the phone is charging.

```
Desktop apps ─► PipeWire sink "Omispeaker (iPhone)" ── RTP/UDP :46000 ──► iPhone app ─► speaker
```

There is no daemon, discovery or control channel: the Linux side is one static
PipeWire config with the phone's fixed IP.

| Path | What |
|---|---|
| [`ios/`](ios/README.md) | The iPhone app (SwiftUI, iOS 17+), its Live Activity and the audio core |
| [`linux/`](linux/README.md) | PipeWire setup on Omarchy |
| [`docs/`](docs/) | Contracts shared by both sides: [`protocol.md`](docs/protocol.md) is the audio stream format |
| `tools/` | Test audio senders for when the desktop isn't around |

## Quickstart

1. Build and run the app on the iPhone: [`ios/README.md`](ios/README.md).
2. Plug the phone in. The app shows its address and "Waiting".
3. Send audio, either:
   - from Omarchy: set up PipeWire as in [`linux/README.md`](linux/README.md)
     and choose "Omispeaker (iPhone)" as the output, or
   - from a Mac, standing in for Omarchy (needs ffmpeg):

     ```bash
     tools/send-test-audio.sh <phone-ip>                # 440 Hz tone, until Ctrl-C
     tools/send-test-audio.sh <phone-ip> <audio-file>   # loops any file ffmpeg reads
     ```

## License

MIT, see [LICENSE](LICENSE).
