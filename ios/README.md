# Omispeaker for iPhone

The receiving end: listens for the RTP stream on UDP port 46000 and plays it
through the phone's speaker (or whatever output is connected). It runs while
the face on the main screen is switched on and the phone is charging, and
shows its status in a Live Activity.

## Run on the iPhone

1. Copy `ios/Config/Signing.local.xcconfig.example` to
   `ios/Config/Signing.local.xcconfig` (gitignored) and fill in your Apple
   developer Team ID and a bundle ID prefix you own. Both targets pick them
   up from there. If you work in several git worktrees, run
   `git config core.hooksPath .githooks` once: new worktrees then get a copy
   of this file from the main checkout.
2. Open `ios/Omispeaker.xcodeproj` in Xcode.
3. Select your iPhone as the run destination and press Run.
4. On first launch, allow **Local Network** access. Without it no audio arrives.
5. Plug the phone into a charger. The app shows its address(es) and "Waiting
   for audio". Tap an address to copy it.

Then send audio as in the [root README](../README.md#quickstart).

## Using it

- Tap the face to switch the speaker on or off. On still waits for a charger.
- After unplugging it keeps playing for 2 minutes, then stops; plug in again
  and open the app to restart it.
- Calls, alarms and Siri pause it; it resumes when they end. If another app
  takes over the audio, a Resume button appears.
- While the phone is on a charger, the status is in the Dynamic Island, on
  the Lock Screen and in StandBy. Tap the face there (Lock Screen, long-press
  on the island, or StandBy after tapping it once) to switch the speaker on or
  off without opening the app. iOS ends Live Activities after 8 hours;
  opening the app brings it back.
- Sound stays on the iPhone's speaker even if AirPods or a Bluetooth speaker
  connect; turn off **Always use iPhone speaker** in Settings to let it follow
  the system's output instead.
- The gear opens Settings: speaker lock, minimum buffer, addresses and port,
  stream details, buffer and loss counters.

## Develop without a phone

```bash
cd ios/OmispeakerCore
swift test                                   # unit tests
swift run omispeaker-listen                  # plays the stream on this Mac
swift run omispeaker-listen --mute --record /tmp/out.wav --seconds 10
```

`omispeaker-listen` uses the same receiver, buffer and engine as the app and
prints buffer stats every second.
