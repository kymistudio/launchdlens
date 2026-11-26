import Foundation
import Testing
@testable import LaunchdLensCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func report(_ label: String, _ status: JobStatus, runs: Int?) -> JobReport {
    JobReport(
        definition: JobDefinition(
            label: label, plistPath: "/Users/example/Library/LaunchAgents/\(label).plist",
            programArguments: ["/bin/bash", "/Users/example/bin/job.sh"]),
        live: LiveState(runs: runs),
        status: status, hint: nil, schedule: "daily 04:00", isVendor: false)
}

/// History in which each (label, runs) pair was seen and then marked handled.
private func marked(_ pairs: [(String, Int)]) -> History {
    var h = History()
    for (label, runs) in pairs {
        h.record(label: label, runs: runs, exitCode: 1, at: t0, notified: true)
        h.markHandled(label: label, runs: runs)
    }
    return h
}

@Test func reportsAreUnhandledByDefaultAndNeedAttentionOnlyWhenFailing() {
    var failing = report("a", .failed(1), runs: 4)
    #expect(!failing.isHandled)
    #expect(failing.needsAttention)
    failing.isHandled = true
    #expect(!failing.needsAttention)
    #expect(!report("b", .ok, runs: 4).needsAttention)
    #expect(!report("c", .notLoaded, runs: nil).needsAttention)
}

@Test func statusTextAndSymbolReflectTheHandledMark() {
    var failed = report("a", .failed(1), runs: 4)
    #expect(failed.statusText == "failed (exit 1)")
    #expect(failed.symbol == "✗")
    failed.isHandled = true
    #expect(failed.statusText == "failed (exit 1) · handled")
    #expect(failed.symbol == "~")

    var killed = report("b", .killed(9), runs: 2)
    killed.isHandled = true
    #expect(killed.statusText == "killed (signal 9) · handled")
    #expect(killed.symbol == "~")
}

@Test func flagIsSetOnlyForAFailingJobWhoseRunsMatchTheMark() {
    let history = marked([("match", 4), ("stale", 4), ("healthy", 4)])
    let result = HandledMarker.apply(history, to: [
        report("match", .failed(1), runs: 4),      // failing + same runs -> handled
        report("stale", .failed(1), runs: 5),      // job ran again -> not handled
        report("healthy", .ok, runs: 4),           // not failing -> never handled
        report("nolive", .failed(1), runs: nil),   // no live runs -> not handled
        report("unseen", .failed(1), runs: 4),     // no history entry -> not handled
    ])
    let flags = Dictionary(uniqueKeysWithValues: result.map { ($0.label, $0.isHandled) })
    #expect(flags == ["match": true, "stale": false, "healthy": false, "nolive": false, "unseen": false])
}

@Test func ordersUnhandledFailingThenHandledFailingThenTheRestKeepingLabelOrder() {
    let history = marked([("b-handled", 1), ("e-handled", 1)])
    let input = [
        report("a-ok", .ok, runs: 1),
        report("b-handled", .failed(1), runs: 1),
        report("c-fail", .failed(2), runs: 1),
        report("d-idle", .notLoaded, runs: nil),
        report("e-handled", .killed(9), runs: 1),
        report("f-fail", .failed(3), runs: 1),
    ]
    #expect(HandledMarker.apply(history, to: input).map(\.label)
        == ["c-fail", "f-fail", "b-handled", "e-handled", "a-ok", "d-idle"])
}

@Test func emptyHistoryOnlyGroupsFailingFirst() {
    let input = [report("a", .ok, runs: 1), report("b", .failed(1), runs: 1)]
    let result = HandledMarker.apply(History(), to: input)
    #expect(result.map(\.label) == ["b", "a"])
    #expect(result.allSatisfy { !$0.isHandled })
}
