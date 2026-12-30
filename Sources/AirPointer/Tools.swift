import AirPointerCore
import HandTrials
import AppKit
import SwiftUI
import Vision

enum Tools: String {
    case bench = "--bench" // times hand finding on a picture
    case look = "--look" // says what is seen in each picture in a folder
    case replay = "--replay" // plays a recording of hand points through the gestures
    case targets = "--targets" // times the search for controls in the app with this name
    case trials = "--trials" // made-up shaky hands try every gesture; takes any path
    case snapshots = "--snapshots" // draws the setup window and icon into a folder

    @MainActor func run(_ path: String) {
        switch self {
        case .bench: bench(path)
        case .look: look(path)
        case .replay: replay(path)
        case .targets: targets(path)
        case .trials: report()
        case .snapshots: snapshots(path)
        }
    }

    private func bench(_ path: String) {
        guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return print("cannot read \(path)") }
        // The same size and kind of picture the camera gives.
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
        guard let picture = made else { return }
        let context = CIContext()
        let finder = HandFinder()
        var times: [Double] = [], seen = 0
        let fill = max(640 / Double(image.width), 480 / Double(image.height))
        let cpu = clock(), began = CACurrentMediaTime()
        for i in 0..<300 {
            let shift = CGAffineTransform(translationX: 6 * sin(Double(i) / 9), y: 0).scaledBy(x: fill, y: fill)
            context.render(CIImage(cgImage: image).transformed(by: shift), to: picture)
            let t = CACurrentMediaTime()
            if finder.find(VNImageRequestHandler(cvPixelBuffer: picture), ratio: 0.75, at: t).hand != nil { seen += 1 }
            times.append((CACurrentMediaTime() - t) * 1000)
            Thread.sleep(until: Date(timeIntervalSinceNow: max(0, began + Double(i + 1) / 30 - CACurrentMediaTime())))
        }
        let wall = CACurrentMediaTime() - began
        times.sort()
        print(String(format: "hand found in %d of 300; %.1f ms typical, %.1f ms at worst 5%%; %.0f%% of one core at 30 a second", seen, times[150], times[285], 100 * Double(clock() - cpu) / Double(CLOCKS_PER_SEC) / wall))
    }

    private func targets(_ name: String) {
        guard AXIsProcessTrusted() else { return print("not allowed to read controls from here") }
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name }) else { return print("\(name) is not running") }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.1)
        let area = CGDisplayBounds(CGMainDisplayID())
        for _ in 0..<3 {
            var found: [Target] = []
            let t = CACurrentMediaTime()
            Controls.collect(from: Controls.roots(of: element, isDock: name == "Dock"), in: area, until: t + 0.25, into: &found)
            print(String(format: "%@: %d controls in %.0f ms", name, found.count, (CACurrentMediaTime() - t) * 1000))
        }
    }

    private func look(_ folder: String) {
        let request = VNDetectHumanHandPoseRequest()
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder).sorted()) ?? [] where name.hasSuffix(".png") {
            guard let image = NSImage(contentsOfFile: folder + "/" + name)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
            try? VNImageRequestHandler(cgImage: image).perform([request])
            print(name, terminator: ":")
            for seen in request.results ?? [] {
                let (points, sure) = HandFinder.points(of: seen, ratio: Double(image.height) / Double(image.width))
                guard let hand = Hand(points: points) else { continue }
                print(String(format: "  [sure of %d, open %d, size %.2f, first %.2f, middle %.2f]", sure.count { $0 > 0.3 }, hand.openFingers, hand.size, apart(points[4], points[8]) / hand.size, apart(points[4], points[12]) / hand.size), terminator: "")
            }
            print()
        }
    }

    /// Plays a recording back through the gestures and says what each part led to.
    private func replay(_ path: String) {
        guard let data = FileManager.default.contents(atPath: path) else { return print("cannot read \(path)") }
        struct Web: Decodable { struct Frame: Decodable { var t: Double, drill: String, rep: Int?, phase: String, hands: [[[Double]]] }; var frames: [Frame] }
        var frames: [(t: Double, part: String, hand: Hand?)] = []
        if let r = try? JSONDecoder().decode(Recorder.Recording.self, from: data) {
            var follower = Follower()
            for f in r.frames {
                let j = stride(from: 0, to: f.joints.count, by: 3)
                let hand = follower.follow(j.map { Point(f.joints[$0], f.joints[$0 + 1]) }, sure: j.map { f.joints[$0 + 2] }, at: f.t)
                frames.append((f.t, "\(f.part) \(f.time + 1)", hand))
            }
        } else if let r = try? JSONDecoder().decode(Web.self, from: data) {
            for f in r.frames {
                let hand = f.hands.first.flatMap { Hand(points: $0.map { Point($0[0], $0[1]) }) }
                frames.append((f.t / 1000, f.phase == "intro" ? "before \(f.drill)" : f.drill, hand))
            }
        } else { return print("not a recording") }
        var gestures = Gestures(), scroller = Scroller(), part = "", line: [String] = [], last = 0.0
        func finish() { if !part.isEmpty { print(part.padding(toLength: 14, withPad: " ", startingAt: 0) + line.joined(separator: ", ")) } }
        for f in frames {
            if f.part != part {
                finish()
                (part, line) = (f.part, [])
            }
            gestures.isCoasting = scroller.isCoasting
            _ = scroller.tick(after: min(f.t - last, 0.1))
            last = f.t
            for a in gestures.update(f.hand, at: f.t) {
                switch a {
                case .appear: line.append("hand found")
                case .click(_, let clicks): line.append(clicks > 1 ? "click \(clicks)" : "click")
                case .grab: line.append("picked up")
                case .press: line.append("drag")
                case .release: line.append("dropped")
                case .secondaryClick: line.append("right-click")
                case .scroll(let by): scroller.follow(by)
                case .endScroll(let speed):
                    scroller.letGo(at: speed)
                    line.append(apart(speed, .zero) > 150 ? "flick" : "scroll")
                case .stopPage:
                    _ = scroller.stop()
                    line.append("stopped the page")
                case .vanish: line.append("hand gone")
                case .move, .drag: break
                }
            }
        }
        finish()
    }

    @MainActor private func snapshots(_ folder: String) {
        _ = NSApplication.shared
        func save(_ view: some View, _ name: String, scale: Double = 2, dark: Bool = false) {
            let host = NSHostingView(rootView: AnyView(view.environment(\.colorScheme, dark ? .dark : .light)))
            host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.frame = CGRect(origin: .zero, size: host.fittingSize)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = host.appearance
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.frame.width * scale), pixelsHigh: Int(host.frame.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
            rep.size = host.frame.size
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
        }
        for step in SetupModel.Step.allCases {
            let m = SetupModel()
            m.step = step
            m.canUseCamera = true
            m.hand = .posed(at: Point(0.52, 0.6), size: 0.22, isPinching: step == .practice)
            (m.learned, m.shown, m.area) = ([.click, .scroll], 0.7, CGRect(x: 0.3, y: 0.24, width: 0.36, height: 0.2))
            if step == .practice { (m.touch, m.patience) = (.touching, 0.6) }
            for dark in [false, true] {
                save(SetupView(model: m, allowCamera: {}, allowControl: {}, finish: {}).background(Color(nsColor: .windowBackgroundColor)), "setup-\(step.rawValue + 1)-\(dark ? "dark" : "light")", dark: dark)
            }
        }
        save(Icon(), "icon", scale: 1)
        save(Icon(isFull: true), "watch-icon", scale: 1) // the watch cuts out the circle itself
    }
}

/// The app icon: a line-drawn hand, pinching, on a deep blue field.
private struct Icon: View {
    var isFull = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: isFull ? 0 : 186, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.52, blue: 0.62), Color(red: 0.10, green: 0.27, blue: 0.38)], startPoint: .top, endPoint: .bottom))
            LineHand(hand: .posed(at: Point(0.55, 0.88), size: 0.36, isPinching: true), frame: CGRect(x: 0, y: 0, width: 1, height: 1), isPinched: true, ink: .white, dot: Color(red: 0.93, green: 0.42, blue: 0.22), weight: 26, isIcon: true)
        }
        .frame(width: 824, height: 824)
        .scaleEffect(isFull ? 1024 / 824 : 1)
        .padding(100)
    }
}
