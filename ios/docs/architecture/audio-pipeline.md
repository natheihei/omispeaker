# Audio pipeline

```
UDP :46000 ─► RTPReceiver ─► JitterBuffer.receive ┄┄ ring ┄┄ JitterBuffer.read ─► AVAudioEngine ─► output
             (network queue)                                  (render thread)
```

All of it lives in `OmispeakerCore` so it can be tested on the Mac
(`swift test`, `omispeaker-listen`); the app only adds the audio session and
lifecycle (see [app-lifecycle.md](app-lifecycle.md)). What arrives on the wire
is fixed by [`docs/protocol.md`](../../../docs/protocol.md).

## Invariants

- **Never play stale samples.** With no data the output is exact zeros. Old
  audio is never replayed to fill a gap.
- **Bit-exact otherwise.** Audio that arrives normally is untouched except for
  drift resampling, and a ratio of exactly 1 is an identity. Distortion heard
  on the phone is the speaker, not the stream (see the device log).
- **Fades only where the app cuts the audio.** 5 ms fades at stream start, a
  missing packet, running dry and dropping excess delay. Nothing else.
- **The render thread never allocates or waits long.** `receive` and `read`
  share one `os_unfair_lock`, held only for copies; samples live in a preallocated ring indexed by RTP
  timestamp, so reordered and duplicate packets land in place.
- **One sender.** A packet from a new address replaces the previous sender in
  `RTPReceiver`; a new SSRC (or a timestamp jump over 1 s) restarts the stream
  in the buffer. There is nothing to negotiate.

## Buffer target

Adaptive, to trade latency against dropouts:

- Starts at 60 ms. Once packets flow it is the peak packet lateness over the
  last 30 s (one-second buckets, so a burst counts at once and ages out), plus
  the output's chunk size, the fade length and 5 ms.
- Clamped to a minimum (30 ms by default, user-adjustable in Settings) and
  300 ms.
- After an underrun the target rises by 20 ms for 30 s. A gap of more than
  0.5 s between packets is the sender pausing, not the network, and cancels
  that penalty.
- If the buffer holds more than 100 ms above the target (e.g. after a burst),
  the excess is dropped at once, with fades, rather than played late.

## Clock drift

The desktop's and phone's clocks differ by tens of ppm, so a fixed buffer
would slowly fill or drain. The buffer resamples by at most ±0.2 % (32-tap
polyphase windowed-sinc) to steer its average level towards the target. The
correction is shown in Settings.

## Output

`PlaybackEngine` pulls from the buffer in an `AVAudioSourceNode`. The session
asks for 48 kHz and a 5 ms I/O buffer (preferences; iOS may choose
otherwise). End-to-end delay is expected at 60–100 ms on Wi-Fi.
