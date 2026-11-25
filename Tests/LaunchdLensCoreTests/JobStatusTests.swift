import Testing
@testable import LaunchdLensCore

private let job = JobDefinition(label: "com.example.backup", plistPath: "/Users/example/Library/LaunchAgents/com.example.backup.plist")

@Test func invalidPlistWins() {
    var bad = job; bad.isInvalid = true; bad.disabled = true
    #expect(StatusEvaluator.evaluate(bad, live: LiveState(lastExitCode: 1)) == .invalidPlist)
}

@Test func disabledPlistKey() {
    var off = job; off.disabled = true
    #expect(StatusEvaluator.evaluate(off, live: nil) == .disabled)
}

@Test func missingLiveStateIsNotLoaded() {
    #expect(StatusEvaluator.evaluate(job, live: nil) == .notLoaded)
}

@Test func runningByStateOrPid() {
    #expect(StatusEvaluator.evaluate(job, live: LiveState(state: "running")) == .running)
    #expect(StatusEvaluator.evaluate(job, live: LiveState(state: "not running", pid: 12)) == .running)
}

@Test func exitCodes() {
    #expect(StatusEvaluator.evaluate(job, live: LiveState(state: "not running", runs: 3, lastExitCode: 0)) == .ok)
    #expect(StatusEvaluator.evaluate(job, live: LiveState(state: "not running", runs: 3, lastExitCode: 127)) == .failed(127))
}

@Test func signalBeatsExitCode() {
    #expect(StatusEvaluator.evaluate(job, live: LiveState(state: "not running", lastExitCode: 9, lastSignal: 9)) == .killed(9))
}

@Test func noExitCodeMeansNeverRun() {
    #expect(StatusEvaluator.evaluate(job, live: LiveState(state: "not running", runs: 0)) == .neverRun)
}

@Test func failingAndNames() {
    #expect(JobStatus.failed(1).isFailing)
    #expect(JobStatus.killed(9).isFailing)
    #expect(!JobStatus.notLoaded.isFailing)
    #expect(!JobStatus.ok.isFailing)
    #expect(JobStatus.failed(127).displayName == "failed (exit 127)")
    #expect(JobStatus.killed(9).displayName == "killed (signal 9)")
    #expect(JobStatus.neverRun.name == "never-run")
    #expect(JobStatus.failed(127).name == "failed")
}
