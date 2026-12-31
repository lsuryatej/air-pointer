import AirPointerCore
import AppKit
import QuartzCore
import RemoteLink

/// Ties the camera, the gestures and the pointer together.
final class Controller: NSObject {
    enum State { case off, waiting, steering, resting }

    private(set) var state = State.off { didSet { if state != oldValue { onChange?() } } }
    var onChange: (() -> Void)?
    /// While set, frames go here and the Mac is left alone. Used by the setup and test windows.
    var listener: ((Hand?, Sighting, Double) -> Void)?

    private let camera = Camera()
    private let controls = Controls()
    private let mouse = Mouse()
    private let overlay = Overlay()
    private let notice = Notice()
    private let view = CameraView()
    private var gestures = Gestures()
    private var magnet = Magnet()
    private var scroller = Scroller()
    private var remote = RemotePointer()
    let watch = WatchReceiver()
    private(set) var isCameraOn = false
    private var glide = Glide()
    private var screen = NSScreen.main ?? NSScreen.screens[0]
    private var link: CADisplayLink?
    private var monitors: [Any] = []
    private var restUntil = 0.0
    /// While our own menu is open and the trackpad is in use, the hand stays out of it.
    var isMenuOpen = false {
        didSet {
            if isMenuOpen, restUntil > CACurrentMediaTime() { restUntil = .infinity }
            if !isMenuOpen { restUntil = min(restUntil, CACurrentMediaTime() + Self.rest) }
        }
    }
    private var lastHand = 0.0
    private var lastLook = 0.0
    private var crowned = 0.0 // when the watch last scrolled
    private var ticks = 0.0

    static let rest = 1.0 // seconds to keep quiet after the trackpad or keyboard is used
    static let patience = 60.0 // seconds without a hand before the camera goes off

    override init() {
        super.init()
        camera.onHand = { [weak self] in self?.look($0, $1, $2) }
        watch.onMessage = { [weak self] in self?.obey($0) }
        if Preferences.usesWatch { watch.start() }
        // The camera never stays on behind a locked or sleeping screen.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(away), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(away), name: .init("com.apple.screenIsLocked"), object: nil)
    }

    @objc private func away() {
        turnOff()
        perform(remote.cancel())
    }

    /// everyFrame: also while no hand is in view.
    func turnOn(everyFrame: Bool = false) throws {
        guard !isCameraOn else { return }
        perform(remote.cancel())
        try camera.start(everyFrame: everyFrame)
        isCameraOn = true
        gestures = Gestures(fit: Preferences.fit)
        lastHand = CACurrentMediaTime()
        state = .waiting
        guard listener == nil else { return }
        if Preferences.showsCamera { view.show(camera.session, on: screen) }
        notice.say("Hold up an open hand", symbol: "hand.raised", for: nil)
        watchForRealInput()
    }

    func turnOff(because reason: String? = nil) {
        guard isCameraOn else { return }
        perform(gestures.cancel())
        camera.stop()
        camera.record(to: nil)
        view.hide()
        isCameraOn = false
        stopWatchingForRealInput()
        state = .off
        if let reason { notice.say(reason, symbol: "video.slash") } else { notice.hide() }
    }

    func showCamera(_ on: Bool) {
        Preferences.showsCamera = on
        if on, isCameraOn, listener == nil { view.show(camera.session, on: screen) } else { view.hide() }
    }

    func record(to film: Film?) { camera.record(to: film) }

    func useWatch(_ on: Bool) {
        Preferences.usesWatch = on
        if on { return watch.start() }
        perform(remote.cancel())
        watch.stop()
    }

    /// Whichever comes first, hand or watch, steers until it is done.
    private func obey(_ message: Message) {
        let t = CACurrentMediaTime()
        guard listener == nil, t > restUntil, !gestures.isActive else { return }
        if !remote.isActive {
            guard Control.isAllowed else { return }
            let from = pointerNow()
            remote = RemotePointer(fit: Preferences.fit, area: from.area, place: from.place)
        }
        remote.isCoasting = scroller.isCoasting
        perform(remote.receive(message, at: t))
        if remote.isActive { watchForRealInput() }
        if case .scroll = message { crowned = t }
    }

    private func look(_ hand: Hand?, _ seen: Sighting, _ t: Double) {
        guard isCameraOn else { return }
        if let listener { return listener(hand, seen, t) }
        if hand != nil { lastHand = t }
        if Preferences.turnsOffAlone, t - lastHand > Self.patience { return turnOff(because: "Camera off. No hand for a minute.") }
        view.see(hand, isPinched: gestures.touch != .none, said: hand == nil ? "No hand in view" : t <= restUntil ? "Resting" : gestures.isActive ? nil : "Hold up an open hand")
        guard t > restUntil, !remote.isActive else { return }
        if state == .resting { state = .waiting }
        let steered = state == .steering
        if !gestures.isActive { startFromPointer() }
        gestures.isCoasting = scroller.isCoasting
        perform(gestures.update(hand, at: t))
        // Nothing else on screen says the camera is still on.
        if steered, state == .waiting { notice.say("Hold up an open hand", symbol: "hand.raised", for: 4) }
    }

    private func perform(_ actions: [Action]) {
        for action in actions {
            switch action {
            case .appear:
                notice.hide()
                overlay.show(on: screen)
                magnet.reset()
                state = .steering
                animate(true)
            case .move(let p):
                // Snapping is a jump, which says nothing about where the hand is going.
                glide.aim(at: snapped(p), leads: magnet.caught == nil, time: CACurrentMediaTime())
            case .click(let p, let clicks):
                go(to: snapped(p))
                mouse.press(clicks: clicks)
                // Some apps miss a button that comes straight back up.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [mouse] in mouse.release() }
                lastLook = 0 // a click usually changes what is on screen
            case .grab(let p):
                gestures.place = snapped(p) // drag from where it is seen to be
                glide.aim(at: gestures.place, leads: false, time: CACurrentMediaTime())
                magnet.reset()
            case .press(let p):
                go(to: p)
                mouse.press(clicks: 1)
            case .drag(let p):
                glide.aim(at: p, time: CACurrentMediaTime())
            case .release(let p):
                go(to: p)
                mouse.release()
                lastLook = 0
            case .secondaryClick(let p):
                go(to: snapped(p))
                mouse.secondaryClick()
                lastLook = 0
            case .scroll(let by): scroller.follow(by)
            case .endScroll(let speed): scroller.letGo(at: speed)
            case .stopPage: scroller.stop().forEach(mouse.scroll)
            case .vanish:
                mouse.release()
                scroller.stop().forEach(mouse.scroll)
                overlay.hide()
                controls.forget()
                animate(false)
                if state == .steering { state = isCameraOn ? .waiting : .off }
                if !isCameraOn { stopWatchingForRealInput() }
            }
        }
    }

    /// Buttons go down and up exactly where they are meant to, with no gliding.
    private func go(to p: Point) {
        glide.jump(to: p)
        mouse.move(to: CGPoint(x: p.x, y: p.y))
    }

    /// The screen's frame with its origin at the top left of the main screen.
    private var area: CGRect {
        let f = screen.frame
        return CGRect(x: f.minX, y: NSScreen.screens[0].frame.maxY - f.maxY, width: f.width, height: f.height)
    }

    /// The hand picks the pointer up from wherever it was left.
    private func startFromPointer() {
        (gestures.area, gestures.place) = pointerNow()
        gestures.fit = Preferences.fit
    }

    private func pointerNow() -> (area: Box, place: Point) {
        mouse.adopt()
        let place = Point(mouse.place.x, mouse.place.y)
        glide.jump(to: place)
        let at = NSEvent.mouseLocation
        screen = NSScreen.screens.first { NSMouseInRect(at, $0.frame, false) } ?? screen
        return (Box(x: area.minX, y: area.minY, width: area.width, height: area.height), place)
    }

    private func snapped(_ p: Point) -> Point {
        guard Preferences.snaps else { return p }
        return magnet.pull(p, to: controls.targets, speed: remote.isActive ? remote.speed : gestures.speed)
    }

    // The camera gives 30 places a second. The screen shows more, so glide between them.
    private func animate(_ on: Bool) {
        link?.invalidate()
        link = nil
        guard on else { return }
        ticks = CACurrentMediaTime()
        link = screen.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick() {
        if mouse.wasTaken() { return yield() }
        let now = CACurrentMediaTime()
        perform(remote.check(at: now))
        guard link != nil else { return }
        if remote.isActive, now - crowned > 0.15 { scroller.letGo(at: .zero) } // the crown stopped
        let dt = now - ticks
        ticks = now
        // While a page moves, everything on it does too.
        if !scroller.isIdle { lastLook = now }
        scroller.tick(after: dt).forEach(mouse.scroll)
        let p = glide.step(to: now, after: dt)
        mouse.move(to: CGPoint(x: p.x, y: p.y))
        view.avoid(NSEvent.mouseLocation, on: screen)
        let target = magnet.caught.flatMap { $0.free ? nil : $0.box }
        if remote.isActive {
            overlay.draw(place: mouse.place, target: target, closeness: remote.touch == .none ? 0 : 1, touch: remote.touch, patience: 0, isSideways: false, isVisible: true, after: dt)
        } else {
            overlay.draw(place: mouse.place, target: target, closeness: gestures.closeness, touch: gestures.touch, patience: gestures.patience, isSideways: gestures.isSideways, isVisible: gestures.isActive, after: dt)
        }
        if Preferences.snaps, now - lastLook > 0.4 {
            lastLook = now
            controls.refresh(in: area)
        }
    }

    // Touching the trackpad, mouse or keyboard always wins.
    private func watchForRealInput() {
        guard monitors.isEmpty else { return }
        let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown, .leftMouseDragged]
        let check: (NSEvent) -> Void = { [weak self] e in
            guard let self, isCameraOn || remote.isActive, !mouse.isOwn(e) else { return }
            yield()
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: check) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: kinds, handler: { check($0); return $0 }) { monitors.append(m) }
    }

    private func yield() {
        restUntil = isMenuOpen ? .infinity : CACurrentMediaTime() + Self.rest
        perform(gestures.cancel())
        perform(remote.cancel())
        state = isCameraOn ? .resting : .off
    }

    private func stopWatchingForRealInput() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }
}

enum Preferences {
    private static let store = UserDefaults.standard

    static var fit: Fit { Fit(reach: reach, speed: speed) }
    static var reach: Point {
        get { (store.array(forKey: "reach") as? [Double]).flatMap { $0.count == 2 ? Point($0[0], $0[1]) : nil } ?? Fit.usualReach }
        set { store.set([newValue.x, newValue.y], forKey: "reach") }
    }
    static var speed: Double {
        get { store.object(forKey: "speed") as? Double ?? 1 }
        set { store.set(newValue, forKey: "speed") }
    }
    static var isSetUp: Bool {
        // The gestures changed in 0.2, so anyone who learned the old ones is shown the new.
        get { store.integer(forKey: "setUp") >= 2 }
        set { store.set(newValue ? 2 : 0, forKey: "setUp") }
    }
    static var usesWatch: Bool {
        get { store.bool(forKey: "usesWatch") }
        set { store.set(newValue, forKey: "usesWatch") }
    }
    static var snaps: Bool {
        get { store.object(forKey: "snaps") as? Bool ?? true }
        set { store.set(newValue, forKey: "snaps") }
    }
    static var showsCamera: Bool {
        get { store.object(forKey: "showsCamera") as? Bool ?? true }
        set { store.set(newValue, forKey: "showsCamera") }
    }
    static var turnsOffAlone: Bool {
        get { store.object(forKey: "turnsOffAlone") as? Bool ?? true }
        set { store.set(newValue, forKey: "turnsOffAlone") }
    }
}
