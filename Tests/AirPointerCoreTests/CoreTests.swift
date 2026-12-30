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
    var presses: Int { log.filter { if case .press = $0 { true } else { false } }.count }
    var releases: Int { log.filter { if case .release = $0 { true } else { false } }.count }
}
let centre = Point(0.5, 0.24)

@Test func anOpenHandAppearsAfterAMomentAndSteers() {
    var p = Player()
    p.show(hand(at: centre), frames: 5)
    #expect(p.log.isEmpty)
    p.show(hand(at: centre), frames: 10)
    #expect(p.log.first == .appear)
    let from = p.gestures.place
    p.sweep(from: centre, by: Point(0.03, 0), frames: 45)
    let slow = p.gestures.place.x - from.x
    #expect(slow > 25 && slow < 130, "slow is fine work: \(slow)")
    p.sweep(from: centre + Point(0.03, 0), by: Point(-0.2, 0), frames: 12)
    #expect(p.gestures.place.x < 40, "a quick sweep crosses the screen: \(p.gestures.place.x)")
}

@Test func aPinchedOrDistantHandNeverAppears() {
    var p = Player()
    p.show(hand(at: centre, index: 0.1), frames: 30)
    p.show(nil, frames: 30)
    p.show(hand(at: centre, size: 0.03), frames: 30)
    #expect(p.log.isEmpty)
}

@Test func aPinchClicksOnceWhereItPointedEvenIfTheHandDips() {
    var p = Player()
    p.show(hand(at: centre), frames: 30)
    p.show(hand(at: centre + Point(0, 0.006), index: 0.3))
    p.show(hand(at: centre + Point(0.004, 0.012), index: 0.1), frames: 5)
    p.show(hand(at: centre), frames: 5)
    #expect(p.presses == 1 && p.releases == 1)
    let aimed = Gestures().place
    for case .press(let at, let clicks) in p.log {
        #expect(apart(at, aimed) < 3)
        #expect(clicks == 1)
    }
    #expect(!p.log.contains { if case .drag = $0 { true } else { false } })
}

@Test func twoQuickPinchesAreADoubleClick() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    for _ in 0..<2 {
        p.show(hand(at: centre, index: 0.1), frames: 4)
        p.show(hand(at: centre), frames: 4)
    }
    #expect(p.log.contains { if case .press(_, 2) = $0 { true } else { false } })
}

@Test func oneOpenFrameDoesNotLetGo() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.1), frames: 5)
    p.show(hand(at: centre))
    p.show(hand(at: centre, index: 0.1), frames: 5)
    #expect(p.presses == 1 && p.releases == 0)
}

@Test func pinchAndMoveDragsWithoutAJump() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.1), frames: 4)
    var last = p.gestures.place
    let from = last, before = p.log.count
    p.sweep(from: centre, by: Point(0.12, 0), frames: 20, index: 0.1)
    for case .drag(let at) in p.log[before...] {
        #expect(apart(at, last) < 120)
        last = at
    }
    #expect(last.x - from.x > 250)
}

@Test func losingTheHandWhileDraggingLetsGo() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.1), frames: 5)
    p.show(nil, frames: 5)
    #expect(p.releases == 0, "a short dropout is bridged")
    p.show(nil, frames: 25)
    #expect(p.releases == 1 && p.log.last == .vanish)
}

@Test func middlePinchScrollsAndCoastsOrOpensAMenu() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, middle: 0.1), frames: 4)
    p.show(hand(at: centre), frames: 4)
    #expect(p.log.contains { if case .secondaryClick = $0 { true } else { false } })
    #expect(p.presses == 0)

    p.show(hand(at: centre, middle: 0.1), frames: 3)
    for i in 1...8 { p.show(hand(at: centre - Point(0, 0.008 * Double(i)), middle: 0.1)) }
    var total = 0.0
    for case .scroll(let by) in p.log { total += by.y }
    #expect(total < -150)
    let before = p.log.count
    p.show(hand(at: centre - Point(0, 0.064)), frames: 60)
    let coasted = p.log[before...].filter { if case .scroll = $0 { true } else { false } }.count
    #expect(coasted > 5 && coasted < 55, "it keeps going, then stops")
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

@Test func setupLearnsAPinch() {
    var l = Learner()
    var made = 0
    for _ in 0..<3 {
        for gap in [0.9, 0.3, 0.2, 0.3, 0.9] where l.pinch(hand(at: centre, index: gap)) { made += 1 }
    }
    #expect(made == 3)
    #expect(abs(l.pinch - 0.3) < 0.01)
}

@Test func aStillHandHoldsThePointerDeadStill() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    let from = p.gestures.place
    for i in 0..<60 { p.show(hand(at: centre + Point(0.0008 * sin(Double(i) * 1.7), 0.0008 * cos(Double(i) * 2.3)))) }
    #expect(apart(p.gestures.place, from) < 1)
}

@Test func closingTheHandLiftsItOff() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    let from = p.gestures.place
    var fist = hand(at: centre)
    for (tip, joint) in [(8, 6), (12, 10), (16, 14), (20, 18)] { fist.points[tip] = fist.points[0] + (fist.points[joint] - fist.points[0]) * 0.6 }
    for i in 0..<20 {
        var h = fist
        for j in 0..<21 { h.points[j] += Point(-0.01 * Double(i), 0) }
        p.show(h)
    }
    #expect(apart(p.gestures.place, from) < 1 && p.presses == 0)
}

@Test func aMiddlePinchScrollsEvenIfTheFirstFingerComesAlong() {
    var p = Player()
    p.show(hand(at: centre), frames: 20)
    p.show(hand(at: centre, index: 0.15, middle: 0.24), frames: 4)
    #expect(p.gestures.held == .middle)
    #expect(p.presses == 0)
}

@Test func fingersThatHideEachOtherDoNotLetGo() {
    var follower = Follower(), p = Player()
    let open = hand(at: centre), pinch = hand(at: centre, index: 0.1)
    let sure = [Double](repeating: 1, count: 21)
    var hidden = sure
    for i in [3, 4, 7, 8, 11, 12] { hidden[i] = 0 }
    for i in 0..<60 {
        let t = Double(i) / 30
        // The hidden tips are reported somewhere silly, as the camera does.
        let seen = i < 20 ? open : pinch
        var points = seen.points
        if i > 24 { points[8] = .zero }
        p.log += p.gestures.update(follower.follow(points, sure: i > 24 && i < 40 ? hidden : sure, at: t), at: t)
        if i == 39 { #expect(p.presses == 1 && p.releases == 0) }
    }
}

@Test func aHandOnTheKeyboardDoesNotSteer() {
    var p = Player()
    // Fingers towards the camera: spread out sideways, but not up.
    let flat = Hand(points: hand(at: centre).points.map { Point($0.x, centre.y + ($0.y - centre.y) * 0.2) })!
    p.show(flat, frames: 40)
    #expect(p.log.isEmpty)
}
