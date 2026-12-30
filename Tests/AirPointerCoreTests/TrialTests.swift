import HandTrials
import Testing

/// Made-up hands that sway, tug and miss like the recorded one. The numbers are a little
/// under what they manage now, so a change that makes a gesture worse is caught.
@Test(arguments: Task.allCases) func recordedHandsManage(_ task: Task) {
    let r = task.run(.recorded)
    #expect(r.right >= 0.95, "\(task.rawValue): \(r.wrong)")
}

@Test(arguments: Task.allCases) func shakyHandsManage(_ task: Task) {
    let least: [Task: Double] = [.bare: 0.83, .small: 0.91, .double: 0.91]
    let r = task.run(.shaky)
    #expect(r.right >= least[task] ?? 0.93, "\(task.rawValue): \(r.wrong)")
}

@Test func pointingBeatsTheFirstVersion() {
    let first = pointing(feel: nil, size: 28), now = pointing(feel: .init(), size: 28)
    #expect(now.time < first.time * 0.85)
    #expect(now.stretch < 0.15 && first.stretch > 0.4, "the hand stays where it is comfortable")
}
