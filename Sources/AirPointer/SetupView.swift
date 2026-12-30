import AirPointerCore
import SwiftUI

/// What the setup window shows. Fed by the camera while it is open.
@Observable final class SetupModel {
    enum Step: Int, CaseIterable { case welcome, pinch, practice }
    enum Skill: String, CaseIterable, Identifiable {
        case point = "Point", click = "Click", drag = "Drag", scroll = "Scroll"
        var id: Self { self }
        var how: String {
            switch self {
            case .point: "Move your open hand: slowly to be exact, quickly to go far. Close it to bring it back without moving the pointer."
            case .click: "Touch your thumb and first finger together, then open them."
            case .drag: "Hold that pinch and move your hand."
            case .scroll: "Pinch with your middle finger instead, then move up or down."
            }
        }
        var finger: Gestures.Finger? { self == .point ? nil : self == .scroll ? .middle : .index }
    }

    var step = Step.welcome
    var hand: Hand?
    var pinched: Gestures.Finger?
    var pinches = 0
    var learned: Set<Skill> = []
    var problem: String?
    var canUseCamera = Camera.isAllowed
    var canControl = Control.isAllowed

    @ObservationIgnored private var learner = Learner()
    @ObservationIgnored private var gestures = Gestures()
    @ObservationIgnored private var travelled = 0.0
    @ObservationIgnored private var last: Point?

    func see(_ hand: Hand?, at t: Double) {
        self.hand = hand
        switch step {
        case .welcome: break
        case .pinch:
            guard let hand else { return }
            pinched = apart(hand.points[4], hand.points[8]) / hand.size < 0.36 ? .index : nil
            if learner.pinch(hand) { pinches += 1 }
        case .practice:
            for action in gestures.update(hand, at: t) { note(action) }
            pinched = gestures.held
        }
    }

    private func note(_ action: Action) {
        switch action {
        case .move(let p):
            if let last { travelled += apart(p, last) }
            last = p
            if travelled > 900 { learned.insert(.point) }
        case .release: learned.insert(.click)
        case .drag: learned.insert(.drag)
        case .scroll: learned.insert(.scroll)
        default: break
        }
    }

    func next() {
        guard let after = Step(rawValue: step.rawValue + 1) else { return }
        if after == .practice {
            // Skipped, it stays as it was.
            if !learner.pinches.isEmpty { Preferences.pinch = learner.pinch }
            gestures = Gestures(fit: Preferences.fit)
        }
        pinched = nil
        step = after
    }

    var isStepDone: Bool {
        switch step {
        case .welcome: canUseCamera && canControl
        case .pinch: pinches >= 3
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
                case .pinch: pinch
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
            LineHand(hand: .posed(at: Point(0.55, 0.92), size: 0.42, pinching: .index), frame: CGRect(x: 0, y: 0, width: 1, height: 1), pinched: .index)
                .frame(width: 150, height: 150)
                .accessibilityHidden(true)
            title("Use Your Hand as the Pointer", "Point with an open hand and pinch to click. Setup takes under a minute.")
            VStack(spacing: 10) {
                permission("Camera", "Sees where your hand is. The picture is never saved or sent.", "camera", model.canUseCamera, "Allow", allowCamera)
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
            if let hand = model.hand {
                LineHand(hand: hand, pinched: model.pinched)
            } else {
                Label("Hold one hand up to the camera", systemImage: "hand.raised").font(.title3).foregroundStyle(.secondary)
            }
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 16))
    }

    private var pinch: some View {
        VStack(spacing: 18) {
            title("Pinch Three Times", "Touch your thumb and first finger together, then open them fully. Keep your other fingers out: a closed hand does nothing.")
            stage
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i < model.pinches ? "circle.fill" : "circle").foregroundStyle(i < model.pinches ? Color.accentColor : .secondary)
                }
            }
            .font(.title2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(min(3, model.pinches)) of 3 pinches")
        }
    }

    private var practice: some View {
        VStack(spacing: 16) {
            title("Try All Four", "Nothing on your Mac moves yet. Each one gets a tick when it works.")
            HStack(alignment: .top, spacing: 18) {
                stage.frame(width: 250)
                VStack(alignment: .leading, spacing: 14) {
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
            Text("Tap your thumb and middle finger without moving for a right-click. Touch the trackpad at any time to take over.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}
