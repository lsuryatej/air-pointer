import AirPointerCore
import SwiftUI

/// The tracked hand drawn as folded paper, lit from the left.
struct PaperHand: View {
    var hand: Hand
    /// The part of the camera frame to show.
    var frame = CGRect(x: 0, y: 0, width: 1, height: 0.75)
    var isPinched = false
    var dot = Color.accentColor

    private static let fingers = [[17, 18, 19, 20], [13, 14, 15, 16], [9, 10, 11, 12], [5, 6, 7, 8], [1, 2, 3, 4]]

    var body: some View {
        Canvas { g, size in
            let scale = min(size.width / frame.width, size.height / frame.height)
            let points = hand.points.map { CGPoint(x: ($0.x - frame.minX) * scale, y: ($0.y - frame.minY) * scale) }
            let palm = hand.size * scale
            func face(_ color: Color, _ corners: [CGPoint]) {
                var path = Path()
                path.addLines(corners)
                path.closeSubpath()
                g.fill(path, with: .color(color))
                g.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: palm * 0.012, lineJoin: .round))
            }
            // The palm ends in a wrist with some width, not in a point.
            let along = CGPoint(x: points[9].x - points[0].x, y: points[9].y - points[0].y)
            let reach = max(hypot(along.x, along.y), 0.001)
            func wrist(_ side: Double) -> CGPoint {
                CGPoint(x: points[0].x - along.y / reach * palm * 0.24 * side, y: points[0].y + along.x / reach * palm * 0.24 * side)
            }
            let turned = (points[17].x - points[5].x) * along.y - (points[17].y - points[5].y) * along.x
            let thumb = wrist(turned <= 0 ? -1 : 1), little = wrist(turned <= 0 ? 1 : -1)
            face(Color(white: 0.84), [thumb, points[1], points[5]])
            face(Color(white: 0.99), [thumb, points[5], points[9], points[0]])
            face(Color(white: 0.89), [points[0], points[9], points[13]])
            face(Color(white: 0.79), [points[0], points[13], points[17], little])
            for finger in Self.fingers {
                // One strip per side, folded down the middle, so the joints have no gaps.
                let joints = finger.map { points[$0] }
                let sides = joints.indices.map { i -> CGPoint in
                    let a = joints[max(0, i - 1)], b = joints[min(joints.count - 1, i + 1)]
                    let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
                    let width = palm * [0.15, 0.135, 0.12, 0.055][i] / length
                    return CGPoint(x: (a.y - b.y) * width, y: (b.x - a.x) * width)
                }
                let light = sides[0].x <= 0 ? 1.0 : -1.0
                for (color, k) in [(Color(white: 0.79), -light), (Color(white: 0.99), light)] {
                    face(color, joints + zip(joints, sides).reversed().map { CGPoint(x: $0.x + $1.x * k, y: $0.y + $1.y * k) })
                }
            }
            if isPinched {
                let c = CGPoint(x: (points[4].x + points[8].x) / 2, y: (points[4].y + points[8].y) / 2)
                let r = palm * 0.13
                g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(dot))
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
    }
}

extension Hand {
    /// A made-up hand for pictures: open, or pinching with one finger.
    static func posed(at place: Point, size: Double, pinching finger: Gestures.Finger? = nil) -> Hand {
        var shape: [Point] = [
            .init(0, 0), .init(-0.28, -0.18), .init(-0.5, -0.42), .init(-0.68, -0.64), .init(-0.82, -0.85),
            .init(-0.26, -0.95), .init(-0.34, -1.35), .init(-0.38, -1.6), .init(-0.41, -1.82),
            .init(0, -1), .init(0, -1.45), .init(0, -1.74), .init(0, -1.98),
            .init(0.22, -0.93), .init(0.28, -1.33), .init(0.31, -1.6), .init(0.33, -1.82),
            .init(0.42, -0.8), .init(0.53, -1.08), .init(0.59, -1.28), .init(0.64, -1.47),
        ]
        switch finger {
        case .index:
            for (i, p) in [3: Point(-0.6, -0.72), 4: Point(-0.56, -1.03), 6: Point(-0.5, -1.29), 7: Point(-0.63, -1.2), 8: Point(-0.6, -1.03)] { shape[i] = p }
        case .middle:
            for (i, p) in [3: Point(-0.46, -0.74), 4: Point(-0.33, -1.06), 10: Point(-0.12, -1.38), 11: Point(-0.3, -1.28), 12: Point(-0.35, -1.1)] { shape[i] = p }
        case nil: break
        }
        return Hand(points: shape.map { $0 * size + place })!
    }
}
