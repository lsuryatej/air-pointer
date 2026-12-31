import Foundation

public struct Box: Equatable, Codable, Sendable {
    public var x, y, width, height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        (self.x, self.y, self.width, self.height) = (x, y, width, height)
    }

    public var middle: Point { Point(x + width / 2, y + height / 2) }
    public func nearest(_ p: Point) -> Point {
        Point(max(x, min(x + width, p.x)), max(y, min(y + height, p.y)))
    }
    /// The nearest place in it that a pointer can be.
    public func kept(_ p: Point) -> Point { Point(max(x, min(x + width - 1, p.x)), max(y, min(y + height - 1, p.y))) }
    public func distance(to p: Point) -> Double { apart(nearest(p), p) }
}

/// Something that can be clicked. free: also takes positions inside it, such as
/// a text field, so the pointer must be able to roam there.
public struct Target: Equatable, Sendable {
    public var box: Box
    public var free: Bool
    public init(box: Box, free: Bool = false) { (self.box, self.free) = (box, free) }
}

/// Pulls the pointer onto the control it is nearly on, so nobody needs a steady hand.
public struct Magnet: Sendable {
    public var reach = 16.0 // points around a control from which it catches the pointer
    /// Hand sizes a second. Slower than the first it catches, and once caught it holds up to the
    /// second. With one limit for both, the recorded hand jumped on and off things.
    static let catches = 0.9, holds = 1.3
    static let hold = 1.6 // it lets go this much further out than it catches
    static let largest = 420.0 // bigger things need no help
    static let give = 0.22 // how much the pointer still moves inside a control it holds
    public private(set) var caught: Target?

    public init() {}

    public mutating func reset() { caught = nil }

    /// speed: of the hand, in hand sizes a second. On the way past, nothing should catch.
    public mutating func pull(_ p: Point, to targets: [Target], speed: Double = 0) -> Point {
        guard speed < (caught == nil ? Self.catches : Self.holds) else {
            caught = nil
            return p
        }
        let near = targets.filter { max($0.box.width, $0.box.height) <= Self.largest && $0.box.distance(to: p) <= reach }
        // Nearest edge first. Inside several at once, the smallest is the one on top.
        let best = near.min { a, b in
            let (da, db) = (a.box.distance(to: p), b.box.distance(to: p))
            return da == db ? a.box.width * a.box.height < b.box.width * b.box.height : da < db
        }
        if let old = caught, targets.contains(old) {
            let away = old.box.distance(to: p)
            // Moving between neighbours has to be meant, or the pointer flickers.
            let keeps = away <= reach * Self.hold && (best.map { $0.box.distance(to: p) + 7 > away } ?? true)
            let inner = best.map { away == 0 && $0.box.distance(to: p) == 0 && $0 != old && $0.box.width * $0.box.height < old.box.width * old.box.height } ?? false
            caught = keeps && !inner ? old : best
        } else {
            caught = best
        }
        guard let box = caught?.box else { return p }
        let inside = box.nearest(p)
        return caught!.free ? inside : box.middle + (inside - box.middle) * Self.give
    }
}
