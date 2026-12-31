import Foundation
import HandTrials
import Testing
@testable import AirPointerCore

@Test(arguments: HandTest.parts) func aGoodHandPassesTheTest(_ part: HandTest.Part) throws {
    let test = HandTest.sat(part, by: .recorded)
    #expect(test.isOver && test.share == 1)
    let m = Marks(test.take)
    #expect(m.unseen < 0.03)
    if part.isCued {
        #expect(m.missed < 0.1 && m.imagined < 0.05, "missed \(m.missed), imagined \(m.imagined)")
    } else {
        #expect(m.done >= m.asked - 1, "\(m.done) of \(m.asked), \(test.take.events)")
        #expect(!part.isQuiet || m.strays.isEmpty, "\(m.strays)")
    }
    // It can be read back.
    let again = try JSONDecoder().decode(HandTest.Take.self, from: JSONEncoder().encode(test.take))
    #expect(again.frames.count == test.take.frames.count && again.goals == test.take.goals && again.events == test.take.events)
}

@Test func theTestMarksWhatWasNotAskedFor() {
    var take = HandTest.Take(part: .init(place: .body, job: .clicks, curve: .eased), width: 1400, height: 760)
    let box = Box(x: 100, y: 100, width: 60, height: 28)
    take.goals = [.init(kind: .click, box: box, began: 1, ended: 3, isDone: true), .init(kind: .click, box: box, began: 4, ended: 13)]
    func event(_ kind: String, _ x: Double, _ goal: Int) -> HandTest.Event { .init(t: 2, kind: kind, x: x, y: 110, goal: goal) }
    take.events = [event("scroll", 110, 0), event("click", 110, 0), event("click", 300, 1), event("click", 300, -1), event("endScroll", 0, 0)]
    let m = Marks(take)
    #expect(m.done == 1 && m.asked == 2 && m.times == [2] && m.beside == 1)
    #expect(m.strays == ["scroll": 1, "click": 1])
}

@Test func theTestBeginsEvenIfNoHandIsSeen() {
    var test = HandTest(HandTest.parts[0], area: Box(x: 0, y: 0, width: 1400, height: 760))
    var t = 0.0
    while t < 60, !test.isOver {
        test.see(nil, at: t)
        test.tick(at: t)
        t += 1 / 30
    }
    #expect(test.isOver && Marks(test.take).unseen == 1)
}

@Test func theCurvesTakeTurnsAtComingFirst() {
    let first = HandTest.parts.filter { $0.job == .clicks }.map(\.curve), second = HandTest.parts.filter { $0.job == .clicksAgain }.map(\.curve)
    #expect(Set(first).count == 2 && Set(second).count == 2 && first[0] != second[0])
}

@Test func theSpringSettlesWithoutPassingItsGoal() {
    var s = Spring(SIMD2(0.0, 0), response: 0.15), top = 0.0
    for _ in 0..<60 { s.step(to: SIMD2(100, 0), after: 1 / 120); top = max(top, s.value.x) }
    #expect(top <= 100 && top > 99.9)
    // The same whatever the screen's speed.
    var a = Spring(SIMD2(0.0, 0), response: 0.15), b = a
    for _ in 0..<6 { a.step(to: SIMD2(100, 0), after: 1 / 120) }
    for _ in 0..<3 { b.step(to: SIMD2(100, 0), after: 1 / 60) }
    #expect(abs(a.value.x - b.value.x) < 0.001)
}

@Test func thePointerGlidesEvenlyAndRests() {
    var g = Glide(), t = 0.0, steps: [Double] = [], old = 0.0
    for i in 0..<240 {
        if i % 4 == 0 { g.aim(at: Point(min(Double(i / 4), 40) * 20, 0), time: t) }
        t += 1 / 120
        let now = g.step(to: t, after: 1 / 120).x
        if (60..<150).contains(i) { steps.append(now - old) }
        old = now
    }
    #expect(steps.max()! / steps.min()! < 1.35, "even steps between the camera's pictures: \(steps.min()!) to \(steps.max()!)")
    #expect(g.place == Point(800, 0))
}

@Test func theRingStaysOnThePointer() {
    var h = Halo()
    for i in 0..<100 {
        let p = Point(Double(i) * 25, 40)
        h.step(place: p, target: nil, closeness: 0, touch: .none, isSideways: false, after: 1 / 120)
        #expect(apart(h.box.middle, p) < 0.001)
    }
    let button = Box(x: 2500, y: 30, width: 60, height: 28)
    for _ in 0..<60 { h.step(place: Point(2510, 40), target: button, closeness: 0, touch: .none, isSideways: false, after: 1 / 120) }
    #expect(abs(h.box.x - 2496) < 0.5 && abs(h.box.width - 68) < 0.5)
}
