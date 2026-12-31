import AirPointerCore
import SwiftUI

struct HandTestView: View {
    @Bindable var model: HandTestModel
    var close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            bar
            Group {
                switch model.page {
                case .welcome: welcome
                case .intro: intro
                case .running: if let test = model.test { Stage(test: test) }
                case .asking: asking
                case .done: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { model.size = $0 }
        }
        .frame(minWidth: 900, minHeight: 620)
    }

    private var bar: some View {
        HStack(spacing: 14) {
            if model.page != .welcome, model.page != .done {
                Text("Part \(model.index + 1) of \(HandTest.parts.count)").monospacedDigit()
                ProgressView(value: Double(model.index) + (model.test?.share ?? 0), total: Double(HandTest.parts.count)).frame(width: 220).accessibilityLabel("Test done")
                Text(model.part.place.name).foregroundStyle(.secondary)
            }
            if let problem = model.problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary) }
            Spacer()
            if model.page == .running { Button("Do This Part Again") { model.breakOff() } }
        }
        .padding(.leading, 90) // room for the window's own buttons
        .padding(.trailing, 20)
        .frame(height: 52)
    }

    private func title(_ text: String, _ detail: String) -> some View {
        VStack(spacing: 12) {
            Text(text).font(.system(size: 34, weight: .bold)).multilineTextAlignment(.center)
            Text(detail).font(.title2).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 620).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Before

    private var welcome: some View {
        VStack(spacing: 28) {
            title("Teach Air Pointer Your Hand", "Ten small jobs, done twice: with your hand in front of your body, then in open space. About ten minutes. The pointer is a drawing, so nothing on your Mac moves.")
            VStack(alignment: .leading, spacing: 10) {
                Text("What should it save?").font(.headline)
                choice(true, "Video and finger positions", "Shows where your fingers really were, which is needed to teach it. You and your room are in the picture. No sound.")
                choice(false, "Finger positions only", "Shows what Air Pointer thought it saw, but not where it was wrong.")
                Text("Both stay on this Mac, in a folder you can delete. Nothing is sent.").foregroundStyle(.secondary)
            }
            .frame(width: 560)
            HStack(spacing: 12) {
                if let unfinished = model.unfinished {
                    Button("Continue at Part \(unfinished.next + 1)") { model.carryOn() }
                }
                Button("Begin") { model.begin() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(model.savesFilm == nil)
            }
            .controlSize(.extraLarge)
        }
        .padding(30)
    }

    private func choice(_ value: Bool, _ name: String, _ detail: String) -> some View {
        let isOn = model.savesFilm == value
        return Button { model.savesFilm = value } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: isOn ? "largecircle.fill.circle" : "circle").foregroundStyle(isOn ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.headline)
                    Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(.quaternary.opacity(isOn ? 0.9 : 0.4), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var intro: some View {
        VStack(spacing: 30) {
            if model.isNewPlace {
                Label(model.part.place.how, systemImage: model.part.place == .body ? "person.fill" : "hand.raised.fill")
                    .font(.title3.weight(.medium))
                    .padding(.horizontal, 20).padding(.vertical, 14)
                    .background(Color.accentColor.opacity(0.16), in: .rect(cornerRadius: 14))
                    .frame(maxWidth: 640)
            }
            title(model.part.job.name, model.part.job.how)
            Button("Start") { model.start() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).controlSize(.extraLarge)
            Text("Press Return, then hold up your hand.").foregroundStyle(.secondary)
        }
        .padding(30)
    }

    // MARK: After

    private var asking: some View {
        VStack(alignment: .leading, spacing: 30) {
            ForEach(model.questions) { q in
                VStack(alignment: .leading, spacing: 12) {
                    Text(q.text).font(.title2.bold())
                    HStack(spacing: 10) {
                        ForEach(q.options, id: \.self) { option in
                            let isOn = model.answers[q.id]?.contains(option) == true
                            Button { model.choose(option, for: q) } label: {
                                Text(option).font(.title3)
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .background(isOn ? AnyShapeStyle(Color.accentColor.opacity(0.28)) : AnyShapeStyle(.quaternary.opacity(0.5)), in: .rect(cornerRadius: 11))
                                    .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Color.accentColor.opacity(isOn ? 1 : 0), lineWidth: 1.5) }
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                }
            }
            HStack {
                Button("Next") { model.next() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!model.isAnswered)
                Button("Do This Part Again") { model.breakOff() }
            }
            .controlSize(.extraLarge)
        }
        .padding(40)
    }

    private var done: some View {
        VStack(spacing: 26) {
            title("Done. Thank You", "Everything is saved on this Mac. Is there anything the questions did not ask?")
            TextEditor(text: $model.notes)
                .font(.title3)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(width: 560, height: 130)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
                .accessibilityLabel("Notes")
            HStack {
                Button("Show in Finder") { model.showInFinder() }
                Button("Finish") { model.saveNotes(); close() }.buttonStyle(.borderedProminent)
            }
            .controlSize(.extraLarge)
        }
        .padding(30)
    }
}

extension HandTest.Place {
    var name: String { self == .body ? "Hand in front of your body" : "Hand in open space" }
    var how: String {
        self == .body
            ? "For the next ten parts, keep your hand in front of your chest, so the camera sees your body behind it."
            : "Now hold your hand out to the side, so the camera sees the wall behind it and not you."
    }
}

extension HandTest.Job {
    var name: String {
        switch self {
        case .pinch: "Pinch When Told"
        case .flat: "Pinch with a Flat Hand"
        case .turned: "Pinch with a Turned Hand"
        case .clicks: "Click the Bright Button"
        case .clicksAgain: "The Same, with Another Pointer"
        case .buttons: "Double-Click and Right-Click"
        case .scroll: "Bring the Line into the Gap"
        case .drag: "Drag into the Box"
        case .read: "Follow the Words"
        case .away: "Forget About the Pointer"
        }
    }
    var how: String {
        switch self {
        case .pinch: "Hold your hand upright, fingers up. Touch thumb and finger together when it says Pinch, and stay so until it says Open."
        case .flat: "The same, with your palm facing down and your fingers towards the camera, as if your hand lay on a table."
        case .turned: "The same, with your hand on its side, as if you were about to shake hands."
        case .clicks: "Point at each bright button and tap thumb and finger together. Hold your hand however is comfortable."
        case .clicksAgain: "The pointer moves a little differently now. Afterwards you say which one was better."
        case .buttons: "The label says which. Double-click: tap twice. Right-click: pinch, wait for the ring to fill, let go."
        case .scroll: "Pinch and move up or down until the bright line on the page rests in the gap. Flick if it is far away."
        case .drag: "Pinch the bright square, wait for the ring to fill, then carry it into the box and let go."
        case .read: "Point at each word as it lights up. Never pinch."
        case .away: "Do what it says, as you would at your desk. The pointer should do nothing at all."
        }
    }
}

/// What is on screen during a part.
struct Stage: View {
    var test: HandTest

    private static let away = ["Rest your hand on the desk", "Scratch your chin", "Wave your hand about, as if you were explaining something", "Lean your head on your hand", "Pick something up and put it down"]
    private static let words = "The camera sees one hand and a pointer goes where it goes and nothing else should happen while you read these few words slowly".split(separator: " ").map(String.init)

    private var said: String {
        if !test.hasBegun { return "Hold up your hand" }
        if test.part.isCued { return test.asked ? "Pinch" : "Open" }
        switch test.part.job {
        case .read: return "Point at the word. Do not pinch."
        case .away: return Self.away[min(test.step, Self.away.count - 1)]
        default: break
        }
        guard let g = test.goal.map({ test.take.goals[$0] }) else { return " " }
        switch g.kind {
        case .click: return "Click"
        case .double: return "Double-click"
        case .menu: return "Right-click: pinch, wait, let go"
        case .scroll: return "Scroll the line into the gap"
        case .drag: return test.carried == nil ? "Pick it up: pinch and wait" : "Into the box"
        }
    }

    var body: some View {
        ZStack {
            if test.part.isCued { cue } else { Canvas { g, _ in draw(&g) } }
            VStack {
                Text(said).font(.system(size: 26, weight: .semibold)).padding(.top, 8)
                Spacer()
            }
            if !test.part.isCued { seen }
        }
        .clipped()
    }

    /// The hand as it is seen, small above everything there is to click.
    private var seen: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(.quaternary.opacity(0.5))
            if let hand = test.hand { LineHand(hand: hand, isPinched: test.touch != .none, weight: 1) } else { Image(systemName: "hand.raised.slash").foregroundStyle(.secondary) }
        }
        .frame(width: 104, height: 104 * Picture.ratio)
        .clipShape(.rect(cornerRadius: 9))
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .accessibilityHidden(true)
    }

    /// Two dots that meet, and the hand as it is seen.
    private var cue: some View {
        VStack(spacing: 36) {
            HStack(spacing: 120 * (1 - test.cue)) {
                Circle().fill(Color.accentColor).frame(width: 90, height: 90)
                Circle().fill(Color.accentColor).frame(width: 90, height: 90)
            }
            .frame(height: 100)
            Text(test.step > HandTest.steadyTurns ? "Now move your hand about slowly as you go on" : " ").font(.title2).foregroundStyle(.secondary)
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.quaternary.opacity(0.5))
                if let hand = test.hand { LineHand(hand: hand, isPinched: test.asked) } else { Label("No hand in view", systemImage: "hand.raised").font(.title3).foregroundStyle(.secondary) }
            }
            .frame(width: 400, height: 400 * Picture.ratio)
            .clipShape(.rect(cornerRadius: 16))
        }
    }

    private func draw(_ g: inout GraphicsContext) {
        func rect(_ b: Box) -> CGRect { CGRect(x: b.x, y: b.y, width: b.width, height: b.height) }
        func shape(_ b: Box, _ r: Double = 8) -> Path { Path(roundedRect: rect(b), cornerRadius: min(r, b.height / 2), style: .continuous) }
        let accent = Color.accentColor, quiet = Color.primary.opacity(0.12)

        if test.part.job == .read {
            for (i, word) in Self.words.enumerated() {
                let p = HandTest.word(i, test.area)
                g.draw(Text(word).font(.system(size: 21, weight: i == test.step ? .bold : .regular)).foregroundStyle(i == test.step ? accent : Color.primary.opacity(0.6)), at: CGPoint(x: p.x, y: p.y))
            }
        }
        if let goal = test.goal.map({ test.take.goals[$0] }) {
            switch goal.kind {
            case .click, .double, .menu:
                for (i, target) in test.targets.enumerated() { g.fill(shape(target.box), with: .color(i == 0 ? accent : quiet)) }
            case .drag:
                g.stroke(shape(goal.to!, 16), with: .color(accent), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                g.fill(shape(test.moved(goal), 14), with: .color(accent.opacity(test.carried == nil ? 1 : 0.75)))
            case .scroll:
                let gap = rect(goal.box)
                let page = CGRect(x: gap.minX, y: 50, width: gap.width, height: test.area.height - 80)
                g.drawLayer { g in
                    g.clip(to: Path(roundedRect: page, cornerRadius: 14, style: .continuous))
                    g.fill(Path(page), with: .color(.primary.opacity(0.05)))
                    // The page: grey lines like text, a bright one to bring into the gap.
                    let line = gap.midY + test.page - goal.away
                    for i in Int(((page.minY - line) / 40).rounded(.up))...Int(((page.maxY - line) / 40).rounded(.down)) where i != 0 {
                        let long = [0.86, 0.8, 0.9, 0.62, 0.84, 0.4][((i % 6) + 6) % 6]
                        g.fill(Path(roundedRect: CGRect(x: page.minX + 30, y: line + Double(i) * 40 - 5, width: (page.width - 60) * long, height: 10), cornerRadius: 5), with: .color(quiet))
                    }
                    g.fill(Path(roundedRect: CGRect(x: page.minX + 30, y: line - 8, width: page.width - 60, height: 16), cornerRadius: 8), with: .color(accent))
                    if line < page.minY || line > page.maxY {
                        let isAbove = line < page.minY
                        g.draw(Text(Image(systemName: isAbove ? "chevron.compact.up" : "chevron.compact.down")).font(.system(size: 40)).foregroundStyle(accent), at: CGPoint(x: page.midX, y: isAbove ? page.minY + 26 : page.maxY - 26))
                    }
                }
                for y in [gap.minY, gap.maxY] {
                    var edge = Path()
                    edge.addLines([CGPoint(x: gap.minX - 26, y: y), CGPoint(x: gap.maxX + 26, y: y)])
                    g.stroke(edge, with: .color(.primary.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                }
            }
        }

        // The pointer, as the app draws it.
        guard test.gestures.isActive else { return }
        let p = CGPoint(x: test.pointer.x, y: test.pointer.y), isHeld = test.touch == .holding || test.touch == .dragging
        let ring = Path(roundedRect: rect(test.halo.box), cornerRadius: test.halo.radius, style: .continuous)
        g.fill(ring, with: .color(accent.opacity(isHeld ? 0.55 : test.touch == .none ? 0 : 0.3)))
        g.stroke(ring, with: .color(accent), lineWidth: 1.5)
        if test.touch == .touching, test.gestures.patience > 0 {
            var wait = Path()
            wait.addArc(center: p, radius: 19, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * test.gestures.patience), clockwise: false)
            g.stroke(wait, with: .color(accent), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        let arrow = NSCursor.arrow, spot = arrow.hotSpot, size = arrow.image.size
        g.draw(Image(nsImage: arrow.image), in: CGRect(x: p.x - spot.x, y: p.y - spot.y, width: size.width, height: size.height))
    }
}
