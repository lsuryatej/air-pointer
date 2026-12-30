import AirPointerCore
import AppKit

/// Moves the real pointer and presses its buttons.
final class Mouse {
    /// Marks our own events, so they are not mistaken for the trackpad.
    static let mark: Int64 = 0x41_69_72

    private(set) var place = CGPoint.zero
    private(set) var isDown = false
    private var clicks = 1
    private let source = CGEventSource(stateID: .hidSystemState)

    // The mark can get lost on the way through macOS, so where and when count too.
    private var recent: [(t: Double, place: CGPoint)] = []
    private var scrolled = 0.0

    func isOwn(_ event: NSEvent) -> Bool {
        guard let e = event.cgEvent else { return false }
        if e.getIntegerValueField(.eventSourceUserData) == Self.mark { return true }
        let now = CACurrentMediaTime()
        switch event.type {
        case .keyDown: return false
        case .scrollWheel: return now - scrolled < 0.08
        default: return recent.contains { now - $0.t < 0.12 && hypot($0.place.x - e.location.x, $0.place.y - e.location.y) < 1.5 }
        }
    }

    private var strays = 0
    /// Whether the pointer is somewhere we did not put it. Events do not reach us
    /// while a menu is open, so this is also how the trackpad is noticed there.
    func wasTaken() -> Bool {
        guard let here = CGEvent(source: nil)?.location else { return false }
        let now = CACurrentMediaTime()
        let ours = recent.filter { now - $0.t < 0.12 }.map(\.place) + [place]
        strays = ours.contains { hypot($0.x - here.x, $0.y - here.y) < 2.5 } ? 0 : strays + 1
        return strays >= 3
    }

    func adopt() { place = CGEvent(source: nil)?.location ?? .zero }

    func move(to p: CGPoint) {
        guard p != place else { return }
        place = p
        post(isDown ? .leftMouseDragged : .mouseMoved)
    }

    func press(clicks: Int) {
        self.clicks = clicks
        isDown = true
        post(.leftMouseDown)
    }

    func release() {
        guard isDown else { return }
        isDown = false
        post(.leftMouseUp)
    }

    func secondaryClick() {
        clicks = 1
        post(.rightMouseDown, .right)
        post(.rightMouseUp, .right)
    }

    private var owed = CGPoint.zero
    func scroll(_ step: Scroller.Step) {
        // Scrolling goes in whole points, so keep what is left over for next time.
        if step.phase == .began { owed = .zero }
        owed.x += step.by.x
        owed.y += step.by.y
        let whole = CGPoint(x: owed.x.rounded(.towardZero), y: owed.y.rounded(.towardZero))
        guard whole != .zero || (step.phase != .moved && step.phase != .coasted) else { return }
        owed.x -= whole.x
        owed.y -= whole.y
        Self.scrollEvent(whole, step.phase, source)?.post(tap: .cghidEventTap)
        scrolled = CACurrentMediaTime()
    }

    /// Says where in a swipe it is, as a trackpad does, so pages bounce and stop the same way.
    static func scrollEvent(_ by: CGPoint, _ phase: Scroller.Phase, _ source: CGEventSource?) -> CGEvent? {
        let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: Int32(by.y), wheel2: Int32(by.x), wheel3: 0)
        e?.setIntegerValueField(.eventSourceUserData, value: mark)
        let (swipe, coast): (Int64, Int64) = switch phase {
        case .began: (1, 0)
        case .moved: (2, 0)
        case .ended: (4, 0)
        case .coastBegan: (0, 1)
        case .coasted: (0, 2)
        case .coastEnded: (0, 3)
        }
        e?.setIntegerValueField(.scrollWheelEventScrollPhase, value: swipe)
        e?.setIntegerValueField(.scrollWheelEventMomentumPhase, value: coast)
        return e
    }

    private func post(_ type: CGEventType, _ button: CGMouseButton = .left) {
        let now = CACurrentMediaTime()
        recent.removeAll { now - $0.t > 0.12 }
        recent.append((now, place))
        let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: place, mouseButton: button)
        e?.setIntegerValueField(.eventSourceUserData, value: Self.mark)
        if type != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: Int64(clicks)) }
        e?.post(tap: .cghidEventTap)
    }
}
