import Foundation
import Testing
@testable import LaunchLensCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func snap(_ label: String, _ status: JobStatus, runs: Int?) -> JobSnapshot {
    JobSnapshot(label: label, status: status, runs: runs, exitCode: nil)
}

private func history(_ label: String, runs: Int, notified: Bool = false) -> History {
    var h = History()
    h.record(label: label, runs: runs, exitCode: 0, at: t0, notified: notified)
    return h
}

@Test func firstSightingOfAnAlreadyFailedJobEmits() {
    let events = FailureDetector.detect(previous: History(), current: [snap("a", .failed(127), runs: 4)])
    #expect(events == [FailureEvent(label: "a", status: .failed(127), runs: 4)])
}

@Test func firstSightingOfHealthyJobIsSilent() {
    #expect(FailureDetector.detect(previous: History(), current: [snap("a", .ok, runs: 4)]).isEmpty)
}

@Test func newRunThatFailedEmits() {
    let events = FailureDetector.detect(previous: history("a", runs: 4), current: [snap("a", .killed(9), runs: 5)])
    #expect(events == [FailureEvent(label: "a", status: .killed(9), runs: 5)])
}

@Test func sameRunCountDoesNotEmitAgain() {
    #expect(FailureDetector.detect(previous: history("a", runs: 4), current: [snap("a", .failed(1), runs: 4)]).isEmpty)
}

@Test func alreadyNotifiedPairIsNeverRepeated() {
    // e.g. history was saved with notified runs=5 but lastRuns somehow lower
    var h = history("a", runs: 4)
    h.labels["a"]?.lastNotifiedRuns = 5
    #expect(FailureDetector.detect(previous: h, current: [snap("a", .failed(1), runs: 5)]).isEmpty)
}

@Test func nonFailingStatusesNeverEmit() {
    let current = [snap("a", .notLoaded, runs: nil), snap("b", .neverRun, runs: 0),
                   snap("c", .disabled, runs: nil), snap("d", .invalidPlist, runs: nil)]
    #expect(FailureDetector.detect(previous: History(), current: current).isEmpty)
}
