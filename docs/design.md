# How Air Pointer works, and why

Written 31 December 2026, after a live test went badly and a one-minute recording of a
real hand showed why.

## What was wrong

| What it felt like | What the recording showed |
|---|---|
| Scrolling does nothing, or clicks | Scrolling needed a pinch with the middle finger. In a real one, both fingertips look equally close to the thumb, so the camera cannot say which finger it is. |
| Too sensitive | Speed grew from 230 to 1,500 points for the same movement. An everyday sweep of the hand landed at the fast end and overshot. |
| Clicks land beside things | Closing the fingers moves the knuckles by 0.05 to 0.11 hand sizes, starting 0.13 s before they touch and lasting 0.1 s after. |
| Clicks turn into drags | The button went down at the first touch, so any movement after it dragged. |
| It passed its tests | The made-up hands were told the speed curve, so they never overshot. Real people learn it roughly. |

## The idea: a pinch is a finger on glass

One pinch, with whichever finger, does everything. What happens next decides what it was,
the way it does on a phone:

| Do this | To |
|---|---|
| Move an open hand | Move the pointer |
| Pinch and let go | Click, where the hand was before the fingers began to close |
| Pinch and move | Scroll. Let go while moving to flick |
| Pinch, hold still for a moment, move | Drag, or select text |
| Pinch, hold still for a moment, let go | Right-click |

Nothing is sent until the gesture is certain, so a wrong guess costs nothing.

A thumb also meets a finger on the way to a fist. The last two fingers tell them apart:
they were folded in none of 369 recorded frames of pinching, and in most frames of a
closing hand.

## Pointing

- Speed hardly changes with how fast the hand moves: full speed for crossing the screen,
  a little under half of it for the last bit. The slow part is made up during the next fast move, so
  the hand and the pointer drift apart far less (as in PRISM, Frees and Kessler 2005).
- Full speed is set by how far the hand comfortably reaches, separately for across and up
  and down. An elbow on the desk reaches less far up and down.
- Pushing past the edge of the screen shifts the hand's area along, so there is no edge of
  the picture and nothing to lift off.

## Sources

- Wolf and others, CHI 2020: pressing a button caused 30% of pointing errors in the air.
  Using the place from before the press removed a quarter of those.
- Brown and Stuerzlinger, 2014: moving the whole hand made fewer errors than moving a
  finger. A resting elbow was neither faster nor slower, so it can be chosen for comfort.
- Casiez and others, CHI 2012: the One Euro filter.
- Apple, Vision Pro: pinch to tap, pinch and move to scroll, hands resting low.
