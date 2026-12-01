# Omispeaker

Use an iPhone as a wireless speaker for an Omarchy (Arch + PipeWire) desktop.
PipeWire sends raw audio over RTP to the phone's IP; the iOS app receives it,
buffers it briefly and plays it. The app only runs while the phone is charging.

```
docs/protocol.md        the audio stream contract (format, port, receiver behavior)
linux/README.md         PipeWire setup on Omarchy, and checks to run there
ios/Omispeaker/         the iOS app (SwiftUI, iOS 17+)
ios/OmispeakerCore/     audio logic as a Swift package: RTP parsing, jitter buffer,
                        UDP receiver, playback engine, plus a Mac test listener
tools/send-test-audio.sh  sends a tone or audio file like PipeWire does (needs ffmpeg)
```

## Run on the iPhone

1. Open `ios/Omispeaker.xcodeproj` in Xcode.
2. Target **Omispeaker → Signing & Capabilities**: the project is set up for
   one developer team; to build under another, pick your Team and a bundle
   identifier of your own.
3. Select your iPhone as the run destination and press Run.
4. On first launch, allow **Local Network** access when asked. Without it no
   audio arrives.
5. Plug the phone into a charger. The status screen shows the phone's Wi-Fi
   address and "Waiting for audio".

## Send audio

From this Mac (stands in for Omarchy):

```bash
tools/make-test-song.py                             # writes tools/test-song.wav (2 min)
tools/send-test-audio.sh <phone-ip> tools/test-song.wav   # loops until Ctrl-C
tools/send-test-audio.sh <phone-ip>                 # 440 Hz tone
```

The test song starts with a left-only then right-only channel check, has a
steady beat (dropouts are easy to hear), a sine sweep at 1:00 (clicks are
most obvious there) and 2 s of silence at 1:10. Any audio file ffmpeg can read
works too.

From Omarchy: set up PipeWire as in [`linux/README.md`](linux/README.md), then
choose "Omispeaker (iPhone)" as the output.

## Develop without a phone

```bash
cd ios/OmispeakerCore
swift test                                   # unit tests
swift run omispeaker-listen                  # plays the stream on this Mac
swift run omispeaker-listen --mute --record /tmp/out.wav --seconds 10
```

`omispeaker-listen` uses the same receiver, buffer and engine as the app and
prints buffer stats every second.

## Status

- [x] M0 – protocol, Linux setup notes, project skeleton
- [x] M1 – first sound: receive, reorder, fixed 60 ms buffer, playback, charger gate, status screen
- [x] M2 – robustness: adaptive buffer, clock-drift correction, fades at gaps,
      interruptions (calls, alarms, other apps), output changes, media-service
      resets, 2-minute unplug grace period, minimum-buffer setting

### App behavior

- Runs only while charging. After unplugging it keeps playing for 2 minutes,
  then stops and iOS suspends it; plugging in again later means opening the app.
- Calls, alarms and Siri pause it; it resumes when they end. If another app
  takes over the audio, a Resume button appears.
- The status screen shows the phone's address, buffer level and target,
  network jitter, clock correction, output format and loss counters.
- The iPhone's own speaker distorts heavy bass at high volume; that is the
  speaker, not the stream (the stream is bit-exact apart from drift resampling).
