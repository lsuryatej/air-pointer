import AirPointerCore
import SwiftUI

/// What the setup window shows. Fed by the camera while it is open.
@Observable final class SetupModel {
    enum Step: Int, CaseIterable { case welcome, reach, practice }
    enum Skill: String, CaseIterable, Identifiable {
        case click = "Tap to click", scroll = "Swipe to scroll", drag = "Hold, then move to drag", menu = "Hold, then let go to right-click"
        var id: Self { self }
        var how: String {
            switch self {
            case .click: "Touch thumb and finger together and part them."
            case .scroll: "Pinch and move up or down. Let go while moving to flick."
            case .drag: "Pinch and wait for the ring to fill. Then move."
            case .menu: "The same, but let go without moving."
            }
        }
    }

    var step = Step.welcome
    var hand: Hand?
    var touch = Gestures.Touch.none
    var patience = 0.0
    /// The part of the picture the hand has been in, and how much of its reach it has shown.
    var area: CGRect?
    var shown = 0.0
    var learned: Set<Skill> = []
    var problem: String?
    var canUseCamera = Camera.isAllowed
    var canControl = Control.isAllowed

    @ObservationIgnored private var reach = Reach()
    @ObservationIgnored private var gestures = Gestures()

    func see(_ hand: Hand?, at t: Double) {
        self.hand = hand
        switch step {
        case .welcome: break
        case .reach:
            // Only an open hand, so putting it down does not count as reach.
            guard let hand, hand.openFingers >= 3 else { return }
            reach.see(hand)
            shown = max(shown, reach.share)
            let at = CGRect(x: hand.anchor.x, y: hand.anchor.y, width: 0, height: 0)
            area = area?.union(at) ?? at
        case .practice:
            for action in gestures.update(hand, at: t) { note(action) }
            touch = gestures.touch
            patience = gestures.patience
        }
    }

    private func note(_ action: Action) {
        switch action {
        case .click: learned.insert(.click)
        case .endScroll: learned.insert(.scroll)
        case .release: learned.insert(.drag)
        case .secondaryClick: learned.insert(.menu)
        default: break
        }
    }

    func next() {
        guard let after = Step(rawValue: step.rawValue + 1) else { return }
        if after == .practice {
            // Skipped, it stays as it was.
            if shown >= 1 { Preferences.reach = reach.reach }
            gestures = Gestures(fit: Preferences.fit)
        }
        step = after
    }

    /// Starts measuring again, for instance after leaning in to look.
    func measureAgain() { (reach, shown, area) = (Reach(), 0, nil) }

    var isStepDone: Bool {
        switch step {
        case .welcome: canUseCamera && canControl
        case .reach: shown >= 1
        case .practice: learned.count == Skill.allCases.count
        }
    }
}

struct SetupView: View {
    @Bindable var model: SetupModel
    var allowCamera: () -> Void
    var allowControl: () -> Void
    var finish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch model.step {
                case .welcome: welcome
                case .reach: reach
                case .practice: practice
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 36)
            .padding(.top, 30)

            HStack {
                if let problem = model.problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary) }
                Spacer()
                if model.step != .welcome, !model.isStepDone {
                    Button("Skip") { model.step == .practice ? finish() : model.next() }
                }
                Button(model.step == .practice ? "Start Using Air Pointer" : "Continue") {
                    model.step == .practice ? finish() : model.next()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.isStepDone)
            }
            .controlSize(.large)
            .padding(20)
        }
        .frame(width: 620, height: 550)
    }

    private func title(_ text: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(text).font(.largeTitle.bold())
            Text(detail).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            LineHand(hand: .posed(at: Point(0.55, 0.92), size: 0.42, isPinching: true), frame: CGRect(x: 0, y: 0, width: 1, height: 1), isPinched: true)
                .frame(width: 150, height: 150)
                .accessibilityHidden(true)
            title("Use Your Hand as the Pointer", "Point with an open hand. Pinch as if you were touching a phone. Setup takes under a minute.")
            VStack(spacing: 10) {
                permission("Camera", "Sees where your hand is. The picture is never sent, and only saved if you film a hand test.", "camera", model.canUseCamera, "Allow", allowCamera)
                permission(Control.name, Control.how, "accessibility", model.canControl, "Open Settings", allowControl)
            }
        }
    }

    private func permission(_ name: String, _ why: String, _ symbol: String, _ isOn: Bool, _ action: String, _ allow: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(why).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if isOn { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) } else { Button(action, action: allow) }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private var stage: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.accentColor.opacity(0.16))
            if model.step == .reach, let area = model.area {
                GeometryReader { g in
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.accentColor.opacity(0.22))
                        .stroke(Color.accentColor, lineWidth: 1.5)
                        .frame(width: area.width * g.size.width, height: area.height * g.size.width)
                        .offset(x: area.minX * g.size.width, y: area.minY * g.size.width)
                }
            }
            if let hand = model.hand {
                LineHand(hand: hand, isPinched: model.touch != .none)
            } else {
                Label("Hold one hand up to the camera", systemImage: "hand.raised").font(.title3).foregroundStyle(.secondary)
            }
        }
        .aspectRatio(1 / Picture.ratio, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 16))
    }

    private var reach: some View {
        VStack(spacing: 16) {
            title("Show How Far You Reach", "Rest your elbow on the desk if you like. Then move your open hand in a big, easy circle. That much will cross the whole screen.")
            stage
            HStack(spacing: 12) {
                ProgressView(value: model.shown)
                    .frame(width: 220)
                    .accessibilityLabel("Reach shown")
                Button("Start Again") { model.measureAgain() }.disabled(model.area == nil)
            }
        }
    }

    private var practice: some View {
        VStack(spacing: 16) {
            title("Try All Four", "Nothing on your Mac moves yet. Each one gets a tick when it works.")
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 10) {
                    stage.frame(width: 250)
                    ProgressView(value: model.touch == .holding || model.touch == .dragging ? 1 : model.patience) { Text(said).font(.callout) }
                        .frame(width: 250)
                }
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(SetupModel.Skill.allCases) { skill in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: model.learned.contains(skill) ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(model.learned.contains(skill) ? Color.green : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(skill.rawValue).font(.headline)
                                Text(skill.how).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(model.learned.contains(skill) ? "Done" : "Not done")
                    }
                }
            }
            Text("Touch the trackpad or keyboard at any time to take over.")
                .foregroundStyle(.secondary)
        }
    }

    private var said: String {
        switch model.touch {
        case .none: model.hand == nil ? "No hand in view" : "Pointing"
        case .touching: "Touching"
        case .scrolling: "Scrolling"
        case .holding: "Picked up: move, or let go"
        case .dragging: "Dragging"
        }
    }
}
