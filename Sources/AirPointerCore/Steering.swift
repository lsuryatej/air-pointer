import Foundation

/// Turns movement of the hand into movement of the pointer.
///
/// Crossing the screen takes one comfortable sweep. The last bit is slower, so small
/// targets need no steady hand. What the slow part leaves behind is made up along the way
/// of the next quick move, so hand and pointer do not drift apart (PRISM, Frees and
/// Kessler 2005). At the edge of the screen the pointer waits and the hand carries on,
/// which shifts the hand's area along.
public struct Steering: Sendable {
    /// How fast the pointer goes, as a share of full speed, at a hand speed in hand sizes
    /// a second.
    public struct Feel: Sendable {
        /// How it goes from slow to full. eased: gently at both ends. arc: rises at once and
        /// levels off, a parabola, as the curve measured on a MacBook's trackpad does (An and
        /// others, UIST 2025).
        public enum Curve: String, Codable, Sendable { case eased, arc }
        public var curve = Curve.eased
        public var slow = 0.45 // share of full speed for fine work
        public var slowBelow = 0.5, fullAbove = 2.8 // hand sizes a second
        public var catchUp = 0.45 // most a quick move may be sped up or slowed to make up
        public var steadiness = 1.6, eagerness = 4.0 // of the smoothing
        public var play = 0.01 // hand sizes a resting hand may tremble without effect
        public init() {}
        /// The trackpad's curve, not as steep: it goes 10 times as far when quick, and a hand in the air overshoots at that.
        public static let trackpad = { var f = Feel(); (f.curve, f.slow, f.slowBelow, f.fullAbove) = (.arc, 0.3, 0, 2.8); return f }()

        func share(_ speed: Double) -> Double {
            let s = max(0, min(1, (speed - slowBelow) / (fullAbove - slowBelow)))
            return slow + (1 - slow) * (curve == .arc ? s * (2 - s) : s * s * (3 - 2 * s))
        }
    }

    public var feel: Feel
    /// Screen points for one hand size of movement, at full speed.
    public var full: Point
    public var area: Box
    public private(set) var speed = 0.0 // hand sizes a second
    private var filter: OneEuro
    private var last: Point?
    private var rest = Point.zero // the hand has to leave this spot to move anything
    private var time = 0.0
    private var owed = Point.zero // how far a pointer at full speed throughout would be ahead

    public init(fit: Fit = Fit(), area: Box, feel: Feel = Feel()) {
        (self.area, self.feel) = (area, feel)
        full = Point(area.width / fit.reach.x, area.height / fit.reach.y) * fit.speed
        filter = OneEuro(steadiness: feel.steadiness, eagerness: feel.eagerness)
    }

    /// Starts measuring from here, without moving anything.
    public mutating func settle(_ hand: Point, at t: Double) {
        filter.reset()
        last = filter.update(hand, at: t)
        rest = last!
        (speed, time) = (0, t)
    }

    /// hand: where it is, in hand sizes. Returns where the pointer goes from `place`.
    public mutating func move(_ hand: Point, from place: Point, at t: Double) -> Point {
        guard let before = last, t > time else {
            settle(hand, at: t)
            return place
        }
        let now = filter.update(hand, at: t)
        speed += (apart(now, before) / (t - time) - speed) * 0.5
        (last, time) = (now, t)

        // A hand is never quite still, so a tiny circle around where it rests moves nothing.
        let pull = now - rest, far = apart(now, rest)
        let play = feel.play * max(0, 1 - speed / 1.2)
        guard far > play else { return place }
        let by = pull * ((far - play) / far)
        rest += by

        let whole = by * full
        var step = whole * feel.share(speed)
        owed += whole - step
        let length = apart(step, .zero)
        if feel.share(speed) > 0.6, length > 0 {
            // Only along the way it is going, so it never veers off.
            let way = step / length, most = length * feel.catchUp
            let extra = way * max(-most, min(most, (owed * way).sum()))
            step += extra
            owed -= extra
        }
        let next = area.kept(place + step)
        // Past the edge there is nothing to make up.
        owed = area.kept(next + owed) - next
        return next
    }
}
