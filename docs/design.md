# How Air Pointer works, and why

Written 30 December 2026, after a live test went badly and a one-minute recording of a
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

## A hand in front of the body

Added 31 December 2026. In free space it worked. In front of the body, pages scrolled by
themselves. Measured on 588 pictures from IPN HandS, whose joints were corrected by people:

| Fingertips, in hand sizes | In free space | In front of the body |
|---|---|---|
| Usually off by | 0.085 | 0.135 |
| Hands with a tip off by more than 0.3 | 16% | 36% |

A scroll begins once the thumb moves 0.2, so a misread tip was enough. Showing Apple's model
only the part around the hand did not help. A second model did, because the two are wrong in
different ways:

| Apart by | A fingertip is badly off |
|---|---|
| under 0.1 | 1% of the time |
| 0.1 to 0.2 | 6% |
| 0.2 to 0.35 | 15% |
| more | 65% |

What changed:

- Each joint is a blend of both, leaning towards the one that goes on from where the joint
  was. Where they clash, the joint is treated as hidden.
- A pinch begins only if both models see one, the hand is upright with a last finger out, it
  is not swinging, and the fingers were seen to close.
- The thumb's tip and the joint below it move together. A tip that jumps alone is ignored.

| | Before | Now |
|---|---|---|
| Fingertips in front of the body, off by | 0.100 | 0.076 |
| Stray scrolling, 8 people signing for 40 s each | 10,114 points | 757 points |

The second table's first row is from the same pictures made to shake a little, after joints
that are not to be trusted were held back. Two warnings. The labels began as output of
Google's model before people corrected them, which flatters it. And the rules for a pinch were
chosen with these videos and one person's recording in view, so new footage may do worse.

## Sources

- Wolf and others, CHI 2020: pressing a button caused 30% of pointing errors in the air.
  Using the place from before the press removed a quarter of those.
- Brown and Stuerzlinger, 2014: moving the whole hand made fewer errors than moving a
  finger. A resting elbow was neither faster nor slower, so it can be chosen for comfort.
- Casiez and others, CHI 2012: the One Euro filter.
- Apple, Vision Pro: pinch to tap, pinch and move to scroll, hands resting low.
- Benitez-Garcia and others, IPN HandS, Applied Sciences 2025 (CC BY 4.0), by way of
  yangzijing/ipn-hands-2d-browser-samples: the pictures and joints measured above.
- Wikimedia Commons: eight public domain or CC0 videos in American and Ghanaian Sign Language.
