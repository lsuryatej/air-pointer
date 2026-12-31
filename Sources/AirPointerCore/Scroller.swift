import Foundation

/// Moves the page once for every picture the screen shows. The camera only gives 30 places
/// a second, which would judder. Let go while moving, and the page keeps going and slows
/// down as it does on a phone.
public struct Scroller: Sendable {
    public enum Phase: Equatable, Sendable { case began, moved, ended, coastBegan, coasted, coastEnded }
    public struct Step: Equatable, Sendable {
        public var by: Point
        public var phase: Phase
    }

    /// Seconds for a flicked page to lose most of its speed. An iPhone's takes 0.5. With a hand in
    /// the air that felt too long, since it is not as quick to stop the page as a finger on glass.
    public static let slowing = 0.3
    static let slowest = 25.0 // points a second at which it stops

    private enum State { case idle, following, coasting }
    private var state = State.idle
    private var isNew = false, isLetGo = false
    private var hand = Point.zero, page = Point.zero // how far each has come
    private var glide = Glide()
    private var clock = 0.0
    private var speed = Point.zero

    public init() {}

    public var isCoasting: Bool { state == .coasting || isLetGo }
    public var isIdle: Bool { state == .idle }

    public mutating func follow(_ by: Point) {
        if state != .following {
            (state, isNew, isLetGo, hand, page, speed) = (.following, true, false, .zero, .zero, .zero)
            glide.jump(to: .zero)
        }
        hand += by
        glide.aim(at: hand, time: clock)
    }

    /// speed: how fast the page was going, in points a second.
    public mutating func letGo(at speed: Point) {
        guard state == .following else { return }
        (self.speed, isLetGo) = (speed, true)
    }

    /// Stops the page where it is.
    public mutating func stop() -> [Step] {
        defer { (state, isNew, isLetGo, speed) = (.idle, false, false, .zero) }
        switch state {
        case .idle: return []
        case .following: return isNew ? [] : [Step(by: .zero, phase: .ended)]
        case .coasting: return [Step(by: .zero, phase: .coastEnded)]
        }
    }

    /// after: seconds since the last one.
    public mutating func tick(after dt: Double) -> [Step] {
        clock += dt
        switch state {
        case .idle: return []
        case .following:
            let coasts = isLetGo && apart(speed, .zero) > 150
            let to = isLetGo && !coasts ? hand : glide.step(to: clock, after: dt)
            let by = to - page
            page = to
            var steps: [Step] = []
            if isNew || by != .zero { steps.append(Step(by: by, phase: isNew ? .began : .moved)) }
            isNew = false
            guard isLetGo else { return steps }
            isLetGo = false
            steps.append(Step(by: .zero, phase: .ended))
            state = coasts ? .coasting : .idle
            // What the page still trails the hand by goes into the glide, not into a jump.
            speed += (hand - page) / Self.slowing
            isNew = coasts
            return steps
        case .coasting:
            let left = exp(-dt / Self.slowing)
            let by = speed * Self.slowing * (1 - left) // as if it slowed evenly in between
            speed *= left
            defer { isNew = false }
            if apart(speed, .zero) < Self.slowest {
                state = .idle
                return (isNew ? [] : [Step(by: by, phase: .coasted)]) + [Step(by: .zero, phase: .coastEnded)]
            }
            return [Step(by: by, phase: isNew ? .coastBegan : .coasted)]
        }
    }
}
