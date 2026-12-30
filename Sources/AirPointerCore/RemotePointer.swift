import Foundation
import RemoteLink

/// Turns what the watch says into the same actions the camera leads to, with the same
/// steering, so snapping and scrolling work alike.
///
/// A wrist moves all day, so turning it never takes the pointer. A tap does, and that first
/// tap does not click.
public struct RemotePointer: Sendable {
    public var place: Point
    public var isCoasting = false
    public private(set) var touch = Gestures.Touch.none
    public private(set) var isActive = false
    public var isChoosing: Bool { steering.speed < 0.9 }

    static let silence = 1.5 // seconds without a word before the watch counts as gone
    static let press = 0.15 // seconds before a finger is felt, in which it already pushes the watch
    static let pinches = 0.6 // seconds a double tap takes to be noticed; a guess until tried on a wrist
    static let slack = 0.25 // hand sizes the watch may turn under a finger before it is a drag
    static let doubleClick = 0.5

    private var steering: Steering
    private var sum = Point.zero // how far the watch has pointed so far
    private var trail: [(t: Double, place: Point)] = []
    private var heard = 0.0
    private var start = Point.zero
    private var stopped = false
    private var clicks = 0
    private var lastClick = (t: -10.0, place: Point.zero)

    public init(fit: Fit = Fit(), area: Box = Box(x: 0, y: 0, width: 1512, height: 982), place: Point? = nil) {
        // The watch has a reach of its own, so only the speed carries over.
        steering = Steering(fit: Fit(speed: fit.speed), area: area)
        self.place = place ?? area.middle
    }

    public mutating func receive(_ message: Message, at t: Double) -> [Action] {
        heard = t
        if message == .leave { return cancel() }
        var actions: [Action] = []
        if !isActive {
            switch message {
            case .wake, .down, .tap, .doubleTap, .scroll: break
            default: return []
            }
            isActive = true
            trail = [(t, place)]
            steering.settle(sum, at: t)
            actions = [.appear, .move(place)]
            guard case .scroll = message else { return actions }
        }
        defer {
            trail.append((t, place))
            trail.removeAll { t - $0.t > 1 }
        }
        switch message {
        case .move(let by):
            sum += by
            switch touch {
            case .touching:
                guard apart(sum, start) > Self.slack else { break }
                touch = .dragging
                steering.settle(sum, at: t)
                actions += [.press(place)]
            case .dragging:
                place = steering.move(sum, from: place, at: t)
                actions += [.drag(place)]
            default:
                place = steering.move(sum, from: place, at: t)
                actions += [.move(place)]
            }
        case .down:
            guard touch == .none else { break }
            (touch, start, stopped) = (.touching, sum, isCoasting)
            place = before(Self.press, t)
            actions += stopped ? [.stopPage] : [.move(place)]
        case .up:
            let was = touch
            touch = .none
            steering.settle(sum, at: t)
            if was == .dragging { actions += [.release(place)] } else if was == .touching, !stopped { actions += click(t) }
        case .tap: actions += isCoasting ? [.stopPage] : click(t)
        case .doubleTap:
            place = before(Self.pinches, t)
            steering.settle(sum, at: t)
            actions += isCoasting ? [.stopPage] : click(t)
        case .scroll(let by): if touch == .none { actions += [.scroll(Point(0, by))] }
        case .wake, .still, .leave: break
        }
        return actions
    }

    /// Call now and then. Lets go if the watch fell asleep or went out of range.
    public mutating func check(at t: Double) -> [Action] { isActive && t - heard > Self.silence ? cancel() : [] }

    public mutating func cancel() -> [Action] {
        defer { (isActive, touch, trail) = (false, .none, []) }
        return isActive ? (touch == .dragging ? [.release(place)] : []) + [.vanish] : []
    }

    private func before(_ seconds: Double, _ t: Double) -> Point { trail.last { t - $0.t >= seconds }?.place ?? trail.first?.place ?? place }

    private mutating func click(_ t: Double) -> [Action] {
        let again = t - lastClick.t < Self.doubleClick && apart(place, lastClick.place) < 45
        if again { place = lastClick.place }
        clicks = again ? min(clicks + 1, 3) : 1
        lastClick = (t, place)
        return [.click(place, clicks: clicks)]
    }
}
