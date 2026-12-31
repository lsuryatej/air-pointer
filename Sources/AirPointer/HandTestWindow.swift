import AirPointerCore
import AppKit
import SwiftUI

/// The window of the hand test. The camera is only on while a part is running.
final class HandTestWindow: NSObject, NSWindowDelegate {
    private let controller: Controller
    private var window: NSWindow?
    private var model: HandTestModel?
    private var link: CADisplayLink?
    private var isFilming = false

    init(_ controller: Controller) { self.controller = controller }

    func open() {
        NSApp.activate()
        if let window { return window.makeKeyAndOrderFront(nil) }
        controller.turnOff()
        let model = HandTestModel()
        let screen = NSScreen.main ?? NSScreen.screens[0]
        // As big as the screen allows, so distances are those of real use.
        let w = NSWindow(contentRect: screen.visibleFrame, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Air Pointer Hand Test"
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isReleasedWhenClosed = false
        w.delegate = self
        let host = NSHostingController(rootView: HandTestView(model: model) { [weak self] in self?.close() })
        host.sizingOptions = []
        w.contentViewController = host
        w.setFrame(screen.visibleFrame, display: false)
        model.record = { [weak controller] in controller?.record(to: $0) }
        controller.listener = { [weak model] hand, seen, t in model?.see(hand, seen, at: t) }
        (self.model, window) = (model, w)
        w.makeKeyAndOrderFront(nil)
        link = screen.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    func close() { window?.close() }

    @objc private func tick() {
        guard let model else { return }
        // No camera behind a window that is hidden or covered.
        if model.page == .running, window?.occlusionState.contains(.visible) != true { model.breakOff() }
        // Switched off from outside, as when the Mac locks: that part starts over.
        if model.page == .running, isFilming, !controller.isCameraOn { model.breakOff() }
        if model.page == .running, !controller.isCameraOn {
            do {
                try controller.turnOn(everyFrame: true)
                model.problem = nil
            } catch {
                model.breakOff()
                model.problem = "The camera could not start. Close other apps that use it and try again."
            }
        } else if model.page != .running, controller.isCameraOn {
            controller.turnOff()
        }
        isFilming = controller.isCameraOn
        model.isCalm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        model.tick(at: CACurrentMediaTime())
    }

    func windowWillClose(_: Notification) {
        model?.saveNotes()
        link?.invalidate()
        controller.turnOff()
        controller.listener = nil
        window?.contentViewController = nil
        (window, model, link) = (nil, nil, nil)
    }
}
