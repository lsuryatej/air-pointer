import Foundation

/// A spring that settles without bouncing. Interrupted, it carries on from where it is and as
/// fast as it is going, so nothing ever jumps. response: about how many seconds it takes.
public struct Spring<V: SIMD>: Sendable where V.Scalar == Double, V: Sendable {
    public var value: V, speed: V = .zero
    public var response: Double

    public init(_ value: V, response: Double) { (self.value, self.response) = (value, response) }

    public mutating func jump(to value: V) { (self.value, speed) = (value, .zero) }

    /// moving: how fast the goal itself moves. Exact for any time step.
    public mutating func step(to goal: V, moving: V = .zero, after dt: Double) {
        let w = 2 * .pi / response, e = exp(-w * dt)
        let off = value - goal, going = speed - moving
        let c = going + off * w
        value = goal + moving * dt + (off + c * dt) * e
        speed = moving + (going - c * (w * dt)) * e
    }
}

/// Carries the pointer from one camera picture to the next. The camera gives 30 places a
/// second and the screen shows 120. Closing a share of the distance each time, as the first
/// versions did, speeds up and slows down 30 times a second. This is far smoother. How far it
/// looks ahead trades that for speed: at 0.8 it trails the recorded hand by 30 ms, at 0.5 by 43.
public struct Glide: Sendable {
    static let lead = 0.8 // of the way to where the hand would be by now
    static let fresh = 0.05 // seconds for which the last movement says where it is going
    private var spring = Spring(Point.zero, response: 0.15)
    private var goal = Point.zero, moving = Point.zero, since = -1.0

    public init(at place: Point = .zero) { jump(to: place) }
    public var place: Point { spring.value }

    public mutating func jump(to place: Point) {
        spring.jump(to: place)
        (goal, moving, since) = (place, .zero, -1)
    }

    /// leads: not when it snaps to something, which is a jump and not a direction.
    public mutating func aim(at new: Point, leads: Bool = true, time t: Double) {
        let dt = t - since
        moving = leads && since >= 0 && dt < 0.1 ? (new - goal) / max(dt, 0.02) : .zero
        (goal, since) = (new, t)
    }

    public mutating func step(to t: Double, after dt: Double) -> Point {
        let age = t - since
        let going = age < Self.fresh ? moving * Self.lead : .zero
        spring.step(to: goal + going * max(0, age), moving: going, after: min(dt, 0.1))
        // Close enough: a resting pointer rests.
        if going == .zero, apart(spring.value, goal) < 0.1, apart(spring.speed, .zero) < 2 { spring.jump(to: goal) }
        return spring.value
    }
}

/// The ring around the pointer. It is always exactly where the pointer is. Only its shape
/// takes a moment, and flows from a circle to the outline of a control and back.
public struct Halo: Sendable {
    public private(set) var box = Box(x: 0, y: 0, width: 30, height: 30)
    public private(set) var radius = 15.0
    private var shape = Spring(SIMD4<Double>(15, 15, 15, 0), response: 0.2) // half width, half height, corner, how far around a control
    private var around = Spring(SIMD4<Double>.zero, response: 0.2) // that control
    private var corner = 11.0

    public init() {}

    /// isCalm: for people who asked their Mac for less motion.
    public mutating func step(place: Point, target: Box?, closeness: Double, touch: Gestures.Touch, isSideways: Bool, after dt: Double, isCalm: Bool = false) {
        var goal: SIMD4<Double>
        switch touch {
        case .scrolling: goal = isSideways ? .init(19, 5.5, 5.5, 0) : .init(5.5, 19, 5.5, 0) // a pill that points the way the page goes
        case .holding, .dragging: goal = .init(11, 11, 11, 0)
        case .none, .touching:
            let r = 15 - 9 * closeness
            goal = .init(r, r, r, target == nil ? 0 : 1)
            if let target {
                let edge = 4 - 3 * closeness
                let b = SIMD4(target.x - edge, target.y - edge, target.width + 2 * edge, target.height + 2 * edge)
                corner = min(11, min(b.z, b.w) / 2)
                if shape.value.w < 0.05 || isCalm { around.jump(to: b) } else { around.step(to: b, after: dt) }
            }
        }
        if isCalm { shape.jump(to: goal) } else { shape.step(to: goal, after: dt) }
        let s = shape.value, m = max(0, min(1, s.w))
        let free = SIMD4(place.x - s.x, place.y - s.y, 2 * s.x, 2 * s.y)
        let now = free + (around.value - free) * m
        box = Box(x: now.x, y: now.y, width: now.z, height: now.w)
        radius = min(s.z + (corner - s.z) * m, min(now.z, now.w) / 2)
    }
}
