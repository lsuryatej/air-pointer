import HandTrials
import Testing

/// Made-up hands that shake like the recorded ones. The numbers are a little under
/// what they manage now, so a change that makes a gesture worse is caught.
@Test(arguments: Task.allCases) func recordedHandsManage(_ task: Task) {
    let least: [Task: Double] = [.small: 0.93, .double: 0.92, .lower: 0.99, .rest: 0.99]
    let r = task.run(.recorded)
    #expect(r.right >= least[task] ?? 0.95, "\(task.rawValue): \(r.wrong)")
}

@Test(arguments: Task.allCases) func shakyHandsManage(_ task: Task) {
    let least: [Task: Double] = [.small: 0.93, .double: 0.92, .lower: 0.99, .rest: 0.99]
    let r = task.run(.shaky)
    #expect(r.right >= least[task] ?? 0.95, "\(task.rawValue): \(r.wrong)")
}
