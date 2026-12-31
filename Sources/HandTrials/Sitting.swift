import AirPointerCore

extension HandTest {
    /// A made-up person takes one part of the test, to check the test itself. Returns it as it is then.
    public static func sat(_ part: Part, by person: Person, seed: UInt64 = 1, area: Box = Box(x: 0, y: 0, width: 1400, height: 760), until: Double = 300) -> HandTest {
        var x = Trial(person, seed: seed)
        x.test = HandTest(part, area: area, seed: seed)
        x.until = until
        var isClosed = false
        while x.t < until, !x.test!.isOver {
            let test = x.test!
            if part.isCued, test.asked != isClosed {
                isClosed ? x.open() : x.close()
                isClosed.toggle()
            }
            guard let g = test.goal.map({ test.take.goals[$0] }) else {
                x.rest(1)
                continue
            }
            let size = Point(g.box.width, g.box.height)
            switch g.kind {
            case .click: x.go(to: g.box.middle, size: size); x.close(); x.rest(2); x.open()
            case .double: x.go(to: g.box.middle, size: size); for _ in 0..<2 { x.close(); x.open() }
            case .menu: x.go(to: g.box.middle, size: size); x.close(); x.rest(26); x.open()
            case .drag:
                x.go(to: g.box.middle, size: size); x.close(); x.rest(24)
                x.go(to: g.to!.middle, size: Point(g.to!.width, g.to!.height) * 0.5); x.open()
            case .scroll:
                // Moves until the line looks right, as people do. No further than a wrist goes.
                guard abs(g.away - test.page) > 36 else { x.rest(4); continue }
                x.close()
                var bent = 0.0
                for _ in 0..<60 {
                    let left = g.away - x.test!.page
                    guard abs(left) > 15, abs(bent) < 1.1 else { break }
                    let by = max(-0.045, min(0.045, left / 950 * 0.25))
                    bent += by
                    x.bend(-by, frames: 1)
                }
                x.rest(6); x.open(); x.bend(bent, frames: 12)
            }
            x.rest(8)
        }
        return x.test!
    }
}
