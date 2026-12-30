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
hand) and for control of the Mac (to move the pointer and find buttons), then spends
about a minute learning how far you reach and how you pinch.

From macOS 27.3, control is allowed in System Settings, under Privacy & Security, then
System & App Protection Override: click +, choose Air Pointer, then Override System
Protections. The Accessibility list there only takes apps Apple has approved. On earlier
versions it is a switch under Accessibility.

Pictures are looked at on this Mac by Apple's own hand model, and are never saved or
sent. From other apps it reads only where controls are and what kind they are.

## Code

- `Sources/AirPointerCore`: gestures, smoothing, snapping and setup maths. No macOS
  parts, so all of it is tested with `swift test`.
- `Sources/HandTrials`: the made-up hands, which `swift test` also uses.
- `Sources/AirPointer`: camera, pointer, overlay, menu and setup window.

Tools that never open the camera or move the pointer, run with
`.build/release/AirPointer <tool> <path>`: `--trials` has made-up shaky
hands try every gesture and says what goes wrong, `--bench` a picture, `--look` at a folder of
pictures, `--replay` recorded hand points, `--targets` in a running app, `--snapshots`
into a folder.
