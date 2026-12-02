# linux/ — agent notes

The desktop side is configuration only: one PipeWire `module-rtp-sink` config
that the user writes on Omarchy from [README.md](README.md). There is no code
here, and by design no daemon, discovery or control channel.

- The stream it must produce is fixed by [../docs/protocol.md](../docs/protocol.md).
  Changing a format setting in the README means changing the protocol and the
  iOS app together.
- This machine (a Mac) is not the Omarchy box; nothing here can be run or
  tested locally. To exercise the app without it, use `../tools/send-test-audio.sh`.
- Results from running PipeWire for real go in
  [docs/logs/pipewire-checks.md](docs/logs/pipewire-checks.md), with a changelog
  entry, and settled facts move into `../docs/protocol.md`.
