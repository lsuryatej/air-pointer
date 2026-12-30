import AVFoundation
import AppKit
import Carbon.HIToolbox
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let controller = Controller()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var window: NSWindow?
    private var model: SetupModel?
    private var poll: Timer?

    func applicationDidFinishLaunching(_: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        controller.onChange = { [weak self] in self?.showState() }
        showState()
        listenForShortcut()
        if !Preferences.isSetUp { openSetup() }
    }

    func applicationWillTerminate(_: Notification) {
        controller.turnOff()
        controller.watch.stop()
    }

    private func showState() {
        let on = controller.state != .off
        item.button?.image = NSImage(systemSymbolName: on ? "hand.point.up.left.fill" : "hand.point.up.left", accessibilityDescription: on ? "Air Pointer, on" : "Air Pointer, off")
    }

    // MARK: Menu

    func menuWillOpen(_: NSMenu) { controller.isMenuOpen = true }
    func menuDidClose(_: NSMenu) { controller.isMenuOpen = false }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ symbol: String? = nil, _ action: Selector?, key: String = "", on: Bool? = nil) {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            if let symbol { i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
            if let on { i.state = on ? .on : .off }
        }
        add(controller.isCameraOn ? "Turn Off" : "Turn On", "power", #selector(toggle), key: "p")
        menu.items.last?.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(.separator())
        add("Snap to Buttons", nil, #selector(toggleSnap), on: Preferences.snaps)
        add("Turn Off When No Hand Is Seen", nil, #selector(togglePatience), on: Preferences.turnsOffAlone)
        menu.addItem(.separator())
        add("Use Apple Watch as Remote", nil, #selector(toggleWatch), on: Preferences.usesWatch)
        if Preferences.usesWatch {
            let said = switch controller.watch.state {
            case .off, .waiting: "Open Air Pointer on Your Watch"
            case .blocked: "Bluetooth Is Off or Not Allowed"
            case .connected: "Watch Connected"
            }
            add(said, nil, nil)
            if WatchReceiver.isPaired { add("Forget This Watch", nil, #selector(forgetWatch)) }
        }
        menu.addItem(.separator())
        let speeds = menu.addItem(withTitle: "Pointer Speed", action: nil, keyEquivalent: "")
        speeds.submenu = NSMenu()
        for (name, speed) in [("Slow", 0.75), ("Normal", 1.0), ("Fast", 1.35)] {
            let i = speeds.submenu!.addItem(withTitle: name, action: #selector(setSpeed), keyEquivalent: "")
            (i.target, i.representedObject, i.state) = (self, speed, Preferences.speed == speed ? .on : .off)
        }
        menu.addItem(.separator())
        add("Set Up and Practice…", "hand.raised", #selector(openSetup))
        add("Record My Hand for a Minute…", "record.circle", #selector(record))
        add("About Air Pointer", nil, #selector(about))
        menu.addItem(.separator())
        add("Quit Air Pointer", nil, #selector(quit), key: "q")
    }

    @objc private func toggle() {
        if controller.isCameraOn {
            controller.turnOff()
            // Setup would only turn the camera on again.
            window?.close()
            return
        }
        guard Preferences.isSetUp, Camera.isAllowed, Control.isAllowed else { return openSetup() }
        window?.close()
        do { try controller.turnOn() } catch { complain(error) }
    }

    @objc private func setSpeed(_ item: NSMenuItem) { Preferences.speed = item.representedObject as? Double ?? 1 }
    @objc private func record() {
        guard Camera.isAllowed else { return openSetup() }
        let alert = NSAlert()
        alert.messageText = "Record Your Hand for a Minute?"
        alert.informativeText = "Messages at the top of the screen ask for each gesture in turn, and nothing on your Mac moves. Only the positions of your finger joints are saved, on this Mac. No pictures are kept."
        alert.addButton(withTitle: "Record")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        window?.close()
        do { try controller.record() } catch { complain(error) }
    }
    @objc private func toggleSnap() { Preferences.snaps.toggle() }
    @objc private func togglePatience() { Preferences.turnsOffAlone.toggle() }
    @objc private func toggleWatch() { controller.useWatch(!Preferences.usesWatch) }
    @objc private func forgetWatch() {
        controller.useWatch(false)
        controller.watch.forget()
        controller.useWatch(true)
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func about() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel()
    }

    private func complain(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "The Camera Could Not Start"
        alert.informativeText = (error as? Camera.Problem) == .missing ? "No camera was found. Connect one and try again." : "Allow Air Pointer in System Settings, under Privacy & Security, then Camera. If it is already allowed, close other apps that use the camera."
        NSApp.activate()
        alert.runModal()
    }

    // Works in every app and needs no permission.
    private func listenForShortcut() {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            Unmanaged<AppDelegate>.fromOpaque(me!).takeUnretainedValue().toggle()
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), nil)
        var key: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x41_69_72_50, id: 1), GetApplicationEventTarget(), 0, &key)
    }

    // MARK: Setup

    @objc private func openSetup() {
        controller.turnOff()
        if window == nil {
            let model = SetupModel()
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Air Pointer Setup"
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: SetupView(
                model: model,
                allowCamera: { [weak self] in self?.askForCamera() },
                allowControl: Control.ask,
                finish: { [weak self] in self?.finishSetup() }
            ))
            w.delegate = self
            w.center()
            self.model = model
            window = w
            controller.listener = { [weak model] hand, t in model?.see(hand, at: t) }
            // macOS does not say when control is allowed, so look.
            poll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.checkPermissions() }
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        checkPermissions()
    }

    private func askForCamera() {
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { _ in DispatchQueue.main.async { self.checkPermissions() } }
        } else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
        }
    }

    private func checkPermissions() {
        guard let model else { return }
        model.canUseCamera = Camera.isAllowed
        model.canControl = Control.isAllowed
        // No camera behind a window that is hidden or covered.
        guard window?.occlusionState.contains(.visible) == true else { return controller.turnOff() }
        // The camera light only comes on once a step needs it.
        guard model.step != .welcome, !controller.isCameraOn, model.canUseCamera else { return }
        do {
            try controller.turnOn()
            model.problem = nil
        } catch {
            model.problem = "No camera found"
        }
    }

    private func finishSetup() {
        Preferences.isSetUp = true
        window?.close()
        toggle()
    }

    func windowWillClose(_: Notification) {
        controller.turnOff()
        controller.listener = nil
        poll?.invalidate()
        window?.contentViewController = nil
        (window, model) = (nil, nil)
    }
}
