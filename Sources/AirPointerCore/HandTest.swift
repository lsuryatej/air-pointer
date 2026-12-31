import Foundation

/// A guided test: the same small jobs in front of the body and in open space. It knows what
/// was asked at every moment, so what the app made of it can be marked right or wrong. The
/// pointer in it is a drawing. Nothing on the Mac moves.
public struct HandTest: Sendable {
    public enum Place: String, Codable, Sendable, CaseIterable { case body, open }
    public enum Job: String, Codable, Sendable, CaseIterable { case pinch, flat, turned, clicks, clicksAgain, buttons, scroll, drag, read, away }

    public struct Part: Codable, Equatable, Sendable {
        public var place: Place, job: Job
        /// Which speed curve moves the pointer. People are not told.
        public var curve: Steering.Feel.Curve
        public var name: String { "\(place.rawValue)-\(job.rawValue)" }
        /// Pinching when told to, without a pointer.
        public var isCued: Bool { [.pinch, .flat, .turned].contains(job) }
        /// Nothing should happen at all.
        public var isQuiet: Bool { job == .read || job == .away }
    }

    /// Both curves come first once, so getting used to it favours neither.
    public static let parts: [Part] = Place.allCases.flatMap { place in
        Job.allCases.map { Part(place: place, job: $0, curve: ($0 == .clicks) == (place == .open) && ($0 == .clicks || $0 == .clicksAgain) ? .arc : .eased) }
    }

    public struct Goal: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case click, double, menu, scroll, drag }
        public var kind: Kind
        public var box: Box
        /// Where to drag it.
        public var to: Box?
        /// How far the page is from where it should be, at first.
        public var away = 0.0
        public var began = 0.0
        public var ended: Double?
        public var isDone = false
    }

    public struct Event: Codable, Equatable, Sendable {
        public var t: Double, kind: String, x: Double, y: Double
        /// The goal at the time, or -1 between two.
        public var goal: Int
    }

    public struct Frame: Codable, Sendable {
        public var t: Double
        /// Apple's x, y and sureness for each joint, and Google's x and y. Empty when it found none.
        public var joints: [Double], closer: [Double]
        public var pointer: [Double]
        public var touch: String
        /// Whether the fingers were asked to touch, when they were told what to do.
        public var asked: Bool?
        /// Seconds since that was last changed.
        public var since: Double?
    }

    /// One part as it is saved.
    public struct Take: Codable, Sendable {
        public var version = 1
        public var part: Part
        public var width: Double, height: Double
        public var frames: [Frame] = [], goals: [Goal] = [], events: [Event] = []
        public var answers: [String: [String]] = [:]
        /// When each picture in the film was taken, on the same clock.
        public var pictures: [Double] = []
    }

    static let turn = 1.4 // seconds each open and each closed hand is asked for
    static let turns = 12
    /// After this many the hand is asked to move about as well.
    public static let steadyTurns = 6
    static let quiet = 20.0
    static let patience: [Goal.Kind: Double] = [.click: 9, .double: 10, .menu: 11, .scroll: 20, .drag: 16]
    static let gap = 80.0 // points; the line on the page has to stop within a gap this high
    static let still = 0.5 // seconds the page has to stay there
    static let ready = 0.5 // seconds a hand has to be seen before it begins
    static let wait = 12.0 // begins without one after this: not being seen is worth knowing

    public let part: Part
    public let area: Box
    public private(set) var take: Take
    public private(set) var hand: Hand?
    public private(set) var hasBegun = false, isOver = false
    public private(set) var goal: Int?
    /// How far the page has moved, in points.
    public private(set) var page = 0.0
    /// What is being dragged is this far from where it lay.
    public private(set) var carried: Point?
    /// How closed the fingers should be, 0 to 1, for drawing.
    public private(set) var cue = 0.0
    public private(set) var asked = false
    public private(set) var halo = Halo()
    public var pointer: Point { glide.place }
    public var gestures: Gestures
    public var touch: Gestures.Touch { gestures.touch }
    /// Where to point while reading.
    public private(set) var reading = Point.zero
    /// Counts up through what is asked for while the hand is busy elsewhere.
    public private(set) var step = 0
    public private(set) var share = 0.0

    private var magnet = Magnet(), scroller = Scroller(), glide: Glide
    private var opened: Double? // when it was put on screen
    private var seenSince: Double?
    private var began = 0.0, turned = 0.0, next = 0.0, last: Double?
    private var isScrolling = false
    private var arrived: Double? // when the page got to where it should be

    public init(_ part: Part, area: Box, fit: Fit = Fit(), seed: UInt64 = 1) {
        (self.part, self.area) = (part, area)
        var feel = Steering.Feel()
        if part.curve == .arc { feel = .trackpad }
        gestures = Gestures(fit: fit, area: area, feel: feel)
        glide = Glide(at: area.middle)
        take = Take(part: part, width: area.width, height: area.height)
        var dice = Dice(seed: seed &* 7919 &+ UInt64(Job.allCases.firstIndex(of: part.job)!) &+ (part.place == .open ? 100 : 0))
        take.goals = Self.goals(part, area, &dice)
        reading = Self.word(0, area)
    }

    static func goals(_ part: Part, _ area: Box, _ dice: inout Dice) -> [Goal] {
        let field = Box(x: area.x + 90, y: area.y + 70, width: area.width - 180, height: area.height - 140)
        func box(_ w: Double, _ h: Double, near old: Point?) -> Box {
            // Never right where the pointer already is.
            var p = Point.zero
            for _ in 0..<20 {
                p = Point(field.x + dice.roll() * field.width, field.y + dice.roll() * field.height)
                if old.map({ apart($0, p) > 180 }) ?? true { break }
            }
            return Box(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
        }
        func each(_ sizes: [(Goal.Kind, Double, Double)]) -> [Goal] {
            var old: Point? = area.middle
            return sizes.map { kind, w, h in
                let b = box(w, h, near: old)
                old = b.middle
                return Goal(kind: kind, box: b)
            }
        }
        switch part.job {
        case .clicks, .clicksAgain:
            return each([(120, 32), (60, 28), (28, 28), (60, 28), (24, 24), (44, 44), (90, 28), (24, 24), (60, 28), (28, 28)].map { (.click, $0.0, $0.1) })
        case .buttons:
            return each([(.double, 72, 72), (.menu, 72, 72), (.menu, 60, 28), (.double, 60, 60), (.menu, 72, 72), (.double, 60, 60)])
        case .scroll:
            return [-600, -1500, 900, 1700].map { Goal(kind: .scroll, box: Box(x: area.middle.x - 280, y: area.middle.y - gap / 2, width: 560, height: gap), away: $0) }
        case .drag:
            return (0..<4).map { _ in
                let from = box(72, 72, near: area.middle)
                return Goal(kind: .drag, box: from, to: box(120, 120, near: from.middle))
            }
        case .pinch, .flat, .turned, .read, .away: return []
        }
    }

    static let words = 24
    /// Four lines of six words, read in order.
    public static func word(_ i: Int, _ area: Box) -> Point {
        Point(area.middle.x + (Double(i % 6) - 2.5) * 110, area.middle.y + (Double(i / 6) - 1.5) * 56)
    }

    public var targets: [Target] {
        guard let g = goal.map({ take.goals[$0] }), g.kind != .scroll else { return [] }
        guard g.kind != .drag else { return carried == nil ? [Target(box: g.box)] : [] }
        // Others beside it, as in a toolbar.
        return [0, -1, 1].map { Target(box: Box(x: g.box.x + $0 * (g.box.width + 8), y: g.box.y, width: g.box.width, height: g.box.height)) }
    }

    /// One look of the camera.
    public mutating func see(_ hand: Hand?, _ seen: Sighting = Sighting(), at t: Double) {
        guard !isOver else { return }
        self.hand = hand
        if opened == nil { opened = t }
        if !hasBegun {
            seenSince = hand == nil ? nil : seenSince ?? t
            guard t - (seenSince ?? t) >= Self.ready || t - opened! > Self.wait else { return }
            hasBegun = true
            (began, turned, next) = (t, t, t + 0.6)
        }
        if !part.isCued {
            gestures.isCoasting = scroller.isCoasting
            for action in gestures.update(hand, at: t) { obey(action, t) }
        } else {
            // Watched all the same, to know what the app would have done.
            for action in gestures.update(hand, at: t) { note(action, t) }
        }
        func short(_ v: Double) -> Double { (v * 10000).rounded() / 10000 }
        take.frames.append(Frame(
            t: t, joints: zip(seen.points, seen.sure).flatMap { [short($0.x), short($0.y), short($1)] }, closer: seen.closer.flatMap { [short($0.x), short($0.y)] },
            pointer: [short(pointer.x), short(pointer.y)], touch: "\(gestures.touch)", asked: part.isCued ? asked : nil, since: part.isCued ? short(t - turned) : nil
        ))
    }

    /// Once for every picture the screen shows.
    public mutating func tick(at t: Double, isCalm: Bool = false) {
        let dt = min(0.1, t - (last ?? t))
        last = t
        guard hasBegun, !isOver, dt > 0 else { return }
        for step in scroller.tick(after: dt) { page += step.by.y }
        _ = glide.step(to: t, after: dt)
        let caught = magnet.caught.flatMap { $0.free ? nil : $0.box }
        halo.step(place: pointer, target: caught, closeness: gestures.closeness, touch: touch, isSideways: gestures.isSideways, after: dt, isCalm: isCalm)

        if part.isCued {
            let i = Int((t - began) / Self.turn)
            share = min(1, (t - began) / (Self.turn * Double(Self.turns + 1)))
            if i > Self.turns { return end(t) }
            step = i
            // Opens first, then closes and opens in turn.
            if (i % 2 == 1) != asked { (asked, turned) = (!asked, began + Double(i) * Self.turn) }
            cue += ((asked ? 1 : 0) - cue) * (1 - exp(-dt / 0.06))
        } else if part.isQuiet {
            share = min(1, (t - began) / Self.quiet)
            if share == 1 { return end(t) }
            step = Int(share * (part.job == .read ? Double(Self.words) : 5))
            reading = Self.word(step, area)
        } else {
            share = Double(take.goals.count(where: { $0.ended != nil })) / Double(take.goals.count)
            lead(t)
        }
    }

    /// Gives the next job, and takes it away once it is done or has taken too long.
    private mutating func lead(_ t: Double) {
        guard let i = goal else {
            guard t >= next else { return }
            guard let i = take.goals.firstIndex(where: { $0.ended == nil }) else { return end(t) }
            goal = i
            take.goals[i].began = t
            magnet.reset()
            if take.goals[i].kind == .scroll {
                (page, arrived) = (0, nil)
                _ = scroller.stop()
            }
            return
        }
        let g = take.goals[i]
        if g.kind == .scroll {
            let isThere = abs(page - g.away) < Self.gap / 2 && !scroller.isCoasting && touch != .scrolling
            arrived = isThere ? arrived ?? t : nil
            if let arrived, t - arrived > Self.still { return finish(t, true) }
        }
        // Nothing is taken out of a hand that holds it.
        if t - g.began > Self.patience[g.kind]!, touch != .dragging || t - g.began > 2 * Self.patience[g.kind]! { finish(t, false) }
    }

    private mutating func finish(_ t: Double, _ isDone: Bool) {
        guard let i = goal else { return }
        (take.goals[i].ended, take.goals[i].isDone) = (t, isDone)
        (goal, carried, next) = (nil, nil, t + 0.6)
        magnet.reset()
    }

    private mutating func end(_ t: Double) {
        _ = gestures.cancel()
        (isOver, share, goal) = (true, 1, nil)
    }

    private mutating func note(_ kind: String, _ p: Point, _ t: Double) {
        take.events.append(Event(t: t, kind: kind, x: p.x.rounded(), y: p.y.rounded(), goal: goal ?? -1))
    }

    private mutating func note(_ action: Action, _ t: Double) {
        switch action {
        case .appear: note("appear", pointer, t)
        case .vanish:
            isScrolling = false
            note("vanish", pointer, t)
        case .click(let p, let clicks): note(clicks > 1 ? "double" : "click", p, t)
        case .secondaryClick(let p): note("menu", p, t)
        case .grab(let p): note("grab", p, t)
        case .press(let p): note("press", p, t)
        case .release(let p): note("release", p, t)
        case .scroll:
            if !isScrolling { note("scroll", pointer, t) }
            isScrolling = true
        case .endScroll(let speed):
            isScrolling = false
            note("endScroll", speed, t)
        case .stopPage: note("stop", pointer, t)
        case .move, .drag: break
        }
    }

    private mutating func obey(_ action: Action, _ t: Double) {
        let g = goal.map { take.goals[$0] }
        func snapped(_ p: Point) -> Point { magnet.pull(p, to: targets, isChoosing: gestures.isChoosing) }
        func isOn(_ p: Point) -> Bool { g.map { $0.box.distance(to: p) == 0 } ?? false }
        switch action {
        case .appear:
            magnet.reset()
            note(action, t)
        case .vanish:
            _ = scroller.stop()
            carried = nil
            note(action, t)
        case .move(let p):
            let q = snapped(p)
            glide.aim(at: q, leads: magnet.caught == nil, time: t)
        case .click(let p, let clicks):
            let q = snapped(p)
            glide.jump(to: q)
            note(.click(q, clicks: clicks), t)
            if isOn(q), g?.kind == .click || g?.kind == .double && clicks == 2 { finish(t, true) }
        case .secondaryClick(let p):
            let q = snapped(p)
            glide.jump(to: q)
            note(.secondaryClick(q), t)
            if isOn(q), g?.kind == .menu { finish(t, true) }
        case .grab(let p):
            let q = snapped(p)
            gestures.place = q
            magnet.reset()
            note(.grab(q), t)
        case .press(let p):
            glide.jump(to: p)
            note(action, t)
            if g?.kind == .drag, isOn(p) { carried = .zero }
        case .drag(let p):
            glide.aim(at: p, time: t)
        case .release(let p):
            glide.jump(to: p)
            note(action, t)
            let isThere = carried != nil && g?.to.map { $0.distance(to: p) == 0 } ?? false
            carried = nil
            if isThere { finish(t, true) }
        case .scroll(let by):
            note(action, t)
            scroller.follow(by)
        case .endScroll(let speed):
            note(action, t)
            scroller.letGo(at: speed)
        case .stopPage:
            note(action, t)
            _ = scroller.stop()
        }
    }

    /// Where the thing being dragged is now.
    public func moved(_ g: Goal) -> Box {
        guard carried != nil else { return g.box }
        return Box(x: pointer.x - g.box.width / 2, y: pointer.y - g.box.height / 2, width: g.box.width, height: g.box.height)
    }
}

/// What a saved part says.
public struct Marks: Sendable {
    public var asked = 0, done = 0
    /// Seconds each took, of those that were done.
    public var times: [Double] = []
    /// Things that happened though nobody asked for them, by what they were.
    public var strays: [String: Int] = [:]
    /// The right thing, but not on the target.
    public var beside = 0
    /// Of the pictures in which the fingers had been told what to do for a while: how many
    /// were taken for the wrong one.
    public var missed = 0.0, imagined = 0.0
    public var unseen = 0.0 // share of pictures without a hand
    public var minutes = 0.0

    public init(_ take: HandTest.Take) {
        let frames = take.frames
        unseen = frames.isEmpty ? 1 : Double(frames.count(where: { $0.joints.isEmpty && $0.closer.isEmpty })) / Double(frames.count)
        minutes = ((frames.last?.t ?? 0) - (frames.first?.t ?? 0)) / 60
        if take.part.isCued {
            // People take a moment to follow.
            let sure = frames.filter { ($0.since ?? 0) > 0.6 }
            let closed = sure.filter { $0.asked == true }, open = sure.filter { $0.asked == false }
            func isTouching(_ f: HandTest.Frame) -> Bool { f.touch != "none" }
            missed = closed.isEmpty ? 0 : Double(closed.count(where: { !isTouching($0) })) / Double(closed.count)
            imagined = open.isEmpty ? 0 : Double(open.count(where: isTouching)) / Double(open.count)
            return
        }
        (asked, done) = (take.goals.count, take.goals.count(where: \.isDone))
        times = take.goals.filter(\.isDone).map { $0.ended! - $0.began }
        let fits: [HandTest.Goal.Kind: Set<String>] = [.click: ["click"], .double: ["click", "double"], .menu: ["grab", "menu"], .scroll: ["scroll"], .drag: ["grab", "press"]]
        for e in take.events where ["click", "double", "menu", "grab", "press", "scroll"].contains(e.kind) {
            let g = e.goal >= 0 ? take.goals[e.goal] : nil
            guard let g, fits[g.kind]!.contains(e.kind) else {
                strays[e.kind, default: 0] += 1
                continue
            }
            if g.kind != .scroll, g.box.distance(to: Point(e.x, e.y)) > 1 { beside += 1 }
        }
    }
}
