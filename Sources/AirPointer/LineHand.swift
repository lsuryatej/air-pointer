import AirPointerCore
import SwiftUI

/// The tracked hand as thin lines, so it is plain exactly where the tips are and
/// which spot points. The crosshair is that spot. The line from thumb to finger
/// shortens to nothing as they meet.
struct LineHand: View {
    var hand: Hand
    /// The part of the camera frame to show.
    var frame = CGRect(x: 0, y: 0, width: 1, height: 0.75)
    var pinched: Gestures.Finger?
    /// Drawn as an outline: the part of the picture that reaches the whole screen.
    var area: Fit?
    var ink = Color.primary
    var dot = Color.accentColor
    var weight = 1.5
    var isIcon = false // bolder and without the crosshair

    private static let bones = [[0, 1, 2, 3, 4], [0, 5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16], [0, 17, 18, 19, 20], [5, 9, 13, 17]]

    var body: some View {
        Canvas { g, size in
            let scale = min(size.width / frame.width, size.height / frame.height)
            func at(_ p: Point) -> CGPoint { CGPoint(x: (p.x - frame.minX) * scale, y: (p.y - frame.minY) * scale) }
            func disc(_ p: CGPoint, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }
            let points = hand.points.map(at)

            if let area {
                let a = at(Point(area.left, area.top)), b = at(Point(area.right, area.bottom))
                g.stroke(Path(roundedRect: CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y), cornerRadius: 6), with: .color(ink.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }

            var lines = Path()
            for bone in Self.bones { lines.addLines(bone.map { points[$0] }) }
            g.stroke(lines, with: .color(ink.opacity(isIcon ? 0.95 : 0.55)), style: StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round))

            let finger = pinched ?? (apart(hand.points[4], hand.points[8]) <= apart(hand.points[4], hand.points[12]) ? .index : .middle)
            let thumb = points[4], tip = points[finger == .index ? 8 : 12]
            if pinched == nil {
                var gap = Path()
                gap.addLines([thumb, tip])
                g.stroke(gap, with: .color(dot), style: StrokeStyle(lineWidth: weight, lineCap: .round))
                for p in [thumb, points[8], points[12]] { g.fill(disc(p, weight * 2), with: .color(ink)) }
            } else {
                g.fill(disc(CGPoint(x: (thumb.x + tip.x) / 2, y: (thumb.y + tip.y) / 2), weight * (isIcon ? 1.9 : 3.4)), with: .color(dot))
            }

            guard !isIcon else { return }
            let c = at(hand.anchor), r = weight * 4
            var cross = Path()
            for (x, y) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
                cross.addLines([CGPoint(x: c.x + x * r * 0.55, y: c.y + y * r * 0.55), CGPoint(x: c.x + x * r * 1.7, y: c.y + y * r * 1.7)])
            }
            g.stroke(cross, with: .color(dot), style: StrokeStyle(lineWidth: weight, lineCap: .round))
            g.fill(disc(c, weight * 0.8), with: .color(dot))
        }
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
