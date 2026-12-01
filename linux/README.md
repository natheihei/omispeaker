# Omarchy setup

The desktop side is a single PipeWire config file. It adds an output device
"Omispeaker (iPhone)" that sends whatever plays on it to the phone as RTP
(see [`docs/protocol.md`](../docs/protocol.md) for the exact format).
No daemon, no discovery: the phone's IP is fixed.

## 1. Give the phone a fixed IP

1. On the iPhone: **Settings → Wi-Fi → (i) next to your network → Private Wi-Fi
   Address → Fixed** (or Off). Otherwise the phone's MAC address can rotate and
   the router reservation below stops matching.
2. On your router: add a DHCP reservation for that MAC address.
3. Note the IP. The examples below use `192.168.1.50`.

## 2. Create the PipeWire config

Create `~/.config/pipewire/pipewire.conf.d/omispeaker.conf`. Required settings:

| Key | Value | Why |
|---|---|---|
| `destination.ip` | the phone's IP | Default is a multicast address the app does not listen on. |
| `destination.port` | `46000` | Default is a **random** port in 46000–47024. |
| `audio.format` | `"S16BE"` | The format the app expects. |
| `audio.rate` | `48000` | |
| `audio.channels` | `2` | |
| `audio.position` | `[ FL FR ]` | |
| `stream.props.media.class` | `"Audio/Sink"` | Makes it an output device. Without it the node is a capture stream (`Stream/Input/Audio`), not listed under Sinks. |
| `stream.props.node.name` | `"omispeaker"` | Stable name for `wpctl` / scripts. |
| `stream.props.node.description` | `"Omispeaker (iPhone)"` | Name shown in the sound menu. |

Leave everything else at its default (`net.mtu = 1280`, `sess.min-ptime = 2`,
`sess.max-ptime = 20`, `net.ttl = 1`). Do not set `sess.media = "opus"`.

Example, based on the example in `man pipewire-module-rtp-sink` /
<https://docs.pipewire.org/page_module_rtp_sink.html>:

```
context.modules = [
  { name = libpipewire-module-rtp-sink
    args = {
      destination.ip   = "192.168.1.50"
      destination.port = 46000
      audio.format     = "S16BE"
      audio.rate       = 48000
      audio.channels   = 2
      audio.position   = [ FL FR ]
      stream.props = {
        media.class      = "Audio/Sink"
        node.name        = "omispeaker"
        node.description = "Omispeaker (iPhone)"
      }
    }
  }
]
```

Apply it:

```bash
systemctl --user restart pipewire pipewire-pulse wireplumber
```

Check the device exists. It must be listed under **Sinks**, not Streams:

```bash
wpctl status | grep -i omispeaker
```

## 3. Play something

Pick "Omispeaker (iPhone)" in Omarchy's audio menu, or:

```bash
pw-play --target omispeaker /usr/share/sounds/freedesktop/stereo/complete.oga
```

The app must be open on the phone and the phone plugged into a charger.

## 4. Checks to report back

These confirm details the iOS app currently assumes. Run them once and note
the results (they go into `docs/protocol.md`).

**a. Packets go to the phone, and their format**

```bash
sudo tcpdump -n -i any -T rtp udp port 46000 -c 20
```

While something plays, note:
- the destination IP and port (should be the phone, 46000)
- `pt` (payload type) — expected 127
- the UDP payload length — expected about 1200–1280 bytes; it must be a
  multiple of 4 after the 12-byte RTP header

**b. What happens when nothing plays**

Start the `tcpdump` above without `-c 20`, play a sound, let it finish, and
watch for 30 seconds. Does PipeWire

- stop sending (packets stop a few seconds after the sound ends), or
- keep sending silence (packets continue)?

**c. Does it resume cleanly**

After (b), play again. Do packets resume with no restart of PipeWire?

## Troubleshooting

- **Not in the sound menu / not under Sinks, and the log says "no target node
  available":** `media.class = "Audio/Sink"` is missing from `stream.props`.
- **No packets in tcpdump:** check the device is selected as output, and that
  the config file is in `pipewire.conf.d/` (not `pipewire-pulse.conf.d/`).
  `journalctl --user -u pipewire -b` shows config parse errors.
- **Packets go out but the phone hears nothing:** the phone IP changed, the
  app is not open / not on a charger, or the Wi-Fi network isolates clients
  (common on guest networks).
- **Firewall:** outgoing UDP is normally allowed. Nothing needs to be opened on
  the desktop; the phone never sends anything back.
