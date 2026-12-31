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

## How it moves in 0.5

Added 31 December 2026, after a second live try felt worse than the first.

| Part | Before | Now | Why |
|---|---|---|---|
| Pointer between two camera pictures | Closed a share of the distance each time | A spring that settles without bouncing, leading a little | The camera gives 30 places a second and the screen shows 120. The old way sped up and slowed down with every picture. On a recorded hand the new one is 4 times smoother and trails by 28 ms instead of 36 |
| Ring around the pointer | Eased over 0.14 s, so it trailed the pointer | Always exactly on it. Only the shape springs | Apple: what is touched and what is shown should move as one thing |
| Flicked page | Lost most of its speed in 0.42 s | 0.5 s, as on an iPhone, whose scroll views keep 0.998 of it every millisecond | Familiar. What the page trails the hand by goes into the glide, not into a jump |
| Messages | Appeared and vanished | Fade in 0.15 s, out in 0.25 s | |

No bounce anywhere: Apple keeps it for movements that carry momentum of their own.

Some of this changed again after the hand test, see below.

Waits were left as they were, close to Apple's own: 0.5 s between the taps of a double-click, as
on the Mac, and 0.7 s to pick something up, where iOS takes 0.5. The recorded hand needed up
to 0.53 s for some plain clicks, so 0.5 would have turned those into right-clicks.

The speed curve is not settled. The one in use eases in and out. A MacBook's trackpad
follows something close to a parabola: it rises at once and levels off, from about 0.5 to
5.8 times the finger's movement. Made-up hands do about equally well with a milder version of
it, so the hand test compares the two.

## What the first hand test changed

One person, 20 parts, 31 December 2026. Numbers are from playing the recorded joints back
through the new rules, not from a second test.

| Seen in the test | Change | Played back |
|---|---|---|
| Upright pinches in front of the body: 1 of 6 noticed | Google's model has to see the fingers close to 0.65 of what they were, not touch | 6 of 6 |
| Flat pinches: 0 of 12 noticed, because a flat hand was never picked up | A flat hand may begin, after 0.6 s instead of 0.3. It clicks and drags but does not scroll | 12 of 12, and one extra |
| "Too long" for every wait. 62 of 65 clicks took under 0.55 s | Hold 0.55 s instead of 0.7 | |
| "Too long" for every flick | A flicked page slows down in 0.3 s instead of 0.5 | |
| "Slow to follow" in 9 of 10 jobs, and most misses went straight past the target | Smoothing reacts sooner, and the pointer looks further ahead | Trails by 30 ms instead of 47, for a little more roughness |
| "Jumpy" in 6 of 10 jobs | Snapping lets go at a higher speed than it catches at | 2.6 jumps on and off things per target instead of 3.1 |
| The hand was 55 to 85 pixels wide | The camera's picture is 1280 by 720 instead of 640 by 480 | With half the detail, Google's model saw half as many pinches in front of the body |
| "I can't see my own video" | A small view of the camera with the hand drawn on it | |

Stray scrolling on the videos of people signing went from 757 points to 226.

Tried and dropped:

- Slowing the pointer down on whatever it has snapped to. Made-up hands took up to 0.4 s longer
  for each target, because they had to pull free of the last one.
- Taking Apple's word alone for when fingers touch. Stray scrolling rose to 1,105 points, and
  some clicks turned into right-clicks.
- A hand on its side, as for shaking hands. In front of the body no rule found its pinches.

## Sources

- Wolf and others, CHI 2020: pressing a button caused 30% of pointing errors in the air.
  Using the place from before the press removed a quarter of those.
- Brown and Stuerzlinger, 2014: moving the whole hand made fewer errors than moving a
  finger. A resting elbow was neither faster nor slower, so it can be chosen for comfort.
- Casiez and others, CHI 2012: the One Euro filter.
- Apple, Vision Pro: pinch to tap, pinch and move to scroll, hands resting low.
- Benitez-Garcia and others, IPN HandS, Applied Sciences 2025 (CC BY 4.0), by way of
  yangzijing/ipn-hands-2d-browser-samples: the pictures and joints measured above.
- An, Lee and Park, UIST 2025 (LibPad): the Mac trackpad's speed curve, measured.
- Apple, WWDC 2018, Designing Fluid Interfaces, and WWDC 2020, Design for the iPadOS pointer.
- Wikimedia Commons: eight public domain or CC0 videos in American and Ghanaian Sign Language.
