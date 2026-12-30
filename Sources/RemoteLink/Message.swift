import Foundation

/// What the watch asks for. Distances are in hand sizes, as for the camera.
public enum Message: Equatable, Sendable {
    case move(SIMD2<Double>)
    /// Take the pointer, without clicking.
    case wake
    /// A finger rests on the watch, and lifts off again.
    case down, up
    case tap
    /// The system's double tap, which it only reports once both pinches are over.
    case doubleTap
    /// In points.
    case scroll(Double)
    case still // nothing to say, but still here
    case leave

    static let grain = 1.0 / 2000 // the smallest movement sent, in hand sizes

    var bytes: Data {
        func whole(_ v: Double) -> [UInt8] {
            let n = UInt16(bitPattern: Int16(max(-32767, min(32767, v.rounded()))))
            return [UInt8(n & 0xFF), UInt8(n >> 8)]
        }
        return switch self {
        case .move(let by): Data([1] + whole(by.x / Self.grain) + whole(by.y / Self.grain))
        case .down: Data([2])
        case .up: Data([3])
        case .tap: Data([4])
        case .doubleTap: Data([5])
        case .scroll(let by): Data([6] + whole(by))
        case .still: Data([7])
        case .leave: Data([8])
        case .wake: Data([9])
        }
    }

    init?(bytes: Data) {
        let b = [UInt8](bytes)
        func whole(_ i: Int) -> Double { Double(Int16(bitPattern: UInt16(b[i]) | UInt16(b[i + 1]) << 8)) }
        switch (b.first, b.count) {
        case (1, 5): self = .move(SIMD2(whole(1), whole(3)) * Self.grain)
        case (2, 1): self = .down
        case (3, 1): self = .up
        case (4, 1): self = .tap
        case (5, 1): self = .doubleTap
        case (6, 3): self = .scroll(whole(1))
        case (7, 1): self = .still
        case (8, 1): self = .leave
        case (9, 1): self = .wake
        default: return nil
        }
    }
}
