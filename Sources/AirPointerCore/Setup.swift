import Foundation

/// Learns a comfortable reach and a natural pinch from a few seconds of movement.
public struct Learner: Sendable {
    public private(set) var places: [Point] = []
    public private(set) var pinches: [Double] = []
    private var gaps: [Double] = []
    private var isClosed = false
    private var least = 1.0

    public init() {}

    public mutating func reach(_ hand: Hand) { places.append(hand.anchor) }

    /// Returns true each time a full pinch has been made.
    public mutating func pinch(_ hand: Hand) -> Bool {
        let gap = apart(hand.points[4], hand.points[8]) / hand.size
        if gap < 0.32 { isClosed = true }
        if isClosed { least = min(least, gap) }
        guard isClosed, gap > 0.55 else { return false }
        pinches.append(least)
        (isClosed, least) = (false, 1)
        return true
    }

    /// How much of a useful reach has been covered so far, from 0 to 1.
    public var covered: Double {
        guard let box = extent else { return 0 }
        return min(1, min((box.right - box.left) / 0.24, (box.bottom - box.top) / 0.13))
    }

    private var extent: (left: Double, right: Double, top: Double, bottom: Double)? {
        guard places.count > 10 else { return nil }
        func ends(_ v: [Double]) -> (Double, Double) {
            let s = v.sorted()
            return (s[s.count / 25], s[s.count - 1 - s.count / 25])
        }
        let (l, r) = ends(places.map(\.x)), (t, b) = ends(places.map(\.y))
        return (l, r, t, b)
    }

    public var fit: Fit {
        var fit = Fit()
        if let e = extent, covered >= 1 { (fit.left, fit.right, fit.top, fit.bottom) = (e.left, e.right, e.top, e.bottom) }
        fit.ease()
        // A little looser than their own pinch, within what is still clearly a pinch.
        if let most = pinches.max() { fit.pinch = max(0.18, min(0.3, most * 1.35)) }
        return fit
    }
}
