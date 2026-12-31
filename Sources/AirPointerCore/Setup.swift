import Foundation

/// Learns how far a hand comfortably goes, wherever the elbow is.
public struct Reach: Sendable {
    private var places: [Point] = []
    private var size = 0.0

    public init() {}

    public mutating func see(_ hand: Hand) {
        size = size == 0 ? hand.size : size + (hand.size - size) * 0.05
        places.append(hand.anchor / max(size, 0.01))
    }

    private var span: Point {
        guard places.count > 10 else { return .zero }
        func range(_ v: [Double]) -> Double {
            let s = v.sorted()
            return s[Int(Double(s.count - 1) * 0.96)] - s[Int(Double(s.count - 1) * 0.04)]
        }
        return Point(range(places.map(\.x)), range(places.map(\.y)))
    }

    /// From 0 to 1: how much has been shown so far.
    public var share: Double {
        let s = span
        return min(1, Double(places.count) / 120, s.x / 1.3, s.y / 0.6)
    }

    /// Within what still points well. The edges are reached without stretching.
    public var reach: Point {
        let s = span * 0.92
        return Point(max(1.7, min(3.2, s.x)), max(1.0, min(2.1, s.y)))
    }
}

/// Keeps a hand whole while fingers hide each other. In a pinch the camera loses
/// the tips for a few frames, often just before they touch. They are taken to finish
/// the movement they were making, and then to move along with the rest.
public struct Follower: Sendable {
    static let steering = [5, 9, 13, 17]
    static let memory = 0.6 // seconds a hidden joint is believed to have stayed put
    private var last: Hand?
    private var drift = [Point](repeating: .zero, count: 21) // how each joint was moving, next to the knuckles
    private var known = [Double](repeating: -10, count: 21)

    public init() {}

    public mutating func follow(_ seen: Sighting, at t: Double) -> Hand? {
        let recent = last.flatMap { t - (known.max() ?? -10) < 0.5 ? $0 : nil }
        // Where the joints are by now, going by the knuckles of whichever model sees them.
        let expected = recent.flatMap { recent -> [Point]? in
            let base = seen.points.count == 21 ? seen.points : seen.closer
            guard base.count == 21 else { return nil }
            let shift = Self.steering.map { base[$0] - recent.points[$0] }.reduce(.zero, +) / 4
            return recent.points.indices.map { recent.points[$0] + shift + drift[$0] }
        }
        let (points, sure) = seen.blended(expected: expected)
        guard var hand = follow(points, sure: sure, at: t) else { return nil }
        (hand.mostOpen, hand.clash) = (seen.mostOpen, seen.clash)
        return hand
    }

    /// sure: how sure the camera is of each joint, from 0 to 1.
    public mutating func follow(_ points: [Point], sure: [Double], at t: Double) -> Hand? {
        guard points.count == 21, sure.count == 21 else { return nil }
        func isSeen(_ i: Int) -> Bool { sure[i] > 0.3 }
        // Nothing can be told without the knuckles.
        let steady = Self.steering.filter(isSeen)
        guard steady.count >= 3 else { return nil }
        let recent = last.flatMap { _ in t - (known.max() ?? -10) < 0.5 ? last : nil }
        // A hand coming into view has to be plain to see.
        if recent == nil, sure.count(where: { $0 > 0.3 }) < 17 { return nil }
        var all = points
        if let recent {
            let shift = steady.map { points[$0] - recent.points[$0] }.reduce(.zero, +) / Double(steady.count)
            for i in 0..<21 {
                if isSeen(i) {
                    drift[i] = points[i] - recent.points[i] - shift
                } else if t - known[i] < Self.memory || sure[i] < 0.05 {
                    all[i] = recent.points[i] + shift + drift[i]
                    drift[i] *= 0.55
                }
            }
        }
        // Once they have met they stay together, and do not pass through each other.
        if let recent {
            let shift = steady.map { points[$0] - recent.points[$0] }.reduce(.zero, +) / Double(steady.count)
            for tip in [8, 12] where !isSeen(tip) || !isSeen(4) {
                let gap = apart(recent.points[4], recent.points[tip])
                guard apart(all[4], all[tip]) > gap else { continue }
                for (i, other) in [(4, tip), (tip, 4)] where !isSeen(i) && t - known[i] < Self.memory {
                    // Hidden behind a partner that can be seen, it goes where that goes.
                    let isPinched = gap < 0.45 * recent.size && isSeen(other)
                    all[i] = isPinched ? all[other] + recent.points[i] - recent.points[other] : recent.points[i] + shift
                    drift[i] = .zero
                }
            }
        }
        for i in 0..<21 where isSeen(i) { known[i] = t }
        last = Hand(points: all)
        return last
    }
}
