import Foundation
import Testing
@testable import AirPointerCore

/// An upright open hand of size 0.14 whose knuckles sit at `at`.
func hand(at: Point, index: Double = 0.9, middle: Double = 1.1, size: Double = 0.14) -> Hand {
    let shape: [(Double, Double)] = [
        (0, 1), (-0.3, 0.8), (-0.5, 0.55), (-0.62, 0.35), (-0.7, 0.2),
        (-0.26, 0.05), (-0.3, -0.35), (-0.33, -0.6), (-0.35, -0.8),
        (0, 0), (0, -0.45), (0, -0.74), (0, -0.98),
        (0.22, 0.07), (0.28, -0.33), (0.31, -0.6), (0.33, -0.82),
        (0.42, 0.2), (0.53, -0.08), (0.59, -0.28), (0.64, -0.47),
    ]
    var points = shape.map { Point($0.0, $0.1) * size }
    let thumb = points[4]
    if index < 0.8 { points[8] = thumb + Point(index * size, 0) }
    if middle < 0.8 { points[12] = thumb + Point(0, -middle * size) }
    let anchor = (points[5] + points[9] + points[13] + points[17]) / 4
    return Hand(points: points.map { $0 - anchor + at })!
}

/// Feeds frames at 30 a second and collects what happens.
struct Player {
    var gestures = Gestures()
    var t = 0.0
    var log: [Action] = []
    mutating func show(_ h: Hand?, frames: Int = 1) {
        for _ in 0..<frames {
            t += 1 / 30
            log += gestures.update(h, at: t)
        }
    }
    mutating func sweep(from: Point, by: Point, frames: Int, index: Double = 0.9, middle: Double = 1.1) {
        for i in 1...frames { show(hand(at: from + by * (Double(i) / Double(frames)), index: index, middle: middle)) }
    }
    /// Everything but plain movement.
    var acts: [Action] {
        log.filter {
            switch $0 {
            case .move, .drag, .scroll: false
            default: true
            }
        }
    }
    var clicks: [Int] { log.compactMap { if case .click(_, let n) = $0 { n } else { nil } } }
    var scrolled: Point { log.reduce(.zero) { if case .scroll(let by) = $1 { $0 + by } else { $0 } } }
    func has(_ what: (Action) -> Bool) -> Bool { log.contains(where: what) }
}
let centre = Point(0.5, 0.24)

@Test func anOpenHandAppearsAfterAMomentAndSteers() {
    var p = Player()
    p.show(hand(at: centre), frames: 5)
    #expect(p.log.isEmpty)
    p.show(hand(at: centre), frames: 10)
    #expect(p.log.first == .appear)
}

/// The complaint was that it was too sensitive: one movement could go 6 times further than another.
@Test func theSameMovementGoesNearlyAsFarAtAnySpeed() {
    func far(_ frames: Int) -> Double {
        var s = Steering(area: Box(x: 0, y: 0, width: 1512, height: 982)), place = Point(200, 500), t = 0.0
        s.settle(.zero, at: 0)
        for i in 1...(frames + 15) {
            t += 1 / 30
            place = s.move(Point(min(1, Double(i) / Double(frames)), 0), from: place, at: t)
        }
        return place.x - 200
    }
    let slow = far(150), quick = far(6)
    #expect(slow > 220 && slow < 360, "slow is for fine work: \(slow)")
    #expect(quick > 500 && quick < 800, "quick crosses the screen in two sweeps: \(quick)")
}

@Test func handAndPointerDoNotDriftApart() {
    var s = Steering(area: Box(x: 0, y: 0, width: 1512, height: 982)), place = Point(756, 491), t = 0.0
    func go(_ from: Double, _ to: Double, _ frames: Int) {
        for i in 1...frames {
            t += 1 / 30
            place = s.move(Point(from + (to - from) * Double(i) / Double(frames), 0), from: place, at: t)
        }
    }
    s.settle(.zero, at: 0)
    // Slowly out and quickly back, over and over, would walk away with a plain speed curve.
    for _ in 0..<12 { go(0, 0.6, 50); go(0.6, 0, 8) }
    #expect(abs(place.x - 756) < 320, "\(place.x)")
}

@Test func aHandThatLooksSmallerDoesNotShoveThePointer() {
    var p = Player()
    p.show(hand(at: centre), frames: 120)
    let from = p.gestures.place
    for i in 0..<120 { p.show(hand(at: centre, size: 0.14 - 0.03 * min(1, Double(i) / 30))) }
    #expect(apart(p.gestures.place, from) < 4)
}

@Test func aTapClicksOnceWhereItPointedEvenIfTheHandIsTugged() {
    var p = Player()
    p.show(hand(at: centre), frames: 30)
    let aimed = p.gestures.place
    p.show(hand(at: centre + Point(0.002, 0.004), index: 0.6))
    p.show(hand(at: centre + Point(0.005, 0.009), index: 0.1), frames: 5)
    #expect(p.clicks.isEmpty, "nothing is sent until it is certain what the pinch is")
    p.show(hand(at: centre), frames: 5)
    #expect(p.clicks == [1])
    for case .click(let at, _) in p.log { #expect(apart(at, aimed) < 3) }
}

@Test func eitherFingerWillDo() {
    var p = Player()
    p.show(hand(at: centre), frames: 30)
    p.show(hand(at: centre, middle: 0.1), frames: 5)
    p.show(hand(at: centre), frames: 5)
    #expect(p.clicks == [1])
}

@Test func twoQuickTapsAreADoubleClick() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    for _ in 0..<2 {
        p.show(hand(at: centre, index: 0.1), frames: 4)
        p.show(hand(at: centre), frames: 4)
    }
    #expect(p.clicks == [1, 2])
}

@Test func oneOpenFrameDoesNotLetGo() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.1), frames: 5)
    p.show(hand(at: centre))
    p.show(hand(at: centre, index: 0.1), frames: 5)
    #expect(p.gestures.touch == .touching && p.clicks.isEmpty)
}

@Test func pinchAndMoveScrollsOneWayAndNeverClicks() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    let from = p.gestures.place
    p.show(hand(at: centre, index: 0.1), frames: 4)
    p.sweep(from: centre, by: Point(0.01, -0.12), frames: 12, index: 0.1)
    #expect(p.scrolled.y < -350 && p.scrolled.x == 0, "\(p.scrolled)")
    p.show(hand(at: centre + Point(0.01, -0.12)), frames: 6)
    #expect(p.has { if case .endScroll(let v) = $0 { v.y < -800 } else { false } })
    #expect(p.clicks.isEmpty && apart(p.gestures.place, from) < 1, "the pointer waits where it was")
}

@Test func aPinchStopsAMovingPageInsteadOfClicking() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.gestures.isCoasting = true
    p.show(hand(at: centre, index: 0.1), frames: 5)
    p.show(hand(at: centre), frames: 5)
    #expect(p.has { $0 == .stopPage } && p.clicks.isEmpty)
}

@Test func holdingStillPicksUpAndMovingDrags() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.1), frames: 26)
    #expect(p.gestures.touch == .holding)
    let from = p.gestures.place
    p.sweep(from: centre, by: Point(0.1, 0), frames: 15, index: 0.1)
    #expect(p.gestures.place.x > from.x + 200)
    p.show(hand(at: centre + Point(0.1, 0)), frames: 6)
    let names = p.acts.map { String("\($0)".prefix { $0 != "(" }) }
    #expect(names == ["appear", "grab", "press", "release"], "\(names)")
}

@Test func holdingStillAndLettingGoIsASecondaryClick() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.1), frames: 26)
    p.show(hand(at: centre), frames: 5)
    #expect(p.has { if case .secondaryClick = $0 { true } else { false } })
    #expect(p.clicks.isEmpty && !p.has { if case .press = $0 { true } else { false } })
}

@Test func losingTheHandWhileDraggingLetsGo() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.1), frames: 26)
    p.sweep(from: centre, by: Point(0.05, 0), frames: 8, index: 0.1)
    p.show(nil, frames: 5)
    #expect(p.gestures.touch == .dragging, "a short dropout is bridged")
    p.show(nil, frames: 25)
    #expect(p.log.suffix(2).first.map { if case .release = $0 { true } else { false } } == true && p.log.last == .vanish)
}

@Test func aFistDoesNothing() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    let from = p.gestures.place, before = p.acts.count
    var fist = hand(at: centre)
    for (tip, joint) in [(8, 6), (12, 10), (16, 14), (20, 18)] { fist.points[tip] = fist.points[0] + (fist.points[joint] - fist.points[0]) * 0.6 }
    for i in 0..<20 {
        var h = fist
        for j in 0..<21 { h.points[j] += Point(-0.01 * Double(i), 0) }
        p.show(h)
    }
    #expect(p.acts.count == before && apart(p.gestures.place, from) < 12)
}

/// Seen in recordings: the thumb meets a finger on the way to a fist, and something got dragged.
@Test func closingTheHandSlowlyPicksNothingUp() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    let before = p.acts.count
    var closing = hand(at: centre, index: 0.1)
    for (tip, joint) in [(16, 14), (20, 18)] { closing.points[tip] = closing.points[0] + (closing.points[joint] - closing.points[0]) * 0.8 }
    p.show(closing, frames: 40)
    p.show(hand(at: centre), frames: 6)
    #expect(p.acts.count == before, "\(p.acts)")
}

@Test func anotherHandDoesNotTakeThePointerAcrossTheScreen() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    let from = p.gestures.place
    p.show(hand(at: centre - Point(0.4, 0)), frames: 5)
    #expect(p.gestures.place == from)
}

@Test func fingersThatHideEachOtherDoNotLetGo() {
    var follower = Follower(), p = Player()
    let sure = [Double](repeating: 1, count: 21)
    var hidden = sure
    for i in [3, 4, 7, 8, 11, 12] { hidden[i] = 0 }
    for i in 0..<44 {
        let t = Double(i) / 30
        // The hidden tips are reported somewhere silly, as the camera does.
        var points = hand(at: centre, index: i < 20 ? 0.9 : 0.1).points
        if i > 24 && i < 38 { points[8] = .zero }
        p.log += p.gestures.update(follower.follow(points, sure: i > 24 && i < 38 ? hidden : sure, at: t), at: t)
    }
    #expect(p.gestures.touch != .none && p.clicks.isEmpty)
}

@Test func aFlickedPageSlowsDownSmoothlyAndStops() {
    var s = Scroller(), all: [Scroller.Step] = []
    for _ in 0..<5 { s.follow(Point(0, -30)); for _ in 0..<4 { all += s.tick(after: 1 / 120) } }
    s.letGo(at: Point(0, -1500))
    for _ in 0..<400 { all += s.tick(after: 1 / 120) }
    let order = all.map(\.phase).reduce(into: [Scroller.Phase]()) { if $0.last != $1 { $0.append($1) } }
    #expect(order == [.began, .moved, .ended, .coastBegan, .coasted, .coastEnded])
    let far = all.reduce(0) { $0 + $1.by.y }
    #expect(abs(far + 150 + 1500 * Scroller.slowing) < 15, "\(far)")
    #expect(s.isIdle)
}

@Test func setupLearnsAReach() {
    var r = Reach()
    for i in 0..<150 { r.see(hand(at: centre + Point(0.15 * cos(Double(i) / 12), 0.1 * sin(Double(i) / 12)))) }
    #expect(r.share == 1)
    #expect(r.reach.x > 1.7 && r.reach.x < 2.2 && r.reach.y > 1.0 && r.reach.y < 1.5, "\(r.reach)")
}

@Test func aPinchedOrDistantHandNeverAppears() {
    var p = Player()
    p.show(hand(at: centre, index: 0.1), frames: 30)
    p.show(nil, frames: 30)
    p.show(hand(at: centre, size: 0.03), frames: 30)
    #expect(p.log.isEmpty)
}

@Test func theMagnetCatchesHoldsAndLetsGo() {
    var m = Magnet()
    let a = Target(box: Box(x: 100, y: 100, width: 60, height: 24))
    let b = Target(box: Box(x: 170, y: 100, width: 60, height: 24))
    #expect(m.pull(Point(400, 400), to: [a, b]) == Point(400, 400))
    let p = m.pull(Point(95, 90), to: [a, b])
    #expect(m.caught == a && a.box.distance(to: p) == 0)
    _ = m.pull(Point(166, 110), to: [a, b])
    #expect(m.caught == a, "a wobble in the gap does not switch")
    _ = m.pull(Point(185, 110), to: [a, b])
    #expect(m.caught == b)
    _ = m.pull(Point(300, 300), to: [a, b])
    #expect(m.caught == nil)
    _ = m.pull(Point(120, 110), to: [a, b], speed: 1.1)
    #expect(m.caught == nil, "nothing catches on the way past")
    _ = m.pull(Point(120, 110), to: [a, b], speed: 0.5)
    _ = m.pull(Point(122, 110), to: [a, b], speed: 1.1)
    #expect(m.caught == a, "but once caught, a little haste does not let go")
    _ = m.pull(Point(124, 110), to: [a, b], speed: 1.5)
    #expect(m.caught == nil)
}

@Test func theMagnetPrefersTheSmallerAndLeavesTextFree() {
    var m = Magnet()
    let row = Target(box: Box(x: 0, y: 0, width: 400, height: 40))
    let close = Target(box: Box(x: 370, y: 10, width: 20, height: 20))
    _ = m.pull(Point(380, 20), to: [row, close])
    #expect(m.caught == close)
    m.reset()
    let field = Target(box: Box(x: 0, y: 0, width: 300, height: 24), free: true)
    #expect(m.pull(Point(120, 12), to: [field]) == Point(120, 12))
}

@Test func aStillHandHoldsThePointerDeadStill() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    let from = p.gestures.place
    for i in 0..<60 { p.show(hand(at: centre + Point(0.0008 * sin(Double(i) * 1.7), 0.0008 * cos(Double(i) * 2.3)))) }
    #expect(apart(p.gestures.place, from) < 1)
}

@Test func aHandOnTheKeyboardDoesNotSteer() {
    var p = Player()
    // Fingers towards the camera: spread out sideways, but not up.
    let flat = Hand(points: hand(at: centre).points.map { Point($0.x, centre.y + ($0.y - centre.y) * 0.2) })!
    p.show(flat, frames: 40)
    #expect(p.log.isEmpty)
}

// MARK: Two models looking at the same hand

private let plain = [Double](repeating: 1, count: 21)

@Test func whereBothModelsAgreeTheMiddleIsTaken() {
    var follower = Follower()
    let one = hand(at: Point(0.5, 0.4)), two = one.points.map { $0 + Point(0.01, 0) }
    let seen = follower.follow(Sighting(points: one.points, sure: plain, closer: two), at: 1)
    #expect(abs((seen?.points[8].x ?? 0) - one.points[8].x - 0.005) < 1e-6)
}

@Test func aFingertipOneModelMisreadsStaysNearWhereItWas() {
    var follower = Follower()
    let h = hand(at: Point(0.5, 0.4))
    for i in 0..<10 { _ = follower.follow(Sighting(points: h.points, sure: plain, closer: h.points), at: 1 + Double(i) / 30) }
    var wrong = h.points
    wrong[8] = h.points[4] // Apple's suddenly has the finger on the thumb
    let seen = follower.follow(Sighting(points: wrong, sure: plain, closer: h.points), at: 1 + 10.0 / 30)
    #expect(apart(seen!.points[8], h.points[8]) < 0.1 * h.size)
}

@Test func theOtherModelCarriesOnButDoesNotBegin() {
    var follower = Follower()
    let h = hand(at: Point(0.5, 0.4))
    #expect(follower.follow(Sighting(closer: h.points), at: 1) == nil)
    #expect(follower.follow(Sighting(points: h.points, sure: plain, closer: h.points), at: 1.03) != nil)
    #expect(follower.follow(Sighting(closer: h.points), at: 1.06) != nil)
}

/// Goes through what the app does with each picture. Returns whether anything touched.
private func touches(after open: Hand, _ frames: [(Hand, closer: Hand)]) -> Bool {
    var follower = Follower(), gestures = Gestures(), t = 1.0, touched = false
    for (a, b) in [(Hand, closer: Hand)](repeating: (open, open), count: 20) + frames {
        t += 1.0 / 30
        _ = gestures.update(follower.follow(Sighting(points: a.points, sure: plain, closer: b.points), at: t), at: t)
        touched = touched || gestures.touch != .none
    }
    return touched
}

@Test func aPinchOnlyOneModelSeesDoesNotCount() {
    let at = Point(0.5, 0.4), open = hand(at: at), shut = hand(at: at, index: 0.1)
    #expect(touches(after: open, .init(repeating: (shut, shut), count: 10)))
    #expect(!touches(after: open, .init(repeating: (shut, open), count: 10)))
    #expect(!touches(after: open, .init(repeating: (open, shut), count: 10)))
}

/// In front of the body Google's model sees the fingers come closer, but seldom touch.
@Test func aPinchOneModelSeesOnlyHalfOfCounts() {
    func begins(_ other: Double) -> Bool {
        var p = Player()
        func seen(_ index: Double, _ other: Double) -> Hand { var h = hand(at: centre, index: index); h.mostOpen = other; return h }
        p.show(seen(0.9, 0.9), frames: 20)
        for i in 1...4 { p.show(seen(0.79 - 0.15 * Double(i), 0.9 - (0.9 - other) * Double(i) / 4)) }
        p.show(seen(0.19, other), frames: 3)
        return p.gestures.touch == .touching
    }
    #expect(begins(0.3) && begins(0.52))
    #expect(!begins(0.7), "one model alone is not enough")
}

/// A hand held out at the camera: everything from wrist to fingertips is behind each other.
private func flat(at: Point, index: Double = 0.9) -> Hand {
    let h = hand(at: at, index: index)
    var points = h.points.map { Point($0.x, at.y + ($0.y - at.y) * 0.36) }
    if index < 0.8 { points[8] = points[4] + Point(index * h.size, 0) }
    return Hand(points: points)!
}

@Test func aFlatHandClicksAndDragsButDoesNotScroll() {
    #expect(flat(at: centre).isFlat && !hand(at: centre).isFlat)
    var p = Player()
    p.show(flat(at: centre), frames: 14)
    #expect(p.log.isEmpty, "it takes longer to begin than an upright one")
    p.show(flat(at: centre), frames: 16)
    #expect(p.gestures.isActive)
    p.show(flat(at: centre, index: 0.1), frames: 6)
    p.show(flat(at: centre), frames: 8)
    #expect(p.clicks == [1])
    // Moving at once: neither scrolls nor clicks.
    let before = p.acts.count
    for i in 1...12 { p.show(flat(at: centre + Point(0, 0.006 * Double(i)), index: 0.1)) }
    p.show(flat(at: centre + Point(0, 0.072)), frames: 8)
    #expect(p.scrolled == .zero && p.acts.count == before, "\(p.acts)")
    // Held first: drags.
    let at = centre + Point(0, 0.072)
    p.show(flat(at: at, index: 0.1), frames: 22)
    for i in 1...10 { p.show(flat(at: at + Point(0.008 * Double(i), 0), index: 0.1)) }
    #expect(p.gestures.touch == .dragging)
}

@Test func aHandTurnedAcrossTheBodyDoesNotPinch() {
    let at = Point(0.5, 0.4), open = hand(at: at)
    func turned(_ h: Hand) -> Hand {
        let a = 0.95 // radians
        return Hand(points: h.points.map { p in
            let d = p - h.anchor
            return h.anchor + Point(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a))
        })!
    }
    let shut = turned(hand(at: at, index: 0.1))
    #expect(!touches(after: open, .init(repeating: (shut, shut), count: 10)))
}

@Test func aMisreadThumbDoesNotScroll() {
    // Pinched and still, while the thumb's tip is seen to jump about.
    var p = Player()
    p.show(hand(at: Point(0.5, 0.4)), frames: 20)
    p.show(hand(at: Point(0.5, 0.4), index: 0.1), frames: 5)
    for i in 0..<10 {
        var h = hand(at: Point(0.5, 0.4), index: 0.1)
        h.points[4].y += i % 3 == 0 ? 0.25 * h.size : 0
        p.show(h)
    }
    #expect(!p.has { if case .scroll = $0 { true } else { false } })
}
