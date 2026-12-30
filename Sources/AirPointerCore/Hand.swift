import Foundation

public typealias Point = SIMD2<Double>

public func apart(_ a: Point, _ b: Point) -> Double {
    let d = a - b
    return (d * d).sum().squareRoot()
}

/// One hand in one camera frame. Points are in the usual order of 21: wrist,
/// then thumb, index, middle, ring and little finger from the palm outwards.
/// The frame is 1 wide, x runs as in a mirror and y runs down.
public struct Hand: Sendable {
    public var points: [Point]

    public init?(points: [Point]) {
        guard points.count == 21 else { return nil }
        self.points = points
    }

    /// The knuckles. They hardly move when the fingers pinch, so they steer.
    public var anchor: Point { (points[5] + points[9] + points[13] + points[17]) / 4 }

    /// How big the hand looks, from whichever way of measuring is less foreshortened.
    public var size: Double {
        max(apart(points[0], points[9]), 1.4 * apart(points[5], points[17]))
    }

    /// The least this many fingers, not counting the thumb, that point away from the wrist.
    public var openFingers: Int {
        [(6, 8), (10, 12), (14, 16), (18, 20)].filter { joint, tip in
            apart(points[tip], points[0]) > apart(points[joint], points[0]) * 1.05
        }.count
    }
}
