import AirPointerCore
import Foundation

/// How a hand really moves: a quick throw towards the target, a look, then smaller
/// corrections. Each one misses by a share of its length, and the person only roughly
/// knows how far the pointer goes, from what the last few did. The first made-up people
/// were told the speed curve, so they never overshot and every setting looked fine.
struct Aimer {
    var miss: Double // how far off each movement is, as a share of its length
    var shake: Double // how much a held hand sways, in hand sizes
    private(set) var hand = Point.zero
    private var sway = Point.zero
    private var belief: [Double] // points per hand size, for short, middling and long moves
    private var plan: (from: Point, by: Point, start: Int, frames: Int, place: Point)?
    private var waitUntil = 0
    private var frame = 0
    private var shown: [Point]
    private var good = 0
    private(set) var moves = 0

    init(miss: Double, shake: Double, expects: Double, pointer: Point) {
        (self.miss, self.shake) = (miss, shake)
        belief = [expects * 0.6, expects * 0.8, expects]
        shown = [Point](repeating: pointer, count: Self.late + 1)
    }

    static let late = 3 // frames before a movement shows on screen
    static let look = 5 // frames from seeing where it ended to moving again

    private func kind(_ far: Double) -> Int { far < 90 ? 0 : far < 350 ? 1 : 2 }

    mutating func next(target: Point) { (good, moves, waitUntil) = (0, 0, frame + 6) }

    /// One camera frame. Returns where the knuckles are, in hand sizes, and whether the
    /// person is happy with where the pointer is.
    mutating func step(to goal: Point, size: Point, pointer: Point, _ dice: inout Dice) -> (Point, Bool) {
        frame += 1
        shown.append(pointer)
        shown.removeFirst()
        let seen = shown[0]
        if let p = plan {
            let s = min(1, Double(frame - p.start) / Double(p.frames))
            hand = p.from + p.by * (s * s * s * (10 - 15 * s + 6 * s * s))
            if frame >= p.start + p.frames + Self.late + 1 {
                // What it did tells how far the next one will go.
                let far = apart(p.by, .zero), went = apart(seen, p.place)
                if far > 0.02, went > 5 { belief[kind(went)] += (went / far - belief[kind(went)]) * 0.35 }
                plan = nil
                waitUntil = frame + Self.look - 2
            }
        } else if frame >= waitUntil {
            let left = goal - seen
            if abs(left.x) < size.x * 0.36, abs(left.y) < size.y * 0.36 {
                good += 1
            } else {
                good = 0
                let far = apart(left, .zero)
                var by = left / belief[kind(far)]
                let length = apart(by, .zero)
                if length > 2.4 { by *= 2.4 / length }
                let l = min(length, 2.4)
                by = by * (1 + dice.bell(miss)) + Point(-by.y, by.x) * dice.bell(miss / 2)
                plan = (hand, by, frame, max(5, Int((0.2 + 0.11 * log2(1 + l / 0.15)) * 30)), seen)
                moves += 1
            }
        }
        sway = sway * 0.93 + Point(dice.bell(shake * 0.37), dice.bell(shake * 0.37))
        return (hand + sway + Point(dice.bell(0.0026), dice.bell(0.0026)), good >= 5)
    }
}

/// The first version's pointing, kept to compare with: 230 points for a hand size when
/// slow, 1,500 when quick.
struct FirstSteering {
    private var filter = OneEuro(steadiness: 1.3, eagerness: 2.2)
    private var last: Point?, rest = Point.zero, speed = 0.0, time = 0.0
    mutating func move(_ hand: Point, from place: Point, in area: Box, at t: Double) -> Point {
        let now = filter.update(hand, at: t)
        guard let before = last else {
            (last, rest, time) = (now, now, t)
            return place
        }
        speed += (apart(now, before) / (t - time) - speed) * 0.5
        (last, time) = (now, t)
        let far = apart(now, rest), play = 0.018 * max(0, 1 - speed / 1.5)
        guard far > play else { return place }
        let step = (now - rest) * ((far - play) / far)
        rest += step
        let s = max(0, min(1, (speed - 0.5) / 3))
        return area.kept(place + step * (230 + 1270 * s * s * (3 - 2 * s)))
    }
}

public struct PointingResult: Sendable {
    public var time = 0.0, moves = 0.0, hits = 0.0, stretch = 0.0
    public var said: String { String(format: "%.2f s a target, %.1f movements, %.0f%% on it, %.0f%% of the time stretching", time, moves, hits * 100, stretch * 100) }
}

/// Goes from target to target, 60 in a row, the way pointing devices are compared.
/// feel: nil for the first version.
public func pointing(feel: Steering.Feel?, size: Double, miss: Double = 0.12, shake: Double = 0.012, snaps: Bool = false, fit: Fit = Fit(), seeds: Int = 20) -> PointingResult {
    let area = Box(x: 0, y: 0, width: 1512, height: 982)
    var sum = PointingResult(), frames = 0.0, stretched = 0.0
    let count = 60
    for seed in 0..<seeds {
        var dice = Dice(seed: UInt64(seed * 104_729 + 7))
        var place = area.middle, t = 0.0
        var first = FirstSteering(), new = Steering(fit: fit, area: area, feel: feel ?? .init())
        var person = Aimer(miss: miss, shake: shake, expects: feel == nil ? 700 : 600, pointer: place)
        var magnet = Magnet()
        for n in 0..<count {
            let goal = Point(60 + dice.roll() * 1390, 50 + dice.roll() * 880)
            let target = Target(box: Box(x: goal.x - size / 2, y: goal.y - size / 2, width: size, height: size))
            let others = [Point(-size - 8, 0), Point(size + 8, 0)].map { Target(box: Box(x: target.box.x + $0.x, y: target.box.y, width: size, height: size)) }
            person.next(target: goal)
            var pointer = place
            for f in 0..<300 {
                let (hand, done) = person.step(to: goal, size: Point(size, size), pointer: pointer, &dice)
                t += 1 / 30
                let slow: Bool
                if feel == nil { place = first.move(hand, from: place, in: area, at: t); slow = true } else { place = new.move(hand, from: place, at: t); slow = new.speed < 0.9 }
                pointer = snaps ? magnet.pull(place, to: [target] + others, isChoosing: slow) : place
                frames += 1
                if abs(hand.x) > fit.reach.x * 0.62 || abs(hand.y) > fit.reach.y * 0.62 { stretched += 1 }
                if done || f == 299 {
                    if n > 9 { // the first few are for getting used to it
                        sum.time += Double(f) / 30
                        sum.moves += Double(person.moves)
                        sum.hits += target.box.distance(to: pointer) == 0 ? 1 : 0
                    }
                    break
                }
            }
        }
    }
    let all = Double(seeds * (count - 10))
    return PointingResult(time: sum.time / all, moves: sum.moves / all, hits: sum.hits / all, stretch: stretched / frames)
}
