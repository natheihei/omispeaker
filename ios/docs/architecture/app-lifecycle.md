# App lifecycle

When the pipeline runs and how it survives iOS. `SpeakerController` owns all
of it.

## When it runs

```
running = switched on AND (on a charger OR within 2 min of unplugging)
```

- **The switch** (the face) is the user's; persisted, defaults to on. Off
  stops everything immediately, even on a charger.
- **The charger** is the real gate. The app is meant to sit docked as a
  speaker; on battery it would drain the phone. Plugging in starts it,
  unplugging starts a 2-minute grace period (shown as a countdown), then it
  stops and iOS suspends the app.
- **Once suspended it stays stopped.** There is deliberately no way to wake it
  from the desktop: no daemon, no push, no control channel. Plugging back in
  while suspended does nothing until the app is opened.

## Staying alive in the background

- `UIBackgroundModes: audio` plus a running `AVAudioEngine` keeps the app
  alive. No idle timeout: silence is output while waiting, so the session
  stays active as long as it's running.
- The session is `.playback`, not mixable, so it plays with the ringer off and
  calls or other audio apps interrupt it cleanly instead of mixing.

## Interruptions and resets

| Event | Behaviour |
|---|---|
| Call, alarm, Siri | iOS stops the engine; status "Interrupted". On end with `shouldResume`, restart output. |
| Ended without `shouldResume` (another app took the audio) | Status "Paused" with a Resume button. Never take the audio back unasked. |
| Output change (headphones, Bluetooth, sample rate) | AVAudioEngine stops itself; start it again. |
| Media services reset | Every audio object is invalid: build a new engine, set the session up again. |

After any restart the buffer is reset: play fresh audio, not what queued up
during the interruption. The receiver keeps running throughout.

## Live Activity

Shows the status while running; ended when the speaker stops. iOS rules shape
it:

- **Can only be started in the foreground.** The manager starts one when the
  app is active and running, and from then on updates it from the background.
- **Ended by iOS after 8 hours** (or by the user). It comes back the next time
  the app is opened; nothing tries to work around this.
- **Update only on change.** The 0.5 s status poll produces a state every
  time; the manager sends an update only when it differs, to stay within the
  update budget. Fast-changing numbers (buffer level, counters) are therefore
  not in the activity state; the countdown uses a timer text so it ticks
  without updates.
- **One activity.** One left from a previous launch is adopted; extras are
  ended.
- **Kept slim by choice**: one line on the Lock Screen and in the expanded
  island, face plus a short status in the compact island, the face alone in
  minimal (which is also what StandBy shows). The Lock Screen presentation
  can't be turned off, only made small.
