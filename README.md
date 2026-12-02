<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Omispeaker app icon: a screen with a smiling face, a docked iPhone as its mouth">
</p>

<h1 align="center">Omispeaker</h1>

<p align="center">
  Turn a docked iPhone into a wireless speaker for your Linux desktop.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/iOS-17%2B-black.svg?logo=apple" alt="iOS 17+">
  <img src="https://img.shields.io/badge/Swift-6-F05138.svg?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/PipeWire-RTP-4A86C5.svg" alt="PipeWire RTP">
</p>

<p align="center">
  <img src="docs/images/main-playing.png" width="32%" alt="Omispeaker playing: a happy face with level bars, the phone's Wi-Fi address below">
  <img src="docs/images/main-off.png" width="32%" alt="Omispeaker switched off: the face dimmed with closed eyes">
</p>

Omispeaker shows up on your desktop as an ordinary output device, "Omispeaker
(iPhone)". Whatever plays there is streamed over Wi-Fi to the app, which
plays it through the iPhone's speaker. It's built for an
[Omarchy](https://omarchy.org) (Arch + PipeWire) desktop and a phone sitting
on its charging stand, but any PipeWire system works.

<p align="center">
  <img src="docs/images/omarchy-output.png" width="320" alt="Omarchy's audio menu with Omispeaker (iPhone) selected as the output">
</p>

## Features

- **Nothing to install on Linux.** One PipeWire config file adds the output;
  there's no daemon, no discovery and no control channel.
- **Smooth over real Wi-Fi.** An adaptive jitter buffer rides out network
  hiccups, clock-drift correction keeps the delay steady, and short fades
  hide anything that's lost.
- **One tap.** The face is the on/off switch: in the app, on the Lock Screen
  and in StandBy.
- **Made for the dock.** It runs only while the phone is charging (with a
  2-minute grace period after unplugging), keeps playing in the background,
  and survives calls, alarms and Siri.
- **Stays on the speaker.** AirPods or a car connecting won't steal the
  audio, unless you turn that off.

<p align="center">
  <img src="docs/images/standby.jpg" width="49%" alt="StandBy clock with Omispeaker's face in a small bubble at the top">
  <img src="docs/images/standby-playing.png" width="49%" alt="StandBy showing Omispeaker's Live Activity: the face and Playing with level bars">
</p>
<p align="center"><sub>In StandBy: the face sits above the clock; tap it for the full view.</sub></p>

## How it works

```
Desktop apps ─► PipeWire sink "Omispeaker (iPhone)" ── RTP/UDP :46000 ──► iPhone app ─► speaker
```

PipeWire's `module-rtp-sink` sends raw 48 kHz stereo audio to the phone's
fixed IP address. The app receives it, buffers it briefly and plays it. The
stream format is in [`docs/protocol.md`](docs/protocol.md).

## Quickstart

You need an iPhone on iOS 17 or later, a Mac with Xcode and an Apple
developer account to install the app, and a Linux desktop running PipeWire on
the same network.

1. **Install the app** on your iPhone: [`ios/README.md`](ios/README.md).
2. **Plug the phone in** and open Omispeaker. It shows its address and
   "Waiting for audio".
3. **Add the output on Linux**: give the phone a fixed IP and add the
   PipeWire config from [`linux/README.md`](linux/README.md).
4. **Choose "Omispeaker (iPhone)"** as the output and play something.

No Linux machine at hand? [`tools/`](tools/README.md) can send test audio
from a Mac.

## Repository

| Path | What |
|---|---|
| [`ios/`](ios/README.md) | The iPhone app (SwiftUI), its Live Activity and the audio core, with its own docs |
| [`linux/`](linux/README.md) | PipeWire setup |
| [`docs/`](docs/protocol.md) | The audio stream contract shared by both sides |
| [`tools/`](tools/README.md) | Test audio senders for development |

## License

[MIT](LICENSE)
