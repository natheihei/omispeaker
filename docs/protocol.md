# Omispeaker audio stream

How audio gets from the Omarchy desktop to the iPhone app. This is the only
interface between the two sides; there is no control channel.

```
Desktop apps ─► PipeWire sink "Omispeaker" (module-rtp-sink)
                   │  RTP over UDP, unicast
                   ▼
                iPhone app :46000 ─► jitter buffer ─► AVAudioEngine ─► speaker
```

## Transport

| Item | Value |
|---|---|
| Protocol | RTP version 2 (RFC 3550) over UDP |
| Addressing | IPv4 unicast to the phone's fixed IP. No multicast. |
| Port | 46000 on the phone. Must be set explicitly on the sender: PipeWire picks a random port in 46000–47024 by default. |
| RTCP / SAP | Not used. The receiver ignores anything that is not an RTP audio packet. |
| Direction | One way, desktop → phone. The phone never sends anything. |

## Audio format

| Item | Value |
|---|---|
| Encoding | L16: signed 16-bit PCM, big-endian, interleaved |
| Sample rate | 48 000 Hz |
| Channels | 2 (FL, FR) |
| Bytes per frame | 4 |
| RTP clock | 48 000 Hz (timestamp advances by frames per packet) |
| Payload type | Dynamic, value not fixed (PipeWire's default to be confirmed, expected 127; see the PipeWire checks log). The receiver does **not** check it. |

The format is fixed by agreement. The sender config sets it explicitly
(`audio.format = "S16BE"`, `audio.rate = 48000`, `audio.channels = 2`) and the
app assumes it. Changing it means changing both sides.

## Packets

- **Size varies.** PipeWire fills packets up to `net.mtu` (default 1280 bytes),
  bounded by `sess.min-ptime` (2 ms) and `sess.max-ptime` (20 ms). With L16
  stereo that is roughly 300 frames (~6 ms) per packet, but the receiver
  accepts any payload length that is a positive multiple of 4 bytes.
- **Initial sequence number and timestamp are random.** The receiver locks onto
  whatever the first packet carries.
- **Header extensions, CSRCs and padding** are legal RTP and are skipped
  correctly, although PipeWire is not expected to send them.

## Stream lifecycle as seen by the receiver

A "stream" is a run of packets with the same SSRC and continuous
sequence numbers / timestamps.

| Event | Receiver behavior |
|---|---|
| First packet, or SSRC changes | Start a new stream: reset the buffer, fade in. |
| Gap in timestamps | Packets lost or late. Wait for them until their play-out time, then play silence there, fading out just before and in just after. |
| Large jump in timestamp (> 1 s) | Treat as a new stream (e.g. sender restarted). |
| Packets stop | Play what is buffered, fade out as it runs dry, then output exact zeros. |
| Packets resume on the same timeline after a pause | Start from the new packet (the paused time is not played as silence), fade in. |

Whether PipeWire stops sending when nothing plays, or keeps sending silence,
is not confirmed yet (see
[`linux/docs/logs/pipewire-checks.md`](../linux/docs/logs/pipewire-checks.md)). The receiver handles both:
silence packets are played like any other audio.

## Receiver timing

How the app sizes its buffer, corrects clock drift and fades is the app's own
business, not part of this contract; see
[`ios/docs/architecture/audio-pipeline.md`](../ios/docs/architecture/audio-pipeline.md).

## Latency and A/V sync

End-to-end delay is roughly sender packet time + network + jitter buffer +
iOS output buffer, expected 60–100 ms on Wi-Fi. The app shows its measured
buffer delay on the status screen.

There is no confirmed way yet to tell PipeWire about this delay so that video
players compensate. (On the sink, `sess.latency.msec` is PipeWire's internal
node latency, not an output-delay report.) Out of scope until needed.

## Versioning

There is nothing to negotiate on the wire. This document is the contract;
change it together with both sides.
