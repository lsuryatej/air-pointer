import Foundation

/// Repeatable chance, so a trial gives the same answer every time.
public struct Dice: Sendable {
    var seed: UInt64
    public init(seed: UInt64) { self.seed = seed }
    public mutating func roll() -> Double {
        seed &+= 0x9E37_79B9_7F4A_7C15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / 9007199254740992
    }
    public mutating func bell(_ spread: Double) -> Double { (-2 * log(1 - roll())).squareRoot() * cos(2 * .pi * roll()) * spread }
}
