import AirPointerCore
import AppKit

/// Runs the hand test part by part and saves each one as soon as it is over.
@Observable final class HandTestModel {
    enum Page: Equatable { case welcome, intro, running, asking, done }

    struct Question: Identifiable {
        var id: String, text: String, options: [String]
        var isMany = false
    }

    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Air Pointer/Tests")
    private struct About: Codable { var version: String, savesFilm: Bool, reach: [Double], speed: Double }

    var page = Page.welcome
    /// Nobody is filmed without having chosen it.
    var savesFilm: Bool?
    var index = 0
    var test: HandTest?
    var answers: [String: [String]] = [:]
    var notes = ""
    var problem: String?
    var isCalm = false
    /// How big the stage is on screen.
    @ObservationIgnored var size = CGSize(width: 1400, height: 760)
    @ObservationIgnored var record: (Film?) -> Void = { _ in }
    @ObservationIgnored private let root: URL
    @ObservationIgnored private(set) var home: URL
    @ObservationIgnored private var seed = UInt64.random(in: 1...1_000_000)
    @ObservationIgnored private var pictures: [Double]?
    @ObservationIgnored private var film: Film?
    @ObservationIgnored private var shows: (() -> Void)?

    /// An unfinished test from before, if there is one.
    private(set) var unfinished: (url: URL, next: Int, savesFilm: Bool)?

    init(root: URL = HandTestModel.folder) {
        (self.root, home) = (root, root)
        findUnfinished()
    }

    var part: HandTest.Part { HandTest.parts[min(index, HandTest.parts.count - 1)] }
    /// The first part in each place says where to hold the hand.
    var isNewPlace: Bool { index == 0 || HandTest.parts[index - 1].place != part.place }

    private func findUnfinished() {
        let all = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        guard let last = all.filter({ $0.lastPathComponent.hasPrefix("test-") }).max(by: { $0.lastPathComponent < $1.lastPathComponent }),
              let about = (try? Data(contentsOf: last.appendingPathComponent("about.txt"))).flatMap({ try? JSONDecoder().decode(About.self, from: $0) }) else { return }
        let next = HandTest.parts.firstIndex { !FileManager.default.fileExists(atPath: last.appendingPathComponent(file($0) + ".json").path) }
        if let next, next > 0 { unfinished = (last, next, about.savesFilm) }
    }

    private func file(_ part: HandTest.Part) -> String { String(format: "%02d-", HandTest.parts.firstIndex(of: part)! + 1) + part.name }

    func begin() {
        guard let savesFilm else { return }
        home = root.appendingPathComponent("test-\(Int(Date().timeIntervalSince1970))")
        do {
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            let about = About(version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", savesFilm: savesFilm, reach: [Preferences.reach.x, Preferences.reach.y], speed: Preferences.speed)
            try JSONEncoder().encode(about).write(to: home.appendingPathComponent("about.txt"))
            (index, page) = (0, .intro)
        } catch { problem = "The test could not be saved. Is the disk full?" }
    }

    func carryOn() {
        guard let unfinished else { return }
        (home, index, savesFilm, page) = (unfinished.url, unfinished.next, unfinished.savesFilm, .intro)
    }

    func start() {
        (answers, pictures, film) = ([:], nil, nil)
        test = HandTest(part, area: Box(x: 0, y: 0, width: size.width, height: size.height), fit: Preferences.fit, seed: seed)
        if savesFilm == true {
            let url = home.appendingPathComponent(file(part) + ".mov")
            try? FileManager.default.removeItem(at: url) // from a part that was broken off
            do {
                let film = try Film(to: url)
                film.onEnd = { [weak self, weak film] times in
                    // One that was broken off belongs to no part.
                    guard let self, let film, film === self.film else { return }
                    pictures = times
                    shows?()
                }
                self.film = film
                record(film)
            } catch { problem = "The video could not be saved, so only finger positions are." }
        }
        page = .running
    }

    /// Goes back to the start of this part, for instance after an interruption.
    func breakOff() {
        film = nil
        record(nil)
        (test, page) = (nil, .intro)
    }

    func see(_ hand: Hand?, _ seen: Sighting, at t: Double) {
        guard page == .running else { return }
        test?.see(hand, seen, at: t)
    }

    func tick(at t: Double) {
        guard page == .running else { return }
        test?.tick(at: t, isCalm: isCalm)
        if test?.isOver == true {
            record(nil)
            if questions.isEmpty { next() } else { page = .asking }
        }
    }

    var questions: [Question] {
        let feel = Question(id: "feel", text: "How did that feel?", options: ["Easy", "Okay", "Hard"])
        let wrong = Question(id: "wrong", text: "What went wrong? Choose all that fit.", options: ["Nothing", "It did things by itself", "It missed my pinch", "Hard to aim", "Jumpy", "Slow to follow"], isMany: true)
        switch part.job {
        case .pinch, .flat, .turned: return []
        case .clicks: return [feel, wrong]
        case .clicksAgain: return [feel, wrong, Question(id: "better", text: "Which pointer moved better, this one or the one before?", options: ["This one", "The one before", "The same"])]
        case .buttons: return [feel, wrong, Question(id: "wait", text: "The wait for a right-click was", options: ["Too short", "Right", "Too long"])]
        case .scroll: return [feel, wrong, Question(id: "coast", text: "After a flick, the page ran on for", options: ["Too short", "Right", "Too long", "I did not flick"])]
        case .drag: return [feel, wrong, Question(id: "wait", text: "The wait before it was picked up was", options: ["Too short", "Right", "Too long"])]
        case .read, .away: return [Question(id: "alone", text: "Did anything happen by itself?", options: ["No", "Once or twice", "Often"])]
        }
    }

    func choose(_ option: String, for q: Question) {
        var now = answers[q.id] ?? []
        if !q.isMany { now = [option] } else if let i = now.firstIndex(of: option) { now.remove(at: i) } else if option == "Nothing" { now = [option] } else { now = now.filter { $0 != "Nothing" } + [option] }
        answers[q.id] = now
    }

    var isAnswered: Bool { questions.allSatisfy { !(answers[$0.id] ?? []).isEmpty } }

    /// Saves this part and goes on to the one after.
    func next() {
        guard var take = test?.take else { return }
        take.answers = answers
        let url = home.appendingPathComponent(file(part) + ".json")
        let save = { [weak self] in
            guard let self else { return }
            take.pictures = pictures ?? []
            do {
                try JSONEncoder().encode(take).write(to: url)
                (test, film, shows) = (nil, nil, nil)
                index += 1
                page = index == HandTest.parts.count ? .done : .intro
            } catch { problem = "This part could not be saved. Is the disk full?" }
        }
        // The film takes a moment to close.
        if film != nil, pictures == nil { shows = save } else { save() }
    }

    func saveNotes() {
        guard !notes.isEmpty else { return }
        try? notes.write(to: home.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
    }

    func showInFinder() { NSWorkspace.shared.activateFileViewerSelecting([home]) }
}
