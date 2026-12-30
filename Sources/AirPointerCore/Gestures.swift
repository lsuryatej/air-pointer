import Foundation

/// The part of the camera picture that reaches the whole screen, and how this
/// person pinches. Setup learns both.
public struct Fit: Codable, Equatable, Sendable {
    public var left = 0.28, right = 0.72
    public var top = 0.12, bottom = 0.36
    /// Thumb to fingertip, in hand sizes, when pinched.
    public var pinch = 0.22

    public init() {}

    /// Circles come out wide and flat. Stretched over a whole screen, a flat area makes
    /// every small shake a big jump up or down, so it is made at least this tall.
    public mutating func ease() {
        let short = (right - left) / 2.4 - (bottom - top)
        guard short > 0 else { return }
        (top, bottom) = (top - short / 2, bottom + short / 2)
    }

    /// Where a hand points, from 0 to 1 across the screen and beyond that outside it.
    func wide(_ p: Point) -> Point { Point((p.x - left) / (right - left), (p.y - top) / (bottom - top)) }
    public func unit(_ p: Point) -> Point { wide(p).clamped(lowerBound: .zero, upperBound: .one) }

    /// How close counts as pinched. Someone with a very tight pinch does not always
    /// make it, and the camera sees the middle finger less well than the first.
    func pinch(_ finger: Gestures.Finger) -> Double { finger == .index ? max(pinch, 0.2) : max(pinch, 0.2) * 1.3 }
}

/// What the hand asks the Mac to do. Places run from 0 to 1 across the screen.
public enum Action: Equatable, Sendable {
    case appear
    case move(Point)
    case press(Point, clicks: Int)
    case drag(Point)
    case release(Point, clicks: Int)
    case secondaryClick(Point)
    /// In screen widths.
    case scroll(Point)
    case vanish
}

/// Four gestures: move an open hand to point; pinch to click; pinch and move to
/// drag; pinch with the middle finger and move to scroll, or tap it to
/// secondary click.
public struct Gestures: Sendable {
    public enum Finger: Sendable { case index, middle }

    public var fit: Fit
    /// 0 when open, 1 when pinched. For drawing.
    public private(set) var closeness = 0.0
    public private(set) var held: Finger?
    public private(set) var isActive = false

    static let settle = 0.25 // seconds an open hand must be seen before it steers
    static let grace = 0.3 // seconds the hand may vanish without letting go
    static let slack = 0.22 // hand sizes a pinched hand may wander before it drags
    static let smallest = 0.045 // frame widths; smaller hands belong to someone further away
    static let doubleClick = 0.5
    static let glide = 0.32 // seconds for a flicked page to lose most of its speed

    private struct Moment { var t: Double, place: Point, wide: Point, gap: Double }
    private var filter = OneEuro(steadiness: 1.1, eagerness: 7)
    private var sizes: [(t: Double, size: Double)] = []
    private var trail: [Moment] = []
    private var arrived: Double?
    private var seen = 0.0
    private var start = Point.zero // where the hand was when it pinched
    private var offset = Point.zero // keeps the pointer from jumping when a drag begins
    private var place = Point.zero
    private var moved = false
    private var clicks = 0
    private var lastClick = (t: -10.0, place: Point.zero)
    private var momentum = Point.zero
    private var lastTick = 0.0
    private var opening = 0
    private var drags: [(t: Double, place: Point)] = []

    public init(fit: Fit = Fit()) { self.fit = fit }

    public mutating func update(_ hand: Hand?, at t: Double) -> [Action] {
        defer { lastTick = t }
        var actions = coast(t)
        guard let hand, hand.size > Self.smallest else {
            if isActive || arrived != nil, t - seen > Self.grace { actions += leave() }
            return actions
        }
        seen = t
        sizes.append((t, hand.size))
        sizes.removeAll { t - $0.t > 3 }
        // A hand that tips forward seems to shrink, so measure by how it usually looks.
        let size = sizes.map(\.size).sorted()[Int(Double(sizes.count) * 0.85)]
        let index = apart(hand.points[4], hand.points[8]) / size
        let middle = apart(hand.points[4], hand.points[12]) / size
        let gap = min(index, middle)
        let steady = filter.update(hand.anchor, at: t)
        let wasUnit = fit.unit(steady)
        let nearest = index <= middle ? Finger.index : .middle

        if !isActive {
            // Hands on the keyboard and passing hands are not asking for the pointer.
            guard hand.openFingers >= 3, gap > fit.pinch(nearest) * 1.6 else {
                arrived = nil
                return actions
            }
            guard let since = arrived else {
                arrived = t
                return actions
            }
            guard t - since >= Self.settle else { return actions }
            isActive = true
            place = wasUnit
            trail = []
            return actions + [.appear, .move(place)]
        }

        trail.append(Moment(t: t, place: wasUnit, wide: fit.wide(steady), gap: gap))
        trail.removeAll { t - $0.t > 0.5 }
        let on = fit.pinch(held ?? nearest), off = on * 1.7
        closeness = max(0, min(1, (off * 1.6 - gap) / (off * 1.6 - on)))

        guard let finger = held else {
            if gap < on, !hand.isCurled(pinching: nearest) {
                actions += close(nearest, hand, t)
            } else {
                place = wasUnit
                actions.append(.move(place))
            }
            return actions
        }

        // Fast moves can look open for a single frame, so wait for a second one.
        opening = (finger == .index ? index : middle) > off ? opening + 1 : 0
        if opening >= 2 { return actions + open(t) }

        let before = moved
        if !moved { moved = apart(hand.anchor, start) > Self.slack * size }
        guard moved else { return actions }
        switch finger {
        case .index:
            if !before { offset = place - wasUnit }
            place = (wasUnit + offset).clamped(lowerBound: .zero, upperBound: .one)
            // The pointer catches up with the hand, so it does not stay off to one side.
            offset *= 0.9
            actions.append(.drag(place))
            drags.append((t, place))
            drags.removeAll { t - $0.t > 0.3 }
        case .middle:
            guard before, trail.count > 1 else { break }
            let last = trail[trail.count - 2]
            // Not cut off at the edges, so a page scrolls wherever the hand is.
            let step = fit.wide(steady) - last.wide
            let speed = step / max(t - last.t, 0.001)
            momentum = momentum * 0.6 + speed * 0.4
            if step != .zero { actions.append(.scroll(step)) }
        }
        return actions
    }

    private mutating func close(_ finger: Finger, _ hand: Hand, _ t: Double) -> [Action] {
        held = finger
        start = hand.anchor
        moved = false
        opening = 0
        drags = []
        momentum = .zero
        // Click where the hand pointed before the fingers began to close.
        // Averaged over a few frames, which cancels most of the shake.
        let still = trail.filter { $0.gap > fit.pinch(finger) * 2.2 && t - $0.t < 0.3 }.suffix(4)
        if let last = still.last {
            let near = still.filter { apart($0.place, last.place) < 0.04 }
            place = near.map(\.place).reduce(.zero, +) / Double(near.count)
        } else if let earlier = trail.last(where: { t - $0.t > 0.12 }) { place = earlier.place }
        guard finger == .index else { return [.move(place)] }
        let again = t - lastClick.t < Self.doubleClick && apart(place, lastClick.place) < 0.05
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
            if moved, let before = drags.last(where: { t - $0.t > 0.1 }) { place = before.place }
            return [.release(place, clicks: clicks)]
        case .middle where !moved: return [.secondaryClick(place)]
        default:
            if (momentum * momentum).sum().squareRoot() < 0.25 { momentum = .zero }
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
        filter.reset()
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
        if (momentum * momentum).sum().squareRoot() < 0.03 { momentum = .zero }
        return [.scroll(step)]
    }
}
