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
- The session isn't mixable, so it plays with the ringer off and calls or
  other audio apps interrupt it cleanly instead of mixing.

## Output route

**Always use iPhone speaker** (Settings, on by default) keeps the sound on the
phone when AirPods, a Bluetooth speaker or headphones connect: the phone is
the speaker, and a car or earbuds silently taking the audio is the failure
it prevents.

- `.playback` can't choose a route, so the lock uses `.playAndRecord` without
  the Bluetooth/AirPlay options and overrides the output to the speaker. Off,
  the session is plain `.playback` and the output follows the system.
- iOS drops the override on every route change, so it's re-applied on each
  one.
- **Nothing is recorded.** The engine never touches its input node. With
  that, iOS hasn't asked for microphone access and shows no mic indicator;
  the usage string is there in case it ever does.
- Switching the setting while playing restarts the pipeline (a brief gap).
- Settings → Stream → Output shows the current route's name.

## Interruptions and resets

| Event | Behaviour |
|---|---|
| Call, alarm, Siri | iOS stops the engine; status "Interrupted". On end with `shouldResume`, restart output. |
| Ended without `shouldResume` (another app took the audio) | Status "Paused" with a Resume button. Never take the audio back unasked. |
| Output change (headphones, Bluetooth, sample rate) | AVAudioEngine stops itself; start it again. |
| Media services reset | Every audio object is invalid: build a new engine, set the session up again. |

After any restart the buffer is reset: play fresh audio, not what queued up
during the interruption. The receiver keeps running throughout.

## Screen lock

While the app is in front **and** the speaker is running (switched on and on
a charger, or in the unplug grace period), the idle timer is off
(`isIdleTimerDisabled`), so a docked phone keeps showing the face instead of
locking. iOS has no "dim but don't lock" mode, so the screen doesn't dim
either; the app doesn't lower the brightness itself. Switched off, stopped,
or with the app out of the foreground, the phone dims and locks as usual.

## Live Activity

Shows the status, and works as the on/off switch, while the phone is
**docked**: on a charger, or still playing in the unplug grace period. It
stays up while switched off, so the speaker can be switched back on from it;
it ends once the phone is undocked. iOS rules shape it:

- **Can only be started in the foreground.** The manager starts one when the
  app is active and docked, and from then on updates it from the background.
- **The face is the switch** (`SetSpeakerEnabledIntent`), as on the main
  screen. The intent runs in the app, which iOS wakes or launches in the
  background. It's an `AudioPlaybackIntent` because only those may start
  audio from the background. The app re-reads the charger first (it may have
  missed a change while suspended) and waits for the activity update before
  returning, since it may be suspended again right after switching off.
- **A stale "Off" is accepted.** Switched off, the app is suspended and won't
  see the phone being unplugged, so an "Off" activity can outlive the dock.
  Tapping it then finds no charger, shows nothing playing and ends it.
- **Ended by iOS after 8 hours** (or by the user). It comes back the next time
  the app is opened; nothing tries to work around this.
- **Update only on change.** The 0.5 s status poll produces a state every
  time; the manager sends an update only when it differs, to stay within the
  update budget. Fast-changing numbers (buffer level, counters) are therefore
  not in the activity state; the countdown uses a timer text so it ticks
  without updates.
- **One activity.** One left from a previous launch is adopted; extras are
  ended.
- **Face and status line only, centred as one group.** Detail text and
  addresses are in the app, one tap away; a varying number of lines also
  made the face jump between states, and a left-aligned row left the wide
  expanded island lopsided. Off, the island's face uses solid darker colours,
  since a see-through face turns muddy on black.
- **Where the switch can be.** Buttons work only on the Lock Screen card
  (which StandBy shows enlarged when tapped) and in the expanded island. The
  compact island (face plus a short status) and minimal (the face alone,
  also StandBy's default) only show the status.
