# ios/ — agent notes

The iPhone app that plays the PipeWire RTP stream. User-facing quickstart:
[README.md](README.md). The wire format it must accept:
[../docs/protocol.md](../docs/protocol.md).

## Layout

| Path | What |
|---|---|
| `Omispeaker/` | App target: SwiftUI screens, `SpeakerController` (owns the pipeline), audio session, charger and network monitors, Live Activity manager |
| `OmispeakerWidgets/` | Widget extension; contains only the Live Activity UI |
| `Shared/` | Compiled into **both** targets: theme colours, the face drawing, the Live Activity attributes, the on/off intent |
| `OmispeakerCore/` | Swift package with the platform-independent audio code (RTP parsing, jitter buffer, resampler, receiver, playback engine) and the Mac test listener `omispeaker-listen` |
| `Config/` | Info.plists (background audio, Local Network and microphone texts; widget extension point) and `Signing.xcconfig` (team and bundle ID prefix, overridden by the gitignored `Signing.local.xcconfig`) |
| `tools/make-app-icon.swift` | Renders the app icon PNGs |
| `docs/architecture/` | Design decisions and invariants |
| `docs/logs/` | What was verified on a real device, and when |

## Commands

Run from `ios/`. `<udid>` comes from `xcrun devicectl list devices`.

```bash
# Core tests (fast, no device)
(cd OmispeakerCore && swift test)

# Build for a connected iPhone (signs and provisions as needed)
xcodebuild -project Omispeaker.xcodeproj -scheme Omispeaker -configuration Debug \
  -destination 'id=<udid>' -derivedDataPath /tmp/omi-dd -allowProvisioningUpdates build

# Install, launch, screenshot
xcrun devicectl device install app --device <udid> /tmp/omi-dd/Build/Products/Debug-iphoneos/Omispeaker.app
xcrun devicectl device process launch --device <udid> --terminate-existing <bundle-prefix>.omispeaker
xcrun devicectl device capture screenshot --device <udid> --destination /tmp/shot.png

# Re-render the app icon (light, dark, tinted)
swift tools/make-app-icon.swift
```

No simulator runtime is assumed; verify UI on the device with screenshots.

## Rules

- Swift 6 language mode with strict concurrency; iOS 17 minimum.
- Never put a Team ID or personal bundle ID in `project.pbxproj`; signing
  comes from `Config/Signing.xcconfig` and the local override. With
  `core.hooksPath = .githooks`, `.githooks/post-checkout` copies the local
  override into new worktrees from the main checkout; if a worktree builds
  as `com.example`, copy it by hand.
- The Xcode project uses folder-synchronised groups: a new `.swift` file in
  `Omispeaker/`, `OmispeakerWidgets/` or `Shared/` is picked up without
  editing `project.pbxproj`. New targets or folders do need pbxproj edits.
- Anything the widget extension draws must be in `Shared/` and built from
  SwiftUI shapes (no Canvas, no timers); the face is `FaceGlyph`.
- Keep scope to playing audio. No Now Playing / remote commands, home-screen
  widgets, discovery or a control channel unless asked.
- Audio-path changes: read [audio-pipeline.md](docs/architecture/audio-pipeline.md)
  first and keep `swift test` passing. A change to what's accepted on the wire
  is a change to `../docs/protocol.md` and the Linux config too.
- After testing on the device, add an entry to [device-testing.md](docs/logs/device-testing.md).

## Docs

- [architecture/audio-pipeline.md](docs/architecture/audio-pipeline.md): receiver → buffer → drift correction → output
- [architecture/app-lifecycle.md](docs/architecture/app-lifecycle.md): when it runs, interruptions, background, Live Activity
- [architecture/ui.md](docs/architecture/ui.md): status model, face, theme, layouts
- [logs/device-testing.md](docs/logs/device-testing.md): device verification log
