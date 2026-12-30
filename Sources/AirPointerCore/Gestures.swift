import Foundation

/// What suits one person. Setup learns the pinch, the menu sets the speed.
public struct Fit: Equatable, Sendable {
    public static let tightest = 0.28 // a stricter pinch than this is too easily missed
    /// Thumb to fingertip, in hand sizes, when pinched.
    public var pinch: Double
    /// How far the pointer goes for the same movement. 1 is normal.
    public var speed: Double
    public init(pinch: Double = Fit.tightest, speed: Double = 1) { (self.pinch, self.speed) = (pinch, speed) }
}

/// What the hand asks the Mac to do. Places are in screen points.
public enum Action: Equatable, Sendable {
    case appear
    case move(Point)
    case press(Point, clicks: Int)
    case drag(Point)
    case release(Point, clicks: Int)
    case secondaryClick(Point)
    case scroll(Point)
    case vanish
}

/// An open hand moves the pointer the way a finger does on a trackpad: slowly for
/// fine work, quickly to cross the screen, and closing the hand lifts it off.
/// Pinch to click; pinch and move to drag; pinch with the middle finger and move
/// to scroll, or tap it to secondary click.
///
/// Movement is measured in hand sizes, so it feels the same near the camera and
/// further away, and there is no edge of the picture to run into.
public struct Gestures: Sendable {
    public enum Finger: Sendable { case index, middle }

    public var fit: Fit
    /// The screen, and where the pointer is on it. Set both before a hand appears.
    public var area: Box
    public var place: Point
    /// 0 when open, 1 when pinched. For drawing.
    public private(set) var closeness = 0.0
    public private(set) var held: Finger?
    public private(set) var isActive = false
    /// Slow enough to be choosing something, rather than passing over it.
    public private(set) var isChoosing = false

    static let settle = 0.3 // seconds an open hand must be seen before it steers
    static let grace = 0.3 // seconds the hand may vanish without letting go
    static let heldGrace = 0.8 // and while pinching, when fingers hide each other
    static let slack = 0.16 // hand sizes a pinched hand may wander before it drags
    static let smallest = 0.045 // frame widths; smaller hands belong to someone further away
    static let doubleClick = 0.6
    static let glide = 0.32 // seconds for a flicked page to lose most of its speed
    static let page = 1100.0 // points a page scrolls for one hand size

    /// Points on screen for one hand size of movement, at a speed in hand sizes a second.
    /// Slow is finer than a trackpad. Fast crosses a screen with a flick of the wrist.
    public static func gain(_ speed: Double) -> Double {
        let s = max(0, min(1, (speed - 0.5) / 3))
        return 230 + (1500 - 230) * s * s * (3 - 2 * s)
    }

    private struct Moment { var t: Double, place: Point, gap: Double }
    private var filter = OneEuro(steadiness: 1.3, eagerness: 2.2)
    private var sizes: [(t: Double, size: Double)] = []
    private var trail: [Moment] = []
    private var drags: [(t: Double, place: Point)] = []
    private var last: Point? // the steadied hand, in hand sizes
    private var rest = Point.zero // the hand has to leave this spot to move anything
    private var speed = 0.0
    private var lastGap = 1.0
    private var arrived: Double?
    private var seen = 0.0
    private var start = Point.zero // where the hand was when it pinched
    private var moved = false
    private var clicks = 0
    private var lastClick = (t: -10.0, place: Point.zero)
    private var momentum = Point.zero
    private var lastTick = 0.0
    private var opening = 0

    public init(fit: Fit = Fit(), area: Box = Box(x: 0, y: 0, width: 1512, height: 982)) {
        (self.fit, self.area) = (fit, area)
        place = area.middle
    }

    public mutating func update(_ hand: Hand?, at t: Double) -> [Action] {
        defer { lastTick = t }
        var actions = coast(t)
        guard let hand, hand.size > Self.smallest else {
            if isActive || arrived != nil, t - seen > (held == nil ? Self.grace : Self.heldGrace) { actions += leave() }
            return actions
        }
        let dt = max(t - seen, 0.001)
        seen = t
        sizes.append((t, hand.size))
        sizes.removeAll { t - $0.t > 3 }
        // A hand that tips forward seems to shrink, so measure by how it usually looks.
        let size = sizes.map(\.size).sorted()[Int(Double(sizes.count) * 0.85)]
        let index = apart(hand.points[4], hand.points[8]) / size
        let middle = apart(hand.points[4], hand.points[12]) / size
        // In a pinch with the first finger the middle one stays well away: 0.9 in the
        // recordings. The other way round, the first finger often comes along.
        let nearest = middle < 0.5 ? Finger.middle : .index
        let on = max(fit.pinch, Fit.tightest), off = on * 1.7
        let gap = held == .index ? index : held == .middle ? min(index, middle) : nearest == .middle ? middle : index

        if !isActive {
            // Hands on the keyboard and passing hands are not asking for the pointer.
            guard hand.isRaised, hand.openFingers >= 3, gap > on * 1.5 else {
                arrived = nil
                return actions
            }
            guard let since = arrived else {
                arrived = t
                return actions
            }
            guard t - since >= Self.settle else { return actions }
            isActive = true
            settle(on: hand, size, t)
            return actions + [.appear, .move(place)]
        }

        let by = travel(hand, size, t, dt, isClosing: held == nil && gap < on * 2.2 && gap < lastGap - 0.02)
        lastGap = gap
        trail.append(Moment(t: t, place: place, gap: gap))
        trail.removeAll { t - $0.t > 0.5 }
        closeness = max(0, min(1, (off * 1.5 - gap) / (off * 1.5 - on)))

        guard let finger = held else {
            // A closed hand is lifted off, so it can go back to where it is comfortable.
            if hand.isCurled(pinching: nearest) {
                settle(on: hand, size, t)
                return actions
            }
            if gap < on { return actions + close(nearest, hand, size, t) }
            place = kept(place + by)
            actions.append(.move(place))
            return actions
        }

        // Fast moves can look open for a single frame, so wait for a second one.
        opening = gap > off ? opening + 1 : 0
        if opening >= 2 { return actions + open(t) }

        if !moved {
            moved = apart(hand.anchor / size, start) > Self.slack
            return actions
        }
        switch finger {
        case .index:
            place = kept(place + by)
            actions.append(.drag(place))
            drags.append((t, place))
            drags.removeAll { t - $0.t > 0.3 }
        case .middle:
            // Even throughout, unlike the pointer, so the page follows the hand.
            let step = by / Self.gain(speed) / fit.speed * Self.page
            momentum = momentum * 0.6 + step / dt * 0.4
            if step != .zero { actions.append(.scroll(step)) }
        }
        return actions
    }

    private func kept(_ p: Point) -> Point { Point(max(area.x, min(area.x + area.width - 1, p.x)), max(area.y, min(area.y + area.height - 1, p.y))) }

    /// How far this frame's movement takes the pointer.
    private mutating func travel(_ hand: Hand, _ size: Double, _ t: Double, _ dt: Double, isClosing: Bool) -> Point {
        let now = filter.update(hand.anchor / size, at: t)
        defer { last = now }
        guard let last else { return .zero }
        speed += (apart(now, last) / dt - speed) * 0.5
        isChoosing = speed < 0.9
        // Closing fingers tug at the knuckles, which should not move what is about to be clicked.
        guard !isClosing else {
            rest = now
            return .zero
        }
        // A hand is never quite still, so a tiny circle around where it rests moves nothing.
        let pull = now - rest, far = apart(now, rest)
        let play = 0.018 * max(0, 1 - speed / 1.5)
        guard far > play else { return .zero }
        let step = pull * ((far - play) / far)
        rest += step
        return step * Self.gain(speed) * fit.speed
    }

    /// Starts measuring from here, without moving anything.
    private mutating func settle(on hand: Hand, _ size: Double, _ t: Double) {
        filter.reset()
        last = filter.update(hand.anchor / size, at: t)
        rest = last!
        speed = 0
        trail = []
    }

    private mutating func close(_ finger: Finger, _ hand: Hand, _ size: Double, _ t: Double) -> [Action] {
        held = finger
        start = hand.anchor / size
        moved = false
        opening = 0
        drags = []
        momentum = .zero
        // Click where the hand pointed before the fingers began to close.
        if let steady = trail.last(where: { $0.gap > 0.55 && t - $0.t < 0.3 }), apart(steady.place, place) < 60 { place = steady.place }
        guard finger == .index else { return [.move(place)] }
        let again = t - lastClick.t < Self.doubleClick && apart(place, lastClick.place) < 40
        if again { place = lastClick.place }
        clicks = again ? min(clicks + 1, 3) : 1
        lastClick = (t, place)
        return [.move(place), .press(place, clicks: clicks)]
    }

    private mutating func open(_ t: Double) -> [Action] {
        defer { held = nil }
        opening = 0
        switch held {
        case .index:
            // Let go where the hand was before the fingers began to open.
            if moved, let before = drags.last(where: { t - $0.t > 0.09 }) { place = before.place }
            return [.release(place, clicks: clicks)]
        case .middle where !moved: return [.secondaryClick(place)]
        default:
            if apart(momentum, .zero) < 250 { momentum = .zero }
            return []
        }
    }

    private mutating func leave() -> [Action] {
        let wasActive = isActive
        let holding = held == .index
        isActive = false
        held = nil
        arrived = nil
        closeness = 0
        sizes = []
        trail = []
        guard wasActive else { return [] }
        return (holding ? [.release(place, clicks: clicks)] : []) + [.vanish]
    }

    /// Stops everything at once, for instance when the trackpad is touched.
    public mutating func cancel() -> [Action] {
        momentum = .zero
        return leave()
    }

    // The page keeps moving after it is let go, and slows down.
    private mutating func coast(_ t: Double) -> [Action] {
        guard held == nil, momentum != .zero, t > lastTick else { return [] }
        let dt = min(t - lastTick, 0.1)
        let step = momentum * dt
        momentum *= exp(-dt / Self.glide)
        if apart(momentum, .zero) < 40 { momentum = .zero }
        return [.scroll(step)]
    }
}
