# Air Pointer

Move your Mac's pointer with your hand. The built-in camera watches one hand, the
pointer follows it, and it snaps to buttons so you don't need a steady hand.

| Do this | To |
|---|---|
| Move your open hand | Point |
| Touch thumb and first finger | Click (twice for a double-click) |
| Hold that pinch and move | Drag |
| Pinch with the middle finger and move | Scroll, and flick to keep going |
| Tap thumb and middle finger | Right-click |
| Touch the trackpad, mouse or keyboard | Take over at once |

Control-Option-P turns it on and off from any app. The camera is off until then. It
also goes off after a minute without a hand, and when the Mac sleeps or locks.

## Build

Needs macOS 15 and Xcode 26 or later.

```bash
scripts/build-app.sh
```

This puts the app in `~/Applications`. The first time, it asks for Camera (to see your
hand) and Accessibility (to move the pointer and find buttons), then spends about a
minute learning how far you reach and how you pinch.

Pictures are looked at on this Mac by Apple's own hand model, and are never saved or
sent. From other apps it reads only where controls are and what kind they are.

## Code

- `Sources/AirPointerCore`: gestures, smoothing, snapping and setup maths. No macOS
  parts, so all of it is tested with `swift test`.
- `Sources/AirPointer`: camera, pointer, overlay, menu and setup window.

Tools that never open the camera or move the pointer, run with
`.build/release/AirPointer <tool> <path>`: `--bench` a picture, `--look` at a folder of
pictures, `--replay` recorded hand points, `--targets` in a running app, `--snapshots`
into a folder.
