# Device testing log

What has been checked on a real iPhone, and what hasn't yet. Things the code
and `swift test` can't tell you: how it sounds, how iOS treats the app, how
the UI actually renders.

Device: iPhone 16 Pro. Sender: `tools/send-test-audio.sh` from a Mac on the
same Wi-Fi unless noted.

## Changelog

- 2026-12-04 — Screen stays on while the speaker is on and the app is in
  front (verified on a charger by the user). Switching off / leaving the app
  letting it lock again not checked yet.
- 2026-12-02 — Speaker lock (on by default) installed: app starts with it, no
  microphone prompt and no mic indicator. Routing with AirPods/Bluetooth not
  checked yet.
- 2026-12-02 — Face switch verified on the Lock Screen and in StandBy.
- 2026-12-02 — Expanded island re-centred: face + status as one centred group;
  the countdown no longer pushes it left (timer width bounded). Verified on
  the device by the user.
- 2026-12-02 — Live Activity switch (tap the face) installed. Card and
  expanded island trimmed to face + status line (detail and address made the
  face jump between states); waiting to be checked on the Lock Screen,
  expanded island and StandBy.
- 2026-12-01 — Live Activity: compact island verified; Lock Screen, expanded
  island and StandBy still open.
- 2026-12-01 — Landscape main screen alignment measured and fixed.
- 2026-12-01 — New main screen (face toggle) verified in portrait.
- 2026-12-01 — M1 first sound, background playback, bass distortion traced to
  the speaker.

## Results

### M1: first sound — 2026-12-01

- Audio from the Mac plays, including with the app in the background.
- **Bass distortion at high volume is the iPhone speaker, not the stream.**
  The same audio file AirDropped to the phone and played there distorts the
  same way. The stream itself is bit-exact apart from drift resampling.

### Main screen — 2026-12-01

- Portrait: face, status and address pager render as designed.
- Landscape: the left block (face + status) first sat lower than the address
  card because it was centred within the safe area and the card's page dots
  shifted the card up. After centring both on the full height and padding the
  left block by the dots' height, the two centres line up within 1–2 pt in
  device screenshots.

### Live Activity — 2026-12-01, 2026-12-02

- Compact Dynamic Island: face on the left, "Waiting" on the right. ✅
- Expanded island: face and status centred as one group, in the normal and
  "Stopping in…" states (the countdown first pushed the group left, until the
  timer's width was bounded). ✅
- Face switch on the Lock Screen card and in StandBy (after tapping the
  bubble): turns the speaker off and on again. ✅

## Still to test

- [ ] Speaker lock: with AirPods or a Bluetooth speaker connected, audio
      stays on the speaker (Settings → Output says "Speaker"); with the lock
      off, it goes to them. Also wired headphones. Output still 48 kHz.
- [ ] Face switch in the expanded island.
- [ ] Switching on after the app has been suspended for a while: audio
      restarts in the background without opening the app.
- [ ] M2 on the device: a call and an alarm interrupt and resume; another app
      taking the audio shows Resume; Bluetooth/headphones switch mid-stream.
- [ ] Unplug grace: countdown on screen and in the island, stops after 2 min,
      app suspends.
- [ ] Live Activity after 8 hours: ends, comes back when the app is opened.
- [ ] Real sender: PipeWire from Omarchy (see
      [`linux/docs/logs/pipewire-checks.md`](../../../linux/docs/logs/pipewire-checks.md)),
      including how the buffer target settles on real Wi-Fi.
