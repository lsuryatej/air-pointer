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

    static let glide = 0.02 // seconds the page trails the hand, to even it out
    public static let slowing = 0.42 // seconds for a flicked page to lose most of its speed
    static let slowest = 25.0 // points a second at which it stops

    private enum State { case idle, following, coasting }
    private var state = State.idle
    private var isNew = false, isLetGo = false
    private var ahead = Point.zero // how far the hand is ahead of the page
    private var speed = Point.zero

    public init() {}

    public var isCoasting: Bool { state == .coasting || isLetGo }
    public var isIdle: Bool { state == .idle }

    public mutating func follow(_ by: Point) {
        if state != .following { (state, isNew, isLetGo, ahead, speed) = (.following, true, false, .zero, .zero) }
        ahead += by
    }

    /// speed: how fast the page was going, in points a second.
    public mutating func letGo(at speed: Point) {
        guard state == .following else { return }
        (self.speed, isLetGo) = (speed, true)
    }

    /// Stops the page where it is.
    public mutating func stop() -> [Step] {
        defer { (state, isNew, isLetGo, ahead, speed) = (.idle, false, false, .zero, .zero) }
        switch state {
        case .idle: return []
        case .following: return isNew ? [] : [Step(by: .zero, phase: .ended)]
        case .coasting: return [Step(by: .zero, phase: .coastEnded)]
        }
    }

    /// after: seconds since the last one.
    public mutating func tick(after dt: Double) -> [Step] {
        switch state {
        case .idle: return []
        case .following:
            let by = isLetGo ? ahead : ahead * (1 - exp(-dt / Self.glide))
            ahead -= by
            var steps: [Step] = []
            if isNew || by != .zero { steps.append(Step(by: by, phase: isNew ? .began : .moved)) }
            isNew = false
            guard isLetGo else { return steps }
            isLetGo = false
            steps.append(Step(by: .zero, phase: .ended))
            state = apart(speed, .zero) > 150 ? .coasting : .idle
            isNew = state == .coasting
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
