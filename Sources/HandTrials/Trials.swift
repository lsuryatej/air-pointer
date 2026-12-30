import AirPointerCore
import Foundation

/// Repeatable chance, so a trial gives the same answer every time.
struct Dice {
    var seed: UInt64
    mutating func roll() -> Double {
        seed &+= 0x9E37_79B9_7F4A_7C15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / 9007199254740992
    }
    mutating func bell(_ spread: Double) -> Double { (-2 * log(1 - roll())).squareRoot() * cos(2 * .pi * roll()) * spread }
}

/// A made-up person whose hand shakes, dips and pinches the way recorded hands do.
public struct Person: Sendable {
    public var name: String
    /// How far each joint is misread from frame to frame, in hand sizes.
    public var shake: Double
    /// How far the knuckles dip as the fingers close, in hand sizes.
    public var dip: Double
    /// Thumb to fingertip when pinched, and how much that varies.
    public var pinch: Double, pinchVaries: Double
    /// The middle finger is partly hidden, so it is read less well.
    public var middlePinch: Double
    public var fit: Fit

    /// Shake, dip and pinches from the recordings.
    public static let recorded = Person(name: "as recorded", shake: 0.0045, dip: 0.06, pinch: 0.16, pinchVaries: 0.05, middlePinch: 0.2, fit: Fit(pinch: 0.3))
    public static let shaky = Person(name: "shaky", shake: 0.009, dip: 0.12, pinch: 0.15, pinchVaries: 0.04, middlePinch: 0.2, fit: Fit(pinch: 0.3))
    public static let all = [recorded, shaky]
}

/// What the Mac would have been told, on a 1512 by 982 screen.
public struct Trial {
    public static let screen = Point(1512, 982)
    static let size = 0.13
    public var person: Person
    var dice: Dice
    public private(set) var gestures: Gestures
    private var magnet = Magnet()
    public var controls: [Target] = []
    public private(set) var t = 0.0
    public private(set) var pointer = Point.zero
    public private(set) var downs: [(at: Point, clicks: Int)] = []
    public private(set) var ups: [Point] = []
    public private(set) var menus: [Point] = []
    public private(set) var scrolled = 0.0
    private var knuckles = Point(0.6, 0.34)
    private var tremor = Point.zero
    private var isDragging = false
    private var hidden = false
    private var follower = Follower()
    private var velocity = Point.zero
    /// How far the hand has gone from where it began, in hand sizes.
    public private(set) var reach = 0.0

    public init(_ person: Person, seed: UInt64) {
        self.person = person
        dice = Dice(seed: seed &* 7919 &+ 13)
        gestures = Gestures(fit: person.fit)
        pointer = gestures.place
    }

    enum Shape { case open, pinch(Gestures.Finger, Double), curled(Double) }

    /// One camera frame.
    mutating func show(_ shape: Shape) {
        t += 1 / 30
        tremor = tremor * 0.9 + Point(dice.bell(0.004), dice.bell(0.004)) // slow sway, in hand sizes
        var p: [Point] = [
            .init(0, 1), .init(-0.3, 0.8), .init(-0.5, 0.55), .init(-0.62, 0.35), .init(-0.7, 0.2),
            .init(-0.26, 0.05), .init(-0.3, -0.35), .init(-0.33, -0.6), .init(-0.35, -0.8),
            .init(0, 0), .init(0, -0.45), .init(0, -0.74), .init(0, -0.98),
            .init(0.22, 0.07), .init(0.28, -0.33), .init(0.31, -0.6), .init(0.33, -0.82),
            .init(0.42, 0.2), .init(0.53, -0.08), .init(0.59, -0.28), .init(0.64, -0.47),
        ]
        var dipped = 0.0
        switch shape {
        case .open: break
        case .pinch(let finger, let share):
            // share: 0 open, 1 pinched. The thumb and the finger meet half way.
            let tip = finger == .index ? 8 : 12
            let gap = (finger == .index ? person.pinch : person.middlePinch) + dice.bell(0.01)
            let meet = finger == .index ? Point(-0.52, -0.3) : Point(-0.3, -0.36)
            p[4] += (meet - Point(gap / 2, 0) - p[4]) * share
            p[tip] += (meet + Point(gap / 2, 0) - p[tip]) * share
            dipped = share * person.dip
        case .curled(let share):
            // Every tip comes down to the palm and the thumb folds over the first finger.
            for (tip, home) in [(8, Point(-0.2, 0.2)), (12, Point(0, 0.2)), (16, Point(0.18, 0.24)), (20, Point(0.34, 0.32)), (4, Point(-0.26, 0.12))] {
                p[tip] += (home - p[tip]) * share
            }
        }
        let middle = (p[5] + p[9] + p[13] + p[17]) / 4
        let points = p.map { q in
            let misread = Point(dice.bell(person.shake), dice.bell(person.shake))
            return knuckles + (q - middle + tremor + Point(0, dipped) + misread) * Self.size
        }
        // Fingers that touch hide each other, for several frames at a time.
        if case .pinch(_, let share) = shape, share > 0.5 { hidden = dice.roll() < (hidden ? 0.8 : 0.12) } else { hidden = false }
        var sure = [Double](repeating: 1, count: 21)
        if hidden { for i in [3, 4, 7, 8, 11, 12] { sure[i] = 0.1 } }
        let hand = dice.roll() < 0.01 ? nil : follower.follow(points, sure: sure, at: t)
        for action in gestures.update(hand, at: t) { obey(action) }
    }

    private mutating func obey(_ action: Action) {
        func place(_ p: Point) -> Point { magnet.pull(p, to: controls, isChoosing: gestures.isChoosing) }
        switch action {
        case .appear, .vanish: magnet.reset()
        case .move(let p): pointer = place(p)
        case .press(let p, let clicks): pointer = place(p); downs.append((pointer, clicks))
        case .drag(let p): magnet.reset(); isDragging = true; pointer = p
        case .release(let p, _): if isDragging { pointer = p }; isDragging = false; ups.append(pointer)
        case .secondaryClick(let p): pointer = place(p); menus.append(pointer)
        case .scroll(let by): magnet.reset(); scrolled += by.y
        }
    }

    public mutating func arrive() { for _ in 0..<20 { show(.open) } }

    /// Goes to a place on screen the way people do, by eye: they see the pointer about
    /// 0.17 seconds late, go fast while it is far and slow down as it gets near.
    mutating func go(to goal: Point, holding shape: Shape = .open, frames: Int = 60) {
        var seen = [Point](repeating: pointer, count: 5)
        for _ in 0..<frames {
            seen.append(pointer)
            let left = goal - seen[seen.count - 5], far = apart(left, .zero)
            // The hand speed that would close the distance in about a third of a second.
            var speed = 0.0
            while speed < 4.5, speed * Gestures.gain(speed) < far * 2.8 { speed += 0.05 }
            if far < 7 { speed = 0 }
            let want = far > 0 ? left / far * speed * (1 + dice.bell(0.12)) : .zero
            velocity += (want - velocity) * 0.45
            nudge(velocity / 30 * Self.size)
            show(shape)
        }
        velocity = .zero
    }

    mutating func nudge(_ by: Point) {
        knuckles += by
        reach = max(reach, apart(knuckles, Point(0.6, 0.34)) / Self.size)
    }
    mutating func press(_ finger: Gestures.Finger, hold: Int = 3) {
        person.pinch = max(0.02, person.pinch + dice.bell(person.pinchVaries))
        for s in [0.3, 0.7, 1.0] { show(.pinch(finger, s)) }
        for _ in 0..<hold { show(.pinch(finger, 1)) }
    }
    mutating func open(_ finger: Gestures.Finger, rest: Int = 6) {
        for s in [0.6, 0.2] { show(.pinch(finger, s)) }
        for _ in 0..<rest { show(.open) }
    }
}

public enum Task: String, CaseIterable, Sendable {
    case click = "click a 60 x 28 button"
    case small = "click a 24 x 24 button"
    case bare = "click a 24 x 24 spot, no snapping"
    case double = "double-click an icon"
    case drag = "drag to within 30 points"
    case scroll = "scroll a page, no clicks"
    case menu = "right-click a 60 x 28 item"
    case cross = "cross the whole screen in 1.5 s"
    case lower = "put the hand down, no clicks"
    case rest = "hold still for 5 seconds, no clicks"

    /// Runs it once. Returns nil if it went right, or else what went wrong.
    func attempt(_ person: Person, seed: UInt64) -> String? {
        var dice = Dice(seed: seed)
        func spot() -> Point { Point(120 + dice.roll() * 1270, 90 + dice.roll() * 800) }
        var x = Trial(person, seed: seed)
        let goal = spot()
        let size = self == .small || self == .bare ? Point(24, 24) : self == .double ? Point(64, 64) : Point(60, 28)
        func box(_ c: Point) -> Box { Box(x: c.x - size.x / 2, y: c.y - size.y / 2, width: size.x, height: size.y) }
        if self != .bare, self != .drag {
            // The button wanted, with others beside it as in a toolbar.
            x.controls = [-1, 0, 1].map { Target(box: box(goal + Point(Double($0) * (size.x + 8), 0))) }
        }
        func on(_ p: Point) -> Bool { box(goal).distance(to: p) == 0 }
        x.arrive()
        switch self {
        case .click, .small, .bare:
            x.go(to: goal)
            x.press(.index)
            x.open(.index)
            guard let d = x.downs.first else { return "pinch not seen" }
            return !on(d.at) ? "clicked beside it" : x.downs.count > 1 ? "clicked twice" : x.ups.count != 1 ? "never let go" : nil
        case .double:
            x.go(to: goal)
            x.press(.index, hold: 1); x.open(.index, rest: 2)
            x.press(.index, hold: 1); x.open(.index)
            guard x.downs.count == 2 else { return x.downs.count < 2 ? "pinch not seen" : "too many clicks" }
            return !on(x.downs[0].at) ? "clicked beside it" : x.downs[1].clicks != 2 ? "two single clicks" : nil
        case .drag:
            x.go(to: goal)
            x.press(.index)
            let end = spot()
            x.go(to: end, holding: .pinch(.index, 1))
            x.open(.index)
            guard x.downs.count == 1 else { return x.downs.isEmpty ? "pinch not seen" : "dropped on the way" }
            guard let up = x.ups.first else { return "never let go" }
            return apart(up, end) > 30 ? "dropped off target" : nil
        case .scroll:
            x.go(to: goal)
            x.press(.middle)
            for _ in 0..<14 {
                x.nudge(Point(0, -0.004))
                x.show(.pinch(.middle, 1))
            }
            x.open(.middle, rest: 20)
            return !x.downs.isEmpty ? "clicked instead" : !x.menus.isEmpty ? "right-clicked instead" : x.scrolled > -80 ? "barely scrolled" : nil
        case .menu:
            x.go(to: goal)
            x.press(.middle)
            x.open(.middle)
            guard let m = x.menus.first else { return x.downs.isEmpty ? (x.scrolled != 0 ? "scrolled instead" : "pinch not seen") : "clicked instead" }
            return on(m) ? nil : "clicked beside it"
        case .cross:
            x.controls = []
            x.go(to: Point(30, goal.y), frames: 90)
            let far = Point(1480, 982 - goal.y)
            x.go(to: far, frames: 45)
            return apart(x.pointer, far) < 40 ? x.reach > 3 ? "had to reach too far" : nil : "not there yet"
        case .lower:
            x.go(to: goal)
            for i in 1...15 {
                x.nudge(Point(0, 0.02))
                x.show(.curled(min(1, Double(i) / 8)))
            }
            for _ in 0..<20 { x.show(.curled(1)) }
            return x.downs.isEmpty && x.menus.isEmpty ? nil : "stray click"
        case .rest:
            x.go(to: goal, frames: 150)
            return x.downs.isEmpty && x.menus.isEmpty ? nil : "stray click"
        }
    }

    /// The share that goes right, and how often each thing goes wrong.
    public func run(_ person: Person, times: Int = 200) -> (right: Double, wrong: [String: Double]) {
        var wrong: [String: Double] = [:]
        for i in 0..<times { if let why = attempt(person, seed: UInt64(i + 1)) { wrong[why, default: 0] += 1 / Double(times) } }
        return (1 - wrong.values.reduce(0, +), wrong)
    }
}

/// How far the pointer strays while the hand is held as still as it can be, in points.
public func wobble(_ person: Person) -> (typical: Double, worst: Double) {
    var x = Trial(person, seed: 5)
    x.arrive()
    var places: [Point] = []
    for _ in 0..<600 { x.show(.open); places.append(x.pointer) }
    let middle = places.reduce(.zero, +) / Double(places.count)
    let far = places.map { apart($0, middle) }.sorted()
    return (far[300], far[570])
}

public func report() {
    for person in Person.all {
        let w = wobble(person)
        print("\n\(person.name): held still, the pointer strays \(Int(w.typical)) points, \(Int(w.worst)) at worst")
        for task in Task.allCases {
            let r = task.run(person)
            let why = r.wrong.sorted { $0.value > $1.value }.map { "\($0.key) \(Int(($0.value * 100).rounded()))%" }.joined(separator: ", ")
            print("  " + "\(Int((r.right * 100).rounded()))%".padding(toLength: 6, withPad: " ", startingAt: 0) + task.rawValue.padding(toLength: 38, withPad: " ", startingAt: 0) + why)
        }
    }
}
