import AirPointerCore
import AppKit

/// Under two minutes of being asked for each gesture, to tune the app on a real hand.
/// Keeps where the joints were and how sure the camera was, never a picture.
final class Recorder {
    struct Part: Codable { var id: String, say: String, symbol: String, seconds: Double, times: Int }
    struct Frame: Codable {
        var t: Double, part: String, time: Int
        /// x, y and sureness for each of the 21 joints, or nothing when no hand was found.
        var joints: [Double]
        /// x and y of each joint as the second model saw them.
        var closer: [Double]?
    }
    struct Recording: Codable {
        var parts: [Part]
        var frames: [Frame]
    }

    static let parts = [
        Part(id: "ready", say: "Hold up an open hand", symbol: "hand.raised", seconds: 4, times: 1),
        Part(id: "still", say: "Hold it still", symbol: "hand.raised", seconds: 4, times: 1),
        Part(id: "across", say: "Sweep left, then right", symbol: "arrow.left.and.right", seconds: 2.5, times: 3),
        Part(id: "click", say: "Tap thumb and finger", symbol: "hand.tap", seconds: 2, times: 5),
        Part(id: "scroll", say: "Pinch and move up, then let go", symbol: "arrow.up", seconds: 3, times: 3),
        Part(id: "flick", say: "Flick: a quick pinch and move", symbol: "hand.draw", seconds: 2.5, times: 3),
        Part(id: "drag", say: "Pinch, wait a moment, then move", symbol: "hand.draw", seconds: 4, times: 3),
        Part(id: "menu", say: "Pinch, wait a moment, then let go", symbol: "contextualmenu.and.cursorarrow", seconds: 3, times: 2),
        Part(id: "chest", say: "Hand in front of your chest: tap thumb and finger", symbol: "hand.tap", seconds: 2.5, times: 4),
        Part(id: "chest-scroll", say: "In front of your chest: pinch and move up", symbol: "arrow.up", seconds: 3, times: 3),
        Part(id: "chest-still", say: "In front of your chest: move an open hand about", symbol: "hand.raised", seconds: 6, times: 1),
        Part(id: "down", say: "Put your hand down, then hold it up", symbol: "hand.raised.slash", seconds: 4, times: 2),
        Part(id: "typing", say: "Type on the keyboard for a moment", symbol: "keyboard", seconds: 6, times: 1),
    ]
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Air Pointer")

    /// What to say now, when it changes, and nil at the end.
    var onPrompt: ((_ text: String, _ symbol: String) -> Void)?
    var onEnd: ((Bool) -> Void)?
    private var frames: [Frame] = []
    private var began: Double?
    private var shown = ""

    func see(_ seen: Sighting, _ t: Double) {
        let began = began ?? t
        self.began = began
        var left = t - began
        for part in Self.parts {
            let whole = part.seconds * Double(part.times)
            guard left >= whole else {
                let time = Int(left / part.seconds)
                if shown != "\(part.id)\(time)" {
                    shown = "\(part.id)\(time)"
                    onPrompt?(part.times > 1 ? "\(part.say)  \(time + 1) of \(part.times)" : part.say, part.symbol)
                }
                func short(_ v: Double) -> Double { (v * 10000).rounded() / 10000 }
                frames.append(Frame(t: short(t - began), part: part.id, time: time, joints: zip(seen.points, seen.sure).flatMap { [short($0.x), short($0.y), short($1)] },
                                    closer: seen.closer.flatMap { [short($0.x), short($0.y)] }))
                return
            }
            left -= whole
        }
        end()
    }

    private func end() {
        let done = onEnd
        onEnd = nil
        let name = "recording-\(Int(Date().timeIntervalSince1970)).json"
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(Recording(parts: Self.parts, frames: frames)).write(to: Self.folder.appendingPathComponent(name))
            done?(true)
        } catch { done?(false) }
    }
}
