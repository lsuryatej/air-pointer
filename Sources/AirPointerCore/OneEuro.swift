import Foundation

/// Steady when the hand is still, quick when it moves (Casiez et al., 2012).
public struct OneEuro: Sendable {
    public var steadiness: Double // lower holds stiller
    public var eagerness: Double // higher follows fast moves more closely
    private var value: Point?
    private var speed = Point.zero
    private var time = 0.0

    public init(steadiness: Double, eagerness: Double) {
        self.steadiness = steadiness
        self.eagerness = eagerness
    }

    public mutating func reset() { value = nil }

    public mutating func update(_ new: Point, at t: Double) -> Point {
        guard let old = value, t > time else {
            value = new
            speed = .zero
            time = t
            return new
        }
        let dt = t - time
        func share(_ cutoff: Double) -> Double { 1 / (1 + 1 / (2 * .pi * cutoff * dt)) }
        speed += ((new - old) / dt - speed) * share(3)
        let next = old + (new - old) * share(steadiness + eagerness * (speed * speed).sum().squareRoot())
        value = next
        time = t
        return next
    }
}
