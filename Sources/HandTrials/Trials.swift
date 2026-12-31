import AirPointerCore
import Foundation

/// A made-up person whose hand sways, tugs and pinches the way the recorded one does.
public struct Person: Sendable {
    public var name: String
    /// How far a movement misses by, as a share of its length.
    public var miss: Double
    /// How much a held hand sways, and each joint is misread, in hand sizes.
    public var sway: Double, blur: Double
    /// How far closing fingers tug the hand along.
    public var tug: Double
    /// Thumb to fingertip when pinched, and how much that varies.
    public var pinch: Double, pinchVaries: Double

    /// Tug, sway and pinches as measured in the recording.
    public static let recorded = Person(name: "as recorded", miss: 0.12, sway: 0.012, blur: 0.005, tug: 0.08, pinch: 0.1, pinchVaries: 0.04)
    public static let shaky = Person(name: "shaky", miss: 0.2, sway: 0.02, blur: 0.009, tug: 0.12, pinch: 0.14, pinchVaries: 0.04)
    public static let all = [recorded, shaky]
}

/// What the Mac would have been told, on a 1512 by 982 screen.
public struct Trial {
    static let size = 0.17
    static let frame = 1.0 / 30
    var person: Person
    var dice: Dice
    private(set) var gestures = Gestures()
    private var scroller = Scroller(), magnet = Magnet(), follower = Follower()
    private var aimer: Aimer
    var controls: [Target] = []
    private(set) var t = 0.0
    private(set) var pointer: Point
    private(set) var clicks: [(at: Point, count: Int)] = [], menus: [Point] = [], downs: [Point] = [], ups: [Point] = []
    private(set) var scrolled = Point.zero
    private var hand = Point.zero, bent = 0.0 // the hand, and how far the wrist lifts the thumb
    private var tug = Point.zero, share = 0.0, gap = 0.1
    private var hidden = false
    /// When set, the hand takes the guided test instead.
    var test: HandTest?
    var until = Double.infinity // nothing more happens after this

    init(_ person: Person, seed: UInt64) {
        self.person = person
        dice = Dice(seed: seed &* 7919 &+ 13)
        pointer = gestures.place
        aimer = Aimer(miss: person.miss, shake: person.sway, expects: 600, pointer: pointer)
    }

    /// One camera frame. pinch: 0 open, 1 pinched. fold: 1 is a fist.
    mutating func show(fold: Double = 0, lowered: Double = 0) {
        guard t < until else { return }
        t += Self.frame
        var p: [Point] = [
            .init(0, 1), .init(-0.3, 0.8), .init(-0.5, 0.55), .init(-0.62, 0.35), .init(-0.7, 0.2),
            .init(-0.26, 0.05), .init(-0.3, -0.35), .init(-0.33, -0.6), .init(-0.35, -0.8),
            .init(0, 0), .init(0, -0.45), .init(0, -0.74), .init(0, -0.98),
            .init(0.22, 0.07), .init(0.28, -0.33), .init(0.31, -0.6), .init(0.33, -0.82),
            .init(0.42, 0.2), .init(0.53, -0.08), .init(0.59, -0.28), .init(0.64, -0.47),
        ]
        let meet = Point(-0.52, -0.3)
        p[4] += (meet - Point(gap / 2, 0) - p[4]) * share
        p[8] += (meet + Point(gap / 2, 0) - p[8]) * share
        for i in [3, 4, 7, 8] { p[i].y -= bent } // the joints below the tips go along, as recorded
        for (tip, home) in [(8, Point(-0.2, 0.4)), (12, Point(0, 0.4)), (16, Point(0.18, 0.44)), (20, Point(0.3, 0.5)), (4, Point(-0.26, 0.3))] { p[tip] += (home - p[tip]) * fold }
        let middle = (p[5] + p[9] + p[13] + p[17]) / 4
        // The whole hand goes along a little when the wrist bends.
        let place = Point(0.6, 0.4 + lowered) + (hand + tug - Point(0, bent * 0.4)) * Self.size
        let points = p.map { q in
            place + (Point(q.x, q.y * (1 - lowered * 1.5)) - middle + Point(dice.bell(person.blur), dice.bell(person.blur))) * Self.size
        }
        // Fingers that touch hide each other, for several frames at a time.
        hidden = share > 0.5 && dice.roll() < (hidden ? 0.7 : 0.12)
        var sure = [Double](repeating: 1, count: 21)
        // The thumb is in front, so it is hidden far less.
        if hidden { for i in dice.roll() < 0.25 ? [3, 4, 7, 8, 11, 12] : [7, 8, 11, 12] { sure[i] = 0.1 } }
        let seen = dice.roll() < 0.01 ? nil : follower.follow(points, sure: sure, at: t)
        if test != nil {
            test!.see(seen, Sighting(points: points, sure: sure), at: t)
            for i in 1...4 { test!.tick(at: t + Double(i) / 120) }
            pointer = test!.pointer
            return
        }
        gestures.isCoasting = scroller.isCoasting
        for action in gestures.update(seen, at: t) { obey(action) }
        for step in scroller.tick(after: Self.frame) { scrolled += step.by }
    }

    private mutating func obey(_ action: Action) {
        func snapped(_ p: Point) -> Point { magnet.pull(p, to: controls, isChoosing: gestures.isChoosing) }
        switch action {
        case .appear, .vanish: magnet.reset()
        case .move(let p), .grab(let p): pointer = snapped(p)
        case .click(let p, let count): pointer = snapped(p); clicks.append((pointer, count))
        case .secondaryClick(let p): pointer = snapped(p); menus.append(pointer)
        case .press(let p): pointer = snapped(p); downs.append(pointer)
        case .drag(let p): magnet.reset(); pointer = p
        case .release(let p): pointer = p; ups.append(p)
        case .scroll(let by): scroller.follow(by)
        case .stopPage: _ = scroller.stop()
        case .endScroll(let speed): scroller.letGo(at: speed)
        }
    }

    mutating func arrive() { for _ in 0..<20 { rest(1) } }
    mutating func rest(_ frames: Int, fold: Double = 0) {
        for _ in 0..<frames {
            hand = aimer.step(to: pointer, size: Point(1e6, 1e6), pointer: pointer, &dice).0
            show(fold: fold)
        }
    }

    /// Goes to a place on screen by eye, until the pointer looks right.
    mutating func go(to goal: Point, size: Point) {
        aimer.next(target: goal)
        for _ in 0..<240 {
            let (at, done) = aimer.step(to: goal, size: size, pointer: pointer, &dice)
            hand = at
            show()
            if done { return }
        }
    }

    /// The hand starts to move about 0.13 s before the fingers meet, and stops 0.1 s after.
    mutating func close() {
        let to = Point(-0.6 + dice.bell(0.4), 0.8 + dice.bell(0.3)) * person.tug
        gap = max(0.02, person.pinch + dice.bell(person.pinchVaries))
        for (s, pull) in [(0.05, 0.15), (0.12, 0.3), (0.45, 0.5), (1.0, 0.75), (1.0, 0.9), (1.0, 1.0)] {
            share = s
            tug = to * pull
            rest(1)
        }
    }
    mutating func open() {
        for s in [0.6, 0.25, 0.0] {
            (share, tug) = (s, tug * 0.5)
            rest(1)
        }
        tug = .zero
    }
    mutating func bend(_ by: Double, frames: Int) {
        for _ in 0..<frames {
            bent += by / Double(frames)
            show()
        }
    }
    mutating func lower() {
        for i in 1...16 { show(fold: min(1, Double(i) / 9), lowered: 0.6 * Double(i) / 16) }
        for _ in 0..<20 { show(fold: 1, lowered: 0.6) }
    }
}

public enum Task: String, CaseIterable, Sendable {
    case click = "click a 60 x 28 button"
    case small = "click a 24 x 24 button"
    case bare = "click a 28 x 28 spot, no snapping"
    case double = "double-click an icon"
    case long = "a slow click, held for half a second"
    case scroll = "scroll a page with the wrist"
    case flick = "flick a page, then stop it"
    case drag = "hold, then drag to within 30 points"
    case menu = "hold, then let go for a right-click"
    case fist = "make a fist, no clicks"
    case lower = "put the hand down, no clicks"
    case rest = "point at nothing for 10 seconds, no clicks"

    /// Runs it once. Returns nil if it went right, or else what went wrong.
    func attempt(_ person: Person, seed: UInt64) -> String? {
        var dice = Dice(seed: seed)
        func spot() -> Point { Point(120 + dice.roll() * 1270, 90 + dice.roll() * 800) }
        var x = Trial(person, seed: seed)
        let goal = spot()
        let size = self == .small ? Point(24, 24) : self == .bare ? Point(28, 28) : self == .double || self == .drag ? Point(64, 64) : Point(60, 28)
        func box(_ c: Point) -> Box { Box(x: c.x - size.x / 2, y: c.y - size.y / 2, width: size.x, height: size.y) }
        if self != .bare, self != .drag {
            // The button wanted, with others beside it as in a toolbar.
            x.controls = [-1, 0, 1].map { Target(box: box(goal + Point(Double($0) * (size.x + 8), 0))) }
        }
        func on(_ p: Point) -> Bool { box(goal).distance(to: p) == 0 }
        x.arrive()
        x.go(to: goal, size: size)
        var stray: String? { !x.clicks.isEmpty ? "stray click" : !x.menus.isEmpty ? "stray right-click" : !x.downs.isEmpty ? "stray drag" : nil }
        switch self {
        case .click, .small, .bare, .long:
            x.close(); x.rest(self == .long ? 9 : 2); x.open(); x.rest(6)
            guard let c = x.clicks.first else { return !x.menus.isEmpty ? "right-clicked instead" : x.scrolled != .zero ? "scrolled instead" : "pinch not seen" }
            return !on(c.at) ? "clicked beside it" : x.clicks.count > 1 ? "clicked twice" : nil
        case .double:
            for _ in 0..<2 { x.close(); x.open() }
            x.rest(6)
            guard x.clicks.count == 2 else { return x.clicks.count < 2 ? "pinch not seen" : "too many clicks" }
            return !on(x.clicks[0].at) ? "clicked beside it" : x.clicks[1].count != 2 ? "two single clicks" : nil
        case .scroll:
            x.close(); x.bend(1.0, frames: 22); x.rest(3)
            let far = x.scrolled.y
            x.open(); x.rest(20)
            return stray ?? (far > -350 ? "barely scrolled" : abs(x.scrolled.x) > 5 ? "went sideways" : nil)
        case .flick:
            x.close(); x.bend(0.9, frames: 7); x.open()
            let far = x.scrolled.y
            x.rest(8)
            let after = x.scrolled.y
            guard after < far - 60 else { return stray ?? "did not keep going" }
            x.close(); x.open(); x.rest(3)
            let stopped = x.scrolled.y
            x.rest(15)
            return stray ?? (abs(x.scrolled.y - stopped) > 40 ? "did not stop" : nil)
        case .drag:
            x.close(); x.rest(24)
            let end = spot()
            x.go(to: end, size: Point(40, 40))
            x.open(); x.rest(6)
            guard x.downs.count == 1 else { return x.downs.isEmpty ? (x.clicks.isEmpty ? x.scrolled != .zero ? "scrolled instead" : "nothing picked up" : "clicked instead") : "dropped on the way" }
            guard let up = x.ups.first else { return "never let go" }
            return !on(x.downs[0]) ? "picked up beside it" : apart(up, end) > 30 ? "dropped off target" : nil
        case .menu:
            x.close(); x.rest(26); x.open(); x.rest(4)
            guard let m = x.menus.first else { return x.clicks.isEmpty ? x.scrolled != .zero ? "scrolled instead" : x.downs.isEmpty ? "pinch not seen" : "dragged instead" : "clicked instead" }
            return on(m) ? nil : "clicked beside it"
        case .fist:
            for i in 1...5 { x.rest(1, fold: Double(i) / 5) }
            x.rest(15, fold: 1)
            for i in 1...5 { x.rest(1, fold: 1 - Double(i) / 5) }
            x.rest(8)
            return stray
        case .lower:
            x.lower()
            return stray
        case .rest:
            x.rest(300)
            return stray
        }
    }

    /// The share that goes right, and how often each thing goes wrong.
    public func run(_ person: Person, times: Int = 200) -> (right: Double, wrong: [String: Double]) {
        var wrong: [String: Double] = [:]
        for i in 0..<times { if let why = attempt(person, seed: UInt64(i + 1)) { wrong[why, default: 0] += 1 / Double(times) } }
        return (1 - wrong.values.reduce(0, +), wrong)
    }
}

public func report() {
    print("Going from target to target:")
    for size in [28.0, 60] {
        print("  \(Int(size)) points, first version:  " + pointing(feel: nil, size: size).said)
        print("  \(Int(size)) points, now:            " + pointing(feel: .init(), size: size).said)
    }
    for person in Person.all {
        print("\n\(person.name):")
        for task in Task.allCases {
            let r = task.run(person)
            let why = r.wrong.sorted { $0.value > $1.value }.map { "\($0.key) \(Int(($0.value * 100).rounded()))%" }.joined(separator: ", ")
            print("  " + "\(Int((r.right * 100).rounded()))%".padding(toLength: 6, withPad: " ", startingAt: 0) + task.rawValue.padding(toLength: 46, withPad: " ", startingAt: 0) + why)
        }
    }
}
