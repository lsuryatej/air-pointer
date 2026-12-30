import Foundation

/// Learns how one person pinches.
public struct Learner: Sendable {
    public private(set) var pinches: [Double] = []
    private var isClosed = false
    private var least = 1.0

    public init() {}

    /// Returns true each time a full pinch has been made.
    public mutating func pinch(_ hand: Hand) -> Bool {
        let gap = apart(hand.points[4], hand.points[8]) / hand.size
        if gap < 0.36 { isClosed = true }
        if isClosed { least = min(least, gap) }
        guard isClosed, gap > 0.55 else { return false }
        pinches.append(least)
        (isClosed, least) = (false, 1)
        return true
    }

    /// Looser than their own pinch, because the camera rarely sees the tightest moment.
    public var pinch: Double { max(Fit.tightest, min(0.36, (pinches.max() ?? 0) * 1.5)) }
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
        // Once they have met they stay there, and do not pass through each other.
        if let recent {
            for tip in [8, 12] where !isSeen(tip) || !isSeen(4) {
                guard apart(all[4], all[tip]) > apart(recent.points[4], recent.points[tip]) else { continue }
                let shift = steady.map { points[$0] - recent.points[$0] }.reduce(.zero, +) / Double(steady.count)
                for i in [4, tip] where !isSeen(i) && t - known[i] < Self.memory { (all[i], drift[i]) = (recent.points[i] + shift, .zero) }
            }
        }
        for i in 0..<21 where isSeen(i) { known[i] = t }
        last = Hand(points: all)
        return last
    }
}
