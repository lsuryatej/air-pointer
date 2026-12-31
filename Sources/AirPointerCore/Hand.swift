import Foundation

public typealias Point = SIMD2<Double>

public func apart(_ a: Point, _ b: Point) -> Double {
    let d = a - b
    return (d * d).sum().squareRoot()
}

/// One hand in one camera frame. Points are in the usual order of 21: wrist,
/// then thumb, index, middle, ring and little finger from the palm outwards.
/// The frame is 1 wide, x runs as in a mirror and y runs down.
public struct Hand: Sendable {
    public var points: [Point]
    /// How far thumb and finger are apart for whichever model sees them furthest apart, in
    /// hand sizes. A pinch only begins once both see one, or see the fingers close.
    var mostOpen = 0.0
    /// How far the two models are apart over most of the hand, in hand sizes.
    var clash = 0.0

    public init?(points: [Point]) {
        guard points.count == 21 else { return nil }
        self.points = points
    }

    /// The knuckles. They hardly move when the fingers pinch, so they steer.
    public var anchor: Point { (points[5] + points[9] + points[13] + points[17]) / 4 }

    /// How big the hand looks, from whichever way of measuring is less foreshortened.
    public var size: Double {
        max(apart(points[0], points[9]), 1.4 * apart(points[5], points[17]))
    }

    /// From the thumb to the nearer of the first two fingertips.
    var gap: Double { min(apart(points[4], points[8]), apart(points[4], points[12])) }

    /// How far the thumb moved. Its tip and the joint below go together, within 0.05 hand sizes
    /// over a whole recorded scroll, so a tip that jumps alone was misread.
    func thumbMoved(since before: Hand) -> Point {
        let tip = points[4] - before.points[4], below = points[3] - before.points[3]
        return apart(tip, below) < 0.08 * size || apart(tip, .zero) < apart(below, .zero) ? tip : below
    }

    /// Every finger folded in. A pinch leaves at least the last two out, and a relaxed hand
    /// that points at the camera only looks shorter.
    var isFist: Bool {
        [(6, 8), (10, 12), (14, 16), (18, 20)].allSatisfy { joint, tip in
            apart(points[tip], points[0]) < apart(points[joint], points[0]) * 1.02
        }
    }

    /// The last two fingers folded in. That is a hand closing, even while the thumb touches a
    /// finger: it was so in none of 369 recorded frames of pinching.
    var isClosing: Bool {
        [(14, 16), (18, 20)].allSatisfy { joint, tip in apart(points[tip], points[0]) < apart(points[joint], points[0]) }
    }

    /// Knuckles above the wrist. Not so once a hand is put down or types.
    var isUpright: Bool { points[0].y - anchor.y > 0.33 * size }

    /// Not put down.
    var isUp: Bool { isUpright || isFlat && points[0].y > anchor.y }

    /// Pointing at the camera instead of up, so that wrist, knuckles and fingertips are behind each
    /// other. Recorded flat hands were over 2 most of the time, upright ones under 1.3.
    var isFlat: Bool { 1.4 * apart(points[5], points[17]) > 1.7 * apart(points[0], points[9]) }

    /// Flat, but held up at something. On a keyboard the fingers hang lower.
    var isHeldOut: Bool {
        isFlat && points[0].y > anchor.y && points[0].y - min(points[12].y, points[16].y) > 0.45 * size
    }

    /// Held the way people hold a hand to pinch at something: upright, the last fingers out, and
    /// plain to see. All 28 recorded pinches were. A hand crossing the body, pointing, or
    /// blurred so much that the models disagree is not, and is what used to scroll by itself.
    var isMeant: Bool {
        let up = (points[0].y - anchor.y) / max(apart(anchor, points[0]), 0.001)
        let out = [(14, 16), (18, 20)].map { apart(points[$1], points[0]) / max(apart(points[$0], points[0]), 0.001) }.max()!
        return up > 0.8 && out > 1.08 && clash < 0.3
    }

    /// Held up, fingers above the knuckles and knuckles above the wrist. Hands on a
    /// keyboard reach towards the camera and are not.
    var isRaised: Bool {
        points[0].y - anchor.y > 0.45 * size && anchor.y - min(points[12].y, points[16].y) > 0.35 * size
    }

    /// The least this many fingers, not counting the thumb, that point away from the wrist.
    public var openFingers: Int {
        [(6, 8), (10, 12), (14, 16), (18, 20)].filter { joint, tip in
            apart(points[tip], points[0]) > apart(points[joint], points[0]) * 1.05
        }.count
    }
}
