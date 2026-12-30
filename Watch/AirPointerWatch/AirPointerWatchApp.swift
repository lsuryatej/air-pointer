import SwiftUI
import WatchKit

@main struct AirPointerWatchApp: App {
    @State private var remote = Remote()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                switch remote.stage {
                case .ready: Pad(remote: remote)
                case .looking: Note(title: "Looking for Your Mac", said: "In Air Pointer’s menu on the Mac, turn on Use Apple Watch as Remote.")
                case .bluetoothOff: Note(title: "Bluetooth Is Off", said: "Turn it on in Settings, and allow Air Pointer to use it.")
                case .comparing(let code): Note(title: code, said: "If your Mac shows the same number, click Allow there.")
                case .refused:
                    Note(title: "Not Allowed", said: "To try again, turn Use Apple Watch as Remote off and on in Air Pointer’s menu on the Mac.") {
                        Button("Try Again") { remote.tryAgain() }
                    }
                }
            }
            .onChange(of: phase) { remote.wake(phase == .active) }
        }
    }
}

private struct Note<Extra: View>: View {
    var title: String, said: String
    @ViewBuilder var extra: Extra
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.title3.weight(.semibold)).monospacedDigit()
                Text(said).foregroundStyle(.secondary)
                extra
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
extension Note where Extra == EmptyView {
    init(title: String, said: String) { self.init(title: title, said: said) { EmptyView() } }
}

/// The whole screen is one button, so it works without looking.
private struct Pad: View {
    var remote: Remote
    @State private var crown = 0.0
    @State private var isShowingSettings = false
    @FocusState private var hasCrown: Bool // it only turns for whatever has the focus
    @State private var finger: (at: CGPoint, start: CGPoint, isHeld: Bool, hasMoved: Bool)?
    @State private var hold: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            GeometryReader { g in
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color.accentColor.opacity(finger == nil ? 0.16 : 0.34))
                    VStack(spacing: 4) {
                        Image(systemName: remote.way == .aim ? "scope" : "rectangle.and.hand.point.up.left")
                            .font(.title2)
                        Text(remote.way == .aim ? "Turn your wrist to point" : "Slide to point")
                        Text(remote.way == .aim ? "First tap starts, then tap to click" : "Tap to click").foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(8)
                }
                .contentShape(Rectangle())
                .gesture(touch(in: g.size.width))
            }
            .focusable()
            .focused($hasCrown)
            .onAppear { hasCrown = true }
            .onChange(of: isShowingSettings) { hasCrown = !isShowingSettings }
            .digitalCrownRotation($crown, from: -1_000_000, through: 1_000_000, sensitivity: .medium, isContinuous: true, isHapticFeedbackEnabled: false)
            .onChange(of: crown) { before, now in remote.turnCrown(by: (before - now) * 6) }
            .toolbar {
                // The system's double tap presses this, with no finger on the glass.
                ToolbarItem(placement: .bottomBar) {
                    Button("Click", systemImage: "cursorarrow.click") { remote.doubleTap() }
                        .handGestureShortcut(.primaryAction)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
                }
            }
            .sheet(isPresented: $isShowingSettings) { SettingsView(remote: remote) }
        }
    }

    private func touch(in width: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard var f = finger else {
                    finger = (v.location, v.location, remote.way == .aim, false)
                    if remote.way == .aim { return remote.down() }
                    remote.wakePointer()
                    // On the touchpad, resting a finger picks things up.
                    hold = Task {
                        try? await Task.sleep(for: .seconds(0.45))
                        guard !Task.isCancelled, finger?.hasMoved == false else { return }
                        finger?.isHeld = true
                        WKInterfaceDevice.current().play(.click)
                        remote.down()
                    }
                    return
                }
                if hypot(v.location.x - f.start.x, v.location.y - f.start.y) > 6 { f.hasMoved = true }
                if remote.way == .touchpad, f.hasMoved {
                    // Two slides across the glass cross the Mac's screen.
                    remote.move(by: SIMD2(v.location.x - f.at.x, v.location.y - f.at.y) / width * 1.2)
                }
                f.at = v.location
                finger = f
            }
            .onEnded { _ in
                hold?.cancel()
                if finger?.isHeld == true { remote.up() } else if finger?.hasMoved == false { remote.tap() }
                finger = nil
            }
    }
}

private struct SettingsView: View {
    @Bindable var remote: Remote
    var body: some View {
        List {
            Picker("Point By", selection: $remote.way) {
                Text("Turning Your Wrist").tag(Remote.Way.aim)
                Text("Sliding a Finger").tag(Remote.Way.touchpad)
            }
            Toggle("Reverse Direction", isOn: $remote.isReversed)
            Section("Battery") {
                Text(remote.battery ?? "Use it for over five minutes to see what it costs.").foregroundStyle(.secondary)
            }
        }
    }
}
