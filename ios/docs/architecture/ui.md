# UI

## Status model

`SpeakerStatus.of(controller)` turns the controller's state into what every
surface shows (main screen, Live Activity). Two parts, kept separate on purpose:

- **The face's mood** only says whether sound is flowing: off (eyes closed,
  dimmed), on (eyes open, speaker grille), playing (happy eyes, bouncing
  level bars).
- **One message**: a title, an optional SF Symbol when something needs
  attention, and a detail line. Only the most important condition is shown,
  in this order: Off → Plug in → Can't start → Interrupted / Paused →
  Stopping (countdown) → Not on Wi-Fi → Not receiving → Playing → Waiting.

Problems never get their own faces; they're an icon plus text.

## Face and theme

- The face is the app icon ("singing screen": a screen with eyes, the docked
  phone as its mouth). `FaceGlyph` draws it from shapes in the icon's 100-unit
  geometry, shared with `tools/make-app-icon.swift`, so app, icon and Live
  Activity match. Shapes rather than Canvas so it renders in the widget
  extension.
- Two brand colours: yellow `#FFD23F` and ink `#14161C`. Light mode is ink on
  yellow paper, dark mode swaps them. The face's eyes are the page colour so
  they read as cut-outs.
- Settings uses the same paper and ink with cards, not the system grouped list
  colours.
- The bar animation respects Reduce Motion.

## Layout

- Portrait: face (the on/off toggle) → status → addresses.
- Landscape: status on the left, addresses on the right, both vertically
  centred on the full screen height (ignoring the safe area) so their centres
  line up.
- Several addresses (Wi-Fi, Personal Hotspot, Ethernet, VPN; IPv4 only,
  never cellular) are a swipeable pager; tap copies.
- Settings is behind the gear, top right.
