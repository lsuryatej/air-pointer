import Foundation

/// What two models made of the same picture. Each is wrong often enough in front of a body,
/// but seldom in the same way: where they agree, a fingertip is badly off 1 time in 100, and
/// where they clash, 2 times in 3.
public struct Sighting: Sendable {
    static let agree = 0.2, clash = 0.35 // hand sizes between them
    /// Apple's: every joint, and how sure it is of each. Empty when it found no hand.
    public var points: [Point], sure: [Double]
    /// Google's, of the same hand. Empty when it was not asked or saw none.
    public var closer: [Point]

    public init(points: [Point] = [], sure: [Double] = [], closer: [Point] = []) {
        (self.points, self.sure, self.closer) = (points, sure, closer)
    }

    /// One hand made of both, and how sure to be of each joint. expected: where the joints
    /// should be by now, if the hand was seen just before.
    func blended(expected: [Point]?) -> (points: [Point], sure: [Double]) {
        guard points.count == 21, sure.count == 21, let one = Hand(points: points) else {
            // Apple's lost it. The other one may carry on, but not begin.
            return expected == nil || closer.count != 21 ? ([], []) : (closer, [Double](repeating: 0.5, count: 21))
        }
        guard let two = Hand(points: closer) else { return (points, sure) }
        let size = max(one.size, two.size)
        var all = points, how = sure
        for i in 0..<21 {
            let gap = apart(points[i], closer[i]) / size
            guard let expected else {
                all[i] = (points[i] + closer[i]) / 2
                how[i] = gap < Self.agree ? max(sure[i], 0.6) : gap < Self.clash ? sure[i] : 0.1
                continue
            }
            // Lean towards the one that goes on from where the joint was. By degrees, because
            // changing over from one to the other would be a jump of its own.
            func trust(_ p: Point) -> Double { let d = apart(p, expected[i]) / size; return 1 / (d * d + 0.01) }
            let (a, b) = (trust(points[i]), trust(closer[i]))
            all[i] = (points[i] * a + closer[i] * b) / (a + b)
            let off = apart(all[i], expected[i]) / size
            how[i] = gap < Self.agree ? max(sure[i], 0.6) : off < 0.15 ? 0.5 : gap < Self.clash ? max(sure[i], 0.35) : 0.1
        }
        return (all, how)
    }

    /// How open the hand is according to whoever sees it most open, in hand sizes.
    var mostOpen: Double {
        func open(_ p: [Point]) -> Double { Hand(points: p).map { $0.gap / $0.size } ?? 0 }
        let isSure = sure.count == 21 && sure[4] > 0.3 && max(sure[8], sure[12]) > 0.3
        return max(isSure ? open(points) : 0, open(closer))
    }

    /// How far the two are apart over most of the hand, in hand sizes.
    var clash: Double {
        guard let one = Hand(points: points), let two = Hand(points: closer) else { return 0 }
        return (0..<21).map { apart(points[$0], closer[$0]) }.sorted()[15] / max(one.size, two.size)
    }
}
