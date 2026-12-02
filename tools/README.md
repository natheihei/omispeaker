# Tools

Stand-ins for the Linux desktop while developing: they send the same stream
PipeWire does (RTP, L16, 48 kHz, stereo, to UDP port 46000), so the app can be
tested from a Mac.

## Send test audio

Needs ffmpeg (`brew install ffmpeg`). The phone must be on a charger with the
app open, on the same network.

```bash
tools/send-test-audio.sh <phone-ip>                # 440 Hz tone, until Ctrl-C
tools/send-test-audio.sh <phone-ip> <audio-file>   # loops any file ffmpeg reads
tools/send-test-audio.sh <phone-ip> <file> <port>  # another port (default 46000)
```

The phone's address is on the app's main screen.

## Test song

```bash
tools/make-test-song.py                                   # writes tools/test-song.wav (2 min)
tools/send-test-audio.sh <phone-ip> tools/test-song.wav
```

A 2-minute track made for listening tests (pure Python, no dependencies):

| Time | What | Listen for |
|---|---|---|
| 0:00 | Three plucks on the left only, then on the right only | Channels the right way round |
| 0:04 | Music at 120 bpm | A steady beat makes dropouts and timing hiccups easy to hear |
| 1:00 | Sine sweep, 100 Hz to 4 kHz | Clicks, crackle and gaps are most obvious here |
| 1:10 | 2 s of silence | No hiss, buzz or clicks |
| 1:12 | Music again until 2:00 | |

To test without a phone at all, `ios/OmispeakerCore` has a Mac listener that
runs the app's receive, buffer and playback code; see
[`ios/README.md`](../ios/README.md#develop-without-a-phone).
