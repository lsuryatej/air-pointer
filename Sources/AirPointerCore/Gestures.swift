import Foundation

/// What suits one person. Setup learns the reach, the menu sets the speed.
public struct Fit: Equatable, Sendable {
    /// How far the hand goes to cross the screen, in hand sizes: across, and up and down.
    public static let usualReach = Point(2.3, 1.4)
    public var reach: Point
    /// How far the pointer goes for the same movement. 1 is normal.
    public var speed: Double
    public init(reach: Point = Fit.usualReach, speed: Double = 1) { (self.reach, self.speed) = (reach, speed) }
}

/// What the hand asks the Mac to do. Places are in screen points.
public enum Action: Equatable, Sendable {
    case appear
    case move(Point)
    case click(Point, clicks: Int)
    /// Held still long enough to pick something up.
    case grab(Point)
    /// The button goes down once a grabbing hand moves.
    case press(Point)
    case drag(Point)
    case release(Point)
    case secondaryClick(Point)
    case scroll(Point)
    /// How fast the page was going, in points a second.
    case endScroll(Point)
    /// A touch stops a page that is still moving.
    case stopPage
    case vanish
}

/// A pinch is a finger on glass. An open hand moves the pointer. Pinch and let go to
/// click, pinch and move to scroll. Hold a pinch still for a moment to pick something up:
/// move to drag it, or let go for a secondary click.
///
/// A hand held flat may do all of that but scroll, because hands that are only talking are
/// often flat, and move.
///
/// It does not matter which finger meets the thumb, because a camera cannot tell. And
/// nothing is sent until it is certain what a pinch is.
///
/// Movement is measured in hand sizes, so it feels the same near the camera and further away.
public struct Gestures: Sendable {
    public enum Touch: Equatable, Sendable { case none, touching, scrolling, holding, dragging }

    /// Set before a hand appears.
    public var fit: Fit { didSet { if fit != oldValue { steering = Steering(fit: fit, area: area) } } }
    public var area: Box { didSet { if area != oldValue { steering = Steering(fit: fit, area: area) } } }
    public var place: Point
    /// Whether the page is still moving. A pinch then stops it instead of clicking.
    public var isCoasting = false
    /// 0 when open, 1 when pinched. For drawing.
    public private(set) var closeness = 0.0
    public private(set) var touch = Touch.none
    /// How much of the wait for picking up is over, from 0 to 1. For drawing.
    public private(set) var patience = 0.0
    public private(set) var isActive = false
    public var isSideways: Bool { along?.x == 1 }
    /// How fast the hand goes, in hand sizes a second.
    public var speed: Double { steering.speed }

    static let pinch = 0.3 // thumb to fingertip when touching, in hand sizes; recorded pinches stay under 0.2
    static let settle = 0.3 // seconds an open hand must be seen before it steers
    static let settleFlat = 0.6 // and a flat one, which may only be on its way somewhere
    static let shutting = 0.65 // a finger gap this much of what it just was is closing
    static let grace = 0.3 // seconds the hand may vanish without letting go
    static let heldGrace = 0.6 // and while pinching, when fingers hide each other
    static let smallest = 0.034 // frame widths; smaller hands belong to someone further away
    static let jump = 25.0 // hand sizes a second; faster than that is another hand
    static let bump = 0.1 // seconds after touching for which the pinch still tugs at the hand
    static let hurry = 3.5 // hand sizes a second; nobody aims a pinch while going faster than that
    static let closing = 0.4 // seconds fingers take to close at most
    static let slack = 0.2 // hand sizes a touching thumb may wander before it scrolls; recorded taps stay under 0.15
    public static let hold = 0.55 // seconds to pick something up; 62 of 65 recorded clicks were shorter
    static let doubleClick = 0.5 // seconds from letting go to the next pinch
    static let page = 950.0 // points a page scrolls for one hand size

    private struct Moment { var t: Double, place: Point, gap: Double, hand: Point }
    private var steering: Steering
    private var sizes: [(t: Double, size: Double)] = []
    private var trail: [Moment] = []
    private var last: Hand?
    /// How far each has come, in hand sizes. The knuckles hardly move when fingers pinch, so
    /// they point. The thumb is what touches, and goes twice as far when the wrist bends, so
    /// it scrolls.
    private var knuckles = Point.zero, thumb = Point.zero
    private var pace = 0.0 // of the knuckles, in hand sizes a second
    private var wasQuick = false // the hand was on its way somewhere when it pinched
    private var seen = 0.0
    private var arrived: Double?
    private var began = 0.0 // when this pinch started
    private var start = Point.zero, held = Point.zero // and where thumb and knuckles were
    private var first = Point.zero // the thumb at the very start, before any allowance
    private var isSettled = false
    private var least = 1.0
    private var along: Point? // the one direction this scroll goes
    private var stopped = false // this pinch only stopped the page
    private var isFlat = false // this pinch is a flat hand's
    private var gaps: [(t: Double, gap: Double)] = [] // for whichever model sees the fingers furthest apart
    private var opening = 0, folded = 0
    private var lastOpen = 0.0
    private var quietUntil = 0.0
    private var clicks = 0
    private var lastClick = (t: -10.0, place: Point.zero)

    public init(fit: Fit = Fit(), area: Box = Box(x: 0, y: 0, width: 1512, height: 982), feel: Steering.Feel = .init()) {
        (self.fit, self.area) = (fit, area)
        steering = Steering(fit: fit, area: area, feel: feel)
        place = area.middle
    }

    public mutating func update(_ hand: Hand?, at t: Double) -> [Action] {
        guard let hand, hand.size > Self.smallest, !isAnother(hand, at: t) else {
            let limit = touch == .none ? Self.grace : Self.heldGrace
            return t - seen > limit && (isActive || arrived != nil) ? leave() : []
        }
        let before = last
        let dt = t - seen
        (seen, last) = (t, hand)
        sizes.append((t, hand.size))
        sizes.removeAll { t - $0.t > 3 }
        gaps.append((t, hand.mostOpen))
        gaps.removeAll { t - $0.t > 0.6 }
        // A hand that tips forward seems to shrink, so measure by how it usually looks.
        let size = sizes.map(\.size).sorted()[Int(Double(sizes.count) * 0.85)]
        // Added up from step to step: dividing where it is would shove it whenever the size changes.
        if let before {
            var by = (hand.anchor - before.anchor) / size
            if dt > 0.08, apart(by, .zero) > 0.5 {
                // Back from out of sight somewhere else, or another hand: carry on from there.
                by = .zero
            } else {
                thumb += hand.thumbMoved(since: before) / size
            }
            knuckles += by
            pace += (apart(by, .zero) / max(dt, 0.01) - pace) * 0.5
        }
        let gap = hand.gap / ((size + hand.size) / 2)
        let on = Self.pinch

        if !isActive {
            // Hands on the keyboard and passing hands are not asking for the pointer.
            let isUp = hand.isRaised && hand.openFingers >= 3
            guard isUp || hand.isHeldOut && hand.openFingers >= 2, gap > on * 1.4 else {
                arrived = nil
                return []
            }
            guard let since = arrived else {
                arrived = t
                return []
            }
            guard t - since >= (isUp ? Self.settle : Self.settleFlat) else { return [] }
            isActive = true
            trail = []
            steering.settle(knuckles, at: t)
            return [.appear, .move(place)]
        }

        closeness = max(0, min(1, (on * 2.4 - gap) / (on * 1.4)))
        defer {
            trail.append(Moment(t: t, place: place, gap: gap, hand: thumb))
            trail.removeAll { t - $0.t > 0.5 }
        }
        guard touch == .none else { return pinched(hand, gap, on, t) }

        // A fist, or a hand being put down, lets go of the pointer.
        folded = hand.isFist || !hand.isUp || gap < on && hand.isClosing ? folded + 1 : 0
        if folded >= 2 || t < quietUntil {
            steering.settle(knuckles, at: t)
            return []
        }
        // Fingers that were not seen to close did not pinch at anything.
        if gap > on * 1.4 { lastOpen = t }
        // In front of a body one of the models often sees the fingers close, but not all the way.
        let agree = hand.mostOpen < max(on * 1.4, Self.shutting * (gaps.map(\.gap).max() ?? 0))
        if gap < on, agree, folded == 0, hand.isMeant, pace < Self.hurry, t - lastOpen < Self.closing {
            touch = .touching
            (began, start, isSettled, least, opening, along, patience) = (t, thumb, false, gap, 0, nil, 0)
            (held, first) = (knuckles, thumb)
            (stopped, wasQuick, isFlat) = (isCoasting, pace > 1.8, hand.isFlat)
            place = aimed(t)
            return stopped ? [.stopPage] : [.move(place)]
        }
        // Closing fingers tug at the knuckles, which should not move what is about to be clicked.
        if let before = trail.last, gap < on * 2.4, gap < before.gap - 0.03 {
            steering.settle(knuckles, at: t)
            return []
        }
        place = steering.move(knuckles, from: place, at: t)
        return [.move(place)]
    }

    private mutating func pinched(_ hand: Hand, _ gap: Double, _ on: Double, _ t: Double) -> [Action] {
        least = min(least, gap)
        // A quick hand is a blur in which fingers seem to part, so be surer before dropping something.
        opening = gap > on * 1.75 || gap > on * 1.25 && gap > least + 0.25 ? opening + 1 : 0
        if opening >= (pace < 1.8 || touch == .touching ? 2 : touch == .dragging ? 4 : 3) { return open(t) }
        if opening > 0 { return [] }
        // Put down while pinching, or closing into a fist. Something being dragged is kept.
        folded = !hand.isUp || hand.isClosing && touch != .dragging ? folded + 1 : 0
        if folded >= (touch == .touching || touch == .holding ? 2 : 3) {
            patience = 0
            defer { touch = .none }
            return touch == .dragging ? [.release(place)] : touch == .scrolling ? [.endScroll(.zero)] : []
        }

        // Fingers still pressing together move the hand a little. That is not a swipe.
        if !isSettled, t - began >= Self.bump {
            isSettled = true
            if apart(thumb, start) < 0.2 { (start, held) = (thumb, knuckles) }
        }
        switch touch {
        case .touching:
            let by = thumb - start
            // Fingers that begin to open move the thumb, too.
            if gap < least + 0.12, apart(by, .zero) > (isSettled ? Self.slack : 0.35) {
                if isFlat || hand.isFlat {
                    // Nothing, until the fingers have opened again.
                    (touch, patience, lastOpen) = (.none, 0, -10)
                    steering.settle(knuckles, at: t)
                    return []
                }
                touch = .scrolling
                patience = 0
                // One way only, or a page wanders sideways while it is read.
                along = abs(by.x) > abs(by.y) * 1.3 ? Point(1, 0) : Point(0, 1)
                start = thumb
                return [.scroll(.zero)]
            }
            patience = max(0, min(1, (t - began - 0.25) / (Self.hold - 0.25)))
            guard t - began >= Self.hold else { return [] }
            touch = .holding
            (start, held) = (thumb, knuckles)
            return [.grab(place)]
        case .scrolling:
            let by = (thumb - start) * along!
            start = thumb
            // Fingers that begin to open pull the thumb back.
            guard gap < least + 0.12 else { return [] }
            return [.scroll(by * Self.page)]
        case .holding:
            guard apart(knuckles, held) > 0.11 || apart(thumb, start) > Self.slack else { return [] }
            touch = .dragging
            steering.settle(knuckles, at: t)
            return [.press(place)]
        case .dragging:
            place = steering.move(knuckles, from: place, at: t)
            return [.drag(place)]
        case .none: return []
        }
    }

    private mutating func open(_ t: Double) -> [Action] {
        defer {
            touch = .none
            (patience, opening) = (0, 0)
            // Fingers that open tug as well, and a second click has to land on the first.
            quietUntil = t + 0.12
        }
        switch touch {
        case .touching:
            // A flick can be over before it counted as scrolling.
            let speed = flicked, far = apart(thumb, first)
            if !isFlat, apart(speed, .zero) > 2.2, far > 0.35, t - began < 0.45 {
                let way = abs(speed.x) > abs(speed.y) * 1.3 ? Point(1, 0) : Point(0, 1)
                return [.scroll(speed * way * 0.03 * Self.page), .endScroll(speed * way * Self.page)]
            }
            // Not for a single frame, nor in passing, nor to stop a moving page.
            guard t - began > 0.09, !stopped, !wasQuick, apart(knuckles, held) < 0.2 else { return [] }
            let again = began - lastClick.t < Self.doubleClick && apart(place, lastClick.place) < 45
            if again { place = lastClick.place }
            clicks = again ? min(clicks + 1, 3) : 1
            lastClick = (t, place)
            return [.click(place, clicks: clicks)]
        case .holding: return [.secondaryClick(place)]
        case .dragging:
            // Let go where the hand was before the fingers began to open.
            if let before = trail.last(where: { t - $0.t > 0.12 }) { place = before.place }
            return [.release(place)]
        case .scrolling:
            return [.endScroll(flicked * along! * Self.page)]
        case .none: return []
        }
    }

    /// How fast the thumb was going before the fingers opened, in hand sizes a second.
    private var flicked: Point {
        let moving = trail.filter { $0.gap < least + 0.12 && $0.t >= began }.suffix(5)
        guard moving.count > 2 else { return .zero }
        // The one in the middle, because a fingertip that comes back into view jumps.
        let steps = zip(moving, moving.dropFirst()).map { ($1.hand - $0.hand) / max($1.t - $0.t, 0.01) }
        func middle(_ v: [Double]) -> Double { let s = v.sorted(); return (s[(s.count - 1) / 2] + s[s.count / 2]) / 2 }
        return Point(middle(steps.map(\.x)), middle(steps.map(\.y)))
    }

    /// Where the hand pointed before the fingers began to close.
    private func aimed(_ t: Double) -> Point {
        let gaps = trail.map(\.gap).sorted()
        guard let usual = gaps.isEmpty ? nil : gaps[gaps.count * 3 / 4],
              let steady = trail.last(where: { $0.gap > usual * 0.8 && t - $0.t < 0.3 }) else { return place }
        return steady.place
    }

    private func isAnother(_ hand: Hand, at t: Double) -> Bool {
        guard let last, isActive, t - seen < Self.grace else { return false }
        return apart(hand.anchor, last.anchor) / last.size > max(0.5, Self.jump * (t - seen))
    }

    private mutating func leave() -> [Action] {
        let was = (isActive, touch)
        isActive = false
        touch = .none
        (arrived, last) = (nil, nil)
        (closeness, patience, folded, opening) = (0, 0, 0, 0)
        (sizes, gaps, trail) = ([], [], [])
        guard was.0 else { return [] }
        return (was.1 == .dragging ? [.release(place)] : was.1 == .scrolling ? [.endScroll(.zero)] : []) + [.vanish]
    }

    /// Stops everything at once, for instance when the trackpad is touched.
    public mutating func cancel() -> [Action] { leave() }
}
