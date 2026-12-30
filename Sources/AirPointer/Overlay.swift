import AirPointerCore
import AppKit

/// A thin ring around the pointer, clear in the middle so it hides nothing. It
/// closes as the fingers do, and settles around whatever control the pointer has snapped to.
/// Scrolling turns it into a pill, and holding fills a second ring around it.
final class Overlay {
    private let panel: NSPanel
    private let halo = CALayer()
    private let wait = CAShapeLayer()
    private var screen = NSScreen.main ?? NSScreen.screens[0]

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        halo.borderWidth = 1.5
        halo.cornerCurve = .continuous
        halo.shadowOpacity = 0.35
        halo.shadowRadius = 3
        halo.shadowOffset = .zero
        halo.opacity = 0
        view.layer?.addSublayer(halo)
        wait.fillColor = nil
        wait.lineWidth = 3
        wait.lineCap = .round
        wait.shadowOpacity = 0.35
        wait.shadowRadius = 3
        wait.shadowOffset = .zero
        wait.opacity = 0
        view.layer?.addSublayer(wait)
    }

    func show(on screen: NSScreen) {
        self.screen = screen
        panel.setFrame(screen.frame, display: false)
        panel.orderFrontRegardless()
        halo.opacity = 0
    }

    func hide() { panel.orderOut(nil) }

    /// place and target use the top left of the main screen as their origin.
    func draw(place: CGPoint, target: Box?, closeness: Double, touch: Gestures.Touch, patience: Double, isSideways: Bool, isVisible: Bool) {
        let top = NSScreen.screens[0].frame.maxY
        func local(_ r: CGRect) -> CGRect {
            CGRect(x: r.minX - screen.frame.minX, y: top - r.maxY - screen.frame.minY, width: r.width, height: r.height)
        }
        func around(_ w: Double, _ h: Double) -> CGRect { CGRect(x: place.x - w, y: place.y - h, width: w * 2, height: h * 2) }
        let isHeld = touch == .holding || touch == .dragging
        var frame: CGRect, radius: Double
        switch touch {
        case .scrolling: // a pill that points the way the page goes
            (frame, radius) = (isSideways ? around(19, 5.5) : around(5.5, 19), 5.5)
        case .holding, .dragging: (frame, radius) = (around(11, 11), 11)
        case .none, .touching:
            if let target {
                let edge = 4 - 3 * closeness
                frame = CGRect(x: target.x, y: target.y, width: target.width, height: target.height).insetBy(dx: -edge, dy: -edge)
                radius = min(11, min(frame.width, frame.height) / 2)
            } else {
                let r = 15 - 9 * closeness
                (frame, radius) = (around(r, r), r)
            }
        }
        let accent = NSColor.controlAccentColor
        CATransaction.begin()
        CATransaction.setAnimationDuration(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.14)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        halo.frame = local(frame)
        halo.cornerRadius = radius
        halo.borderColor = accent.withAlphaComponent(0.95).cgColor
        halo.backgroundColor = accent.withAlphaComponent(isHeld ? 0.55 : touch == .none ? 0 : 0.3).cgColor
        halo.opacity = isVisible ? 1 : 0
        CATransaction.commit()

        // Holding still fills a ring. Once it is full, the thing under it is picked up.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let middle = local(around(0, 0)).origin
        wait.path = CGPath(ellipseIn: CGRect(x: -19, y: -19, width: 38, height: 38), transform: nil)
        wait.setAffineTransform(CGAffineTransform(rotationAngle: .pi / 2).scaledBy(x: 1, y: -1))
        wait.position = middle
        wait.strokeColor = accent.cgColor
        wait.strokeEnd = patience
        wait.opacity = touch == .touching && patience > 0 && isVisible ? 1 : 0
        CATransaction.commit()
    }
}

/// A short message under the menu bar that says what to do next.
final class Notice {
    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private let icon = NSImageView()
    private var hideAt: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let glass = NSVisualEffectView()
        glass.material = .hudWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 20
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        label.font = .systemFont(ofSize: 15, weight: .medium)
        icon.symbolConfiguration = .init(pointSize: 16, weight: .medium)
        icon.contentTintColor = .labelColor
        let row = NSStackView(views: [icon, label])
        row.spacing = 9
        row.translatesAutoresizingMaskIntoConstraints = false
        glass.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: 18),
            row.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -20),
            row.centerYAnchor.constraint(equalTo: glass.centerYAnchor),
            glass.heightAnchor.constraint(equalToConstant: 40),
        ])
        panel.contentView = glass
    }

    func say(_ text: String, symbol: String, for seconds: Double? = 3) {
        hideAt?.cancel()
        label.stringValue = text
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        let size = panel.contentView!.fittingSize
        let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        panel.setFrame(CGRect(x: area.midX - size.width / 2, y: area.maxY - size.height - 14, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text])
        guard let seconds else { return }
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideAt = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func hide() {
        hideAt?.cancel()
        panel.orderOut(nil)
    }
}
