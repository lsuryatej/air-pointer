# Air Pointer

Use your hand as the pointer on a Mac. The built-in camera watches one hand, a pinch
works like a finger on a phone's glass, and the pointer snaps to buttons so you don't
need a steady hand. Your elbow can stay on the desk.

<img src="docs/practice.png" width="460" alt="The practice window: a line drawing of a pinching hand next to the four gestures">

| Do this | To |
|---|---|
| Move your open hand | Point |
| Pinch and let go | Click (twice for a double-click) |
| Pinch and move | Scroll. Let go while moving to flick |
| Pinch, wait for the ring to fill, move | Drag, or select text |
| Pinch, wait for the ring to fill, let go | Right-click |
| Close your hand, or put it down | Nothing, so you can rest |
| Touch the trackpad, mouse or keyboard | Take over at once |

Your hand can be upright or held flat over the desk. A flat hand does everything but scroll.

Control-Option-P turns it on and off from any app. The camera is off until then. It
also goes off after a minute without a hand, and when the Mac sleeps or locks. Pictures
are looked at on this Mac by two hand models, and are never sent. They are only saved if
you choose to film a hand test. A small view in a corner shows what the camera sees while it is
on. Turn that off in the menu. From other apps it reads only where controls are and what kind they are.

An Apple Watch can stand in for the camera: see [the watch remote](docs/watch.md). It is
new, and has not been tried on a real watch yet.

## How it got here

The first version passed its tests and was bad to use. It had a different finger for
each job and a pointer that sped up with the hand. Recording a real hand for a minute
showed why: a camera cannot tell which finger touches the thumb, a natural sweep always
landed at the fast end, and closing the fingers nudged the pointer off the button. The
tests had missed all of it, because the made-up hands in them never missed.

So the controls were rebuilt around one pinch, and the made-up hands now sway, tug and
overshoot as the recorded one does. [The design notes](docs/design.md) have the
reasoning and the research behind it.

| Made-up hands, measured by `--trials` | First version | Now |
|---|---|---|
| Time to reach a 28-point target | 2.8 s | 2.1 s |
| Time spent stretching out of the comfortable area | 57% | 6% |

These numbers compare the two versions. They do not promise what your hand will do.

Then it scrolled by itself whenever the hand was in front of the body. There, Apple's hand
model misplaces a fingertip badly twice as often. So a second model, Google's, now looks at
the same hand, and a pinch counts only when both see it and the hand is held as if it
means it. On public videos of eight people signing, where nobody asks for anything, stray
scrolling fell from 10,114 points to 757. The second look adds under a millisecond.

That went too far. The hand test below showed that in front of the body Google's model sees
fingers close, but seldom touch, so most real pinches were turned away: 1 of 6 got through.
Now it is enough that it sees them closing. Played back, all 6 get through, and stray
scrolling on those videos is 226 points.

## Build

Needs macOS 15 and Xcode 26 or later.

```bash
scripts/build-app.sh
```

This puts the app in `~/Applications`. The first time, it asks for Camera (to see your
hand) and for control of the Mac (to move the pointer and find buttons), then learns how
far you reach and lets you try every gesture before anything moves.

From macOS 27.3, control is allowed in System Settings, under Privacy & Security, then
System & App Protection Override: click +, choose Air Pointer, then Override System
Protections. The Accessibility list there only takes apps Apple has approved. On earlier
versions it is a switch under Accessibility.

## Code

- `Sources/AirPointerCore`: gestures, steering, scrolling, snapping. No macOS parts, so
  all of it is tested with `swift test`.
- `Sources/HandSight`: the two hand models. Google's is in `Models`, under Apache 2.0.
- `Sources/Sightings`: runs both models over raw video, to test on footage.
- `Sources/HandTrials`: the made-up hands, which `swift test` also uses.
- `Sources/AirPointer`: camera, pointer, overlay, menu and setup window.
- `Sources/RemoteLink`: pairing and messages, shared by the Mac and the watch.
- `Watch`: the watch app.

## Test My Hand

Made-up hands and other people's videos only go so far, so the app can measure a real one.
Test My Hand, in the menu, gives ten small jobs and then the same ten again: with the hand
in front of the body, and in open space. It knows what was asked at every moment, so it can
tell a missed pinch from an imagined one. After each job it asks how that felt. Two pointer
speeds are compared without saying which is which.

Everything is saved in `~/Library/Application Support/Air Pointer/Tests` and nothing is
sent. Whether to film as well is asked first. The pointer in the test is a drawing, so
nothing on the Mac moves.

## Tools

These never open the camera or move the
pointer. Run them with `.build/release/AirPointer <tool> <path>`:

| Tool | Does |
|---|---|
| `--replay` | Plays a recording through the gestures and says what each part led to |
| `--review` | Marks a finished hand test: what was done, missed, or happened by itself. Takes its folder |
| `--trials` | Has made-up hands try every gesture and says what goes wrong (takes any path) |
| `--bench` | Times hand finding on a picture |
| `--targets` | Times the search for controls in a running app, by name |
| `--snapshots` | Draws the setup and test windows and the icon into a folder |
