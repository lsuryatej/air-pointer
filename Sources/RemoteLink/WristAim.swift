import Foundation

/// Turns how the watch turns into movement of the pointer, as if the forearm were a stick
/// pointing at the screen. Rolling the arm does nothing.
public struct WristAim: Sendable {
    /// Hand sizes for one radian. Turning the forearm 35 degrees crosses the screen.
    public static let reach = 3.8
    /// 1 if the crown is on the side of the hand, as on a left wrist out of the box. Else -1.
    public var crownSide: Double

    public init(crownSide: Double = 1) { self.crownSide = crownSide }

    /// turning: radians a second around the watch's own axes. gravity: which way is down.
    /// Returns movement in hand sizes, right and down.
    public func move(turning w: SIMD3<Double>, gravity: SIMD3<Double>, over dt: Double) -> SIMD2<Double> {
        func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        }
        func unit(_ a: SIMD3<Double>) -> SIMD3<Double>? {
            let l = (a * a).sum().squareRoot()
            return l > 0.2 ? a / l : nil
        }
        let arm = SIMD3(crownSide, 0, 0)
        // Straight up or down there is no left or right.
        guard let down = unit(gravity), let right = unit(cross(arm, -down)) else { return .zero }
        let tip = cross(w, arm) // how the end of the stick moves
        let below = cross(arm, right)
        return SIMD2((tip * right).sum(), (tip * below).sum()) * dt * Self.reach
    }
}
