import Foundation
import Testing
@testable import AirPointerCore
@testable import RemoteLink

/// Both ends talking directly, as they would over Bluetooth.
private struct Pair {
    var watch: WatchEnd, mac: MacEnd
    var code: String?, isReady = false
    mutating func connect() { pass(watch.hello()) }
    mutating func pass(_ data: Data) { handle(mac.receive(data)) }
    mutating func handle(_ events: [MacEnd.Event]) {
        for e in events {
            switch e {
            case .reply(let d): if let back = watch.receive(d) { pass(back) }
            case .compare(let c): code = c
            case .ready: isReady = true
            case .message: break
            }
        }
    }
}

@Test func messagesSurviveTheTrip() {
    for m: Message in [.move(SIMD2(0.0125, -0.4)), .wake, .down, .up, .tap, .doubleTap, .scroll(-37), .still, .leave] {
        #expect(Message(bytes: m.bytes) == m)
    }
    #expect(Message(bytes: Data([1, 2])) == nil && Message(bytes: Data()) == nil)
}

@Test func aMessageInPiecesIsPutBackTogether() {
    let a = Data([1, 2, 3]), b = Data([4, 5]), c = Data([9])
    #expect(Air.joined([(0, a), (3, b), (0, c)]) == [a + b, c])
}

@Test func aNewWatchIsLetInOnceAndRemembered() throws {
    var p = Pair(watch: WatchEnd(), mac: MacEnd { _ in nil })
    p.connect()
    let code = try #require(p.code)
    #expect(p.watch.state == .comparing(code: code) && !p.isReady, "both show the same code, and nothing works yet")
    let early = p.watch.seal(.tap)
    #expect(early == nil)
    let (keep, events) = p.mac.answer(true)
    p.handle(events)
    #expect(p.watch.state == .ready)
    let kept = try #require(keep)
    #expect(kept.shared == p.watch.shared && kept.id == p.watch.id)

    var again = Pair(watch: WatchEnd(id: p.watch.id, shared: p.watch.shared), mac: MacEnd { $0 == kept.id ? kept.shared : nil })
    again.connect()
    #expect(again.isReady && again.code == nil, "no code the second time")
    let made = again.watch.seal(.move(SIMD2(0.1, 0)))
    let sealed = try #require(made)
    #expect(sealed.count <= 20)
    let first = again.mac.receive(sealed), second = again.mac.receive(sealed)
    #expect(first == [.message(.move(SIMD2(0.1, 0)))])
    #expect(second == [], "the same message does not count twice")
}

@Test func strangersGetNowhere() throws {
    let shared = Data(repeating: 7, count: 32), id = Data(repeating: 1, count: 16)
    var p = Pair(watch: WatchEnd(id: id, shared: shared), mac: MacEnd { _ in shared })
    p.connect()
    let made = p.watch.seal(.tap)
    var forged = try #require(made)
    forged[5] = 2
    let got = p.mac.receive(forged)
    #expect(got == [])
    // Someone who knows the watch's name but not the key.
    var thief = Pair(watch: WatchEnd(id: id, shared: Data(repeating: 8, count: 32)), mac: MacEnd { _ in shared })
    thief.connect()
    let stolen = thief.watch.seal(.tap)
    let taken = thief.mac.receive(try #require(stolen))
    #expect(taken == [])
    // Turned away.
    var no = Pair(watch: WatchEnd(), mac: MacEnd { _ in nil })
    no.connect()
    let (keep, events) = no.mac.answer(false)
    no.handle(events)
    let after = no.watch.seal(.tap)
    #expect(keep == nil && no.watch.state == .refused && after == nil)
    // A key other than the promised one.
    var mac = MacEnd { _ in nil }, a = WatchEnd(), b = WatchEnd()
    _ = mac.receive(a.hello())
    let promise = a.receive(Data([0x20]))
    let answer = mac.receive(try #require(promise))
    guard case .reply(let key)? = answer.first else { Issue.record("no key"); return }
    _ = b.hello()
    _ = b.receive(Data([0x20]))
    let other = b.receive(key)
    let refused = mac.receive(try #require(other))
    #expect(refused == [.reply(Data([0x23]))])
}

@Test func theForearmPointsLikeAStick() {
    let aim = WristAim()
    // Lying flat, crown towards the hand: gravity goes in through the glass.
    let flat = SIMD3(0.0, 0, -1)
    func move(_ w: SIMD3<Double>, _ g: SIMD3<Double>) -> SIMD2<Double> { aim.move(turning: w, gravity: g, over: 1) / WristAim.reach }
    func near(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Bool { apart(a, b) < 1e-9 }
    #expect(near(move(SIMD3(0, 0, -1), flat), SIMD2(1, 0)), "clockwise from above is to the right")
    #expect(near(move(SIMD3(0, -1, 0), flat), SIMD2(0, -1)), "raising the hand is up")
    #expect(near(move(SIMD3(1, 0, 0), flat), .zero), "rolling the arm does nothing")
    // The same turns of the arm with the watch tilted towards the face, as when reading it.
    let a = 0.9, tilted = SIMD3(0, -sin(a), -cos(a))
    #expect(near(move(tilted, tilted), SIMD2(1, 0)))
    #expect(near(move(SIMD3(0, -cos(a), sin(a)), tilted), SIMD2(0, -1)))
    // Straight up there is no left or right, and nothing blows up.
    #expect(move(SIMD3(0, 1, 1), SIMD3(-1, 0, 0)) == .zero)
}

@Test func theWatchClicksDragsAndLetsGo() {
    var r = RemotePointer(), t = 0.0, log: [Action] = []
    func say(_ m: Message, _ times: Int = 1) { for _ in 0..<times { t += 0.02; log += r.receive(m, at: t) } }
    say(.move(SIMD2(0.02, 0)), 30)
    #expect(log.isEmpty, "a wrist that only moves takes nothing")
    say(.down)
    say(.up)
    #expect(log == [.appear, .move(r.place)], "the first tap takes the pointer and does not click")
    say(.move(SIMD2(0.02, 0)), 30)
    #expect(r.place.x > 800)
    // Pressing the glass nudges the watch, which should not move the click.
    say(.move(.zero), 20)
    let aimed = r.place
    say(.move(SIMD2(0.01, 0.02)), 2)
    say(.down)
    say(.move(SIMD2(0.005, 0.01)), 5)
    say(.up)
    guard case .click(let at, clicks: 1)? = log.last else { Issue.record("no click: \(String(describing: log.last))"); return }
    #expect(apart(at, aimed) < 3)
    // Turning with the finger down drags.
    say(.move(.zero), 40)
    say(.down)
    say(.move(SIMD2(0.03, 0)), 30)
    #expect(r.touch == .dragging && r.place.x > at.x + 100)
    // Out of range: the button comes back up.
    let soon = r.check(at: t + 1)
    #expect(soon.isEmpty)
    let end = r.place, gone = r.check(at: t + 2)
    #expect(gone == [.release(end), .vanish] && !r.isActive)
    let still = r.receive(.still, at: t + 3)
    #expect(still.isEmpty, "nothing brings it back by itself")
}
