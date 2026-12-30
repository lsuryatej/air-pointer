import AirPointerCore
import AppKit

/// Finds the buttons, links and fields on screen through macOS Accessibility,
/// so the pointer can snap to them. Reads only where they are and what kind
/// they are, never their text.
final class Controls {
    private static let pressable: Set<String> = [
        "AXButton", "AXPopUpButton", "AXCheckBox", "AXRadioButton", "AXMenuButton", "AXLink", "AXDisclosureTriangle",
        "AXMenuBarItem", "AXMenuItem", "AXDockItem", "AXColorWell", "AXIncrementor", "AXSwitch",
    ]
    private static let roomy: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSlider", "AXScrollBar"]
    private static let fields = ["AXRole", "AXPosition", "AXSize", "AXChildren", "AXSelected"] as CFArray

    private(set) var targets: [Target] = []
    private let queue = DispatchQueue(label: "air-pointer.controls", qos: .userInitiated)
    private var isLooking = false

    /// Looks again in the background and updates `targets` on the main thread.
    func refresh(in area: CGRect) {
        guard !isLooking else { return }
        isLooking = true
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
        queue.async {
            let deadline = CACurrentMediaTime() + 0.25
            var found: [Target] = []
            for pid in [dock, front].compactMap({ $0 }) {
                let app = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(app, 0.1)
                Self.collect(from: Self.roots(of: app, isDock: pid == dock), in: area, until: deadline, into: &found)
            }
            DispatchQueue.main.async {
                self.targets = found
                self.isLooking = false
            }
        }
    }

    func forget() { targets = [] }

    static func roots(of app: AXUIElement, isDock: Bool) -> [AXUIElement] {
        func one(_ name: String) -> AXUIElement? {
            var v: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, name as CFString, &v) == .success, let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
            return (v as! AXUIElement)
        }
        if isDock { return [app] }
        return ["AXMenuBar", "AXFocusedWindow"].compactMap(one)
    }

    static func collect(from roots: [AXUIElement], in area: CGRect, until deadline: Double, into found: inout [Target]) {
        var queue = roots
        var next = 0
        while next < queue.count, next < 3000, CACurrentMediaTime() < deadline {
            let element = queue[next]
            next += 1
            var raw: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, fields, [], &raw) == .success, let v = raw as? [AnyObject], v.count == 5 else { continue }
            let role = v[0] as? String ?? ""
            var origin = CGPoint.zero, size = CGSize.zero
            let hasFrame = CFGetTypeID(v[1]) == AXValueGetTypeID() && AXValueGetValue(v[1] as! AXValue, .cgPoint, &origin)
                && CFGetTypeID(v[2]) == AXValueGetTypeID() && AXValueGetValue(v[2] as! AXValue, .cgSize, &size)
            let frame = CGRect(origin: origin, size: size)
            // Whatever is scrolled or hidden out of view cannot be clicked.
            if hasFrame, !size.equalTo(.zero), !frame.intersects(area) { continue }
            if hasFrame, size.width >= 6, size.height >= 6, pressable.contains(role) || roomy.contains(role) {
                found.append(Target(box: Box(x: origin.x, y: origin.y, width: size.width, height: size.height), free: roomy.contains(role)))
            }
            // Menus that are not open still list their items, in places that mean nothing.
            if role == "AXMenuBarItem" || role == "AXMenuItem", v[4] as? Bool != true { continue }
            if let children = v[3] as? [AXUIElement] { queue += children }
        }
    }
}
