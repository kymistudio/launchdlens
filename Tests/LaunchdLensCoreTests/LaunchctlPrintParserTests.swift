import Testing
@testable import LaunchdLensCore

@Test func parsesFailedJob() {
    let live = LaunchctlPrintParser.parse(Fixtures.failing127)
    #expect(live.state == "not running")
    #expect(live.runs == 4)
    #expect(live.lastExitCode == 127)
    #expect(live.pid == nil)
    #expect(live.lastSignal == nil)
}

@Test func nestedStateDoesNotOverrideJobState() {
    // The fixture has `state = active` inside `resource coalition` and a trigger block.
    #expect(LaunchctlPrintParser.parse(Fixtures.okExit0).state == "not running")
}

@Test func parsesRunningJobWithPid() {
    let live = LaunchctlPrintParser.parse(Fixtures.running)
    #expect(live.state == "running")
    #expect(live.pid == 4242)
    #expect(live.lastExitCode == nil)
}

@Test func parsesTerminatingSignalAndNeverExited() {
    let live = LaunchctlPrintParser.parse(Fixtures.killed9)
    #expect(live.lastSignal == 9)
    #expect(live.lastExitCode == nil)
}

@Test func neverRunHasZeroRunsAndNoExitCode() {
    let live = LaunchctlPrintParser.parse(Fixtures.neverRun)
    #expect(live.runs == 0)
    #expect(live.lastExitCode == nil)
}

@Test func toleratesUnknownKeysAndNestedLookalikes() {
    let live = LaunchctlPrintParser.parse(Fixtures.unknownKeys)
    #expect(live.runs == 7)
    #expect(live.lastExitCode == 1)   // nested `last exit code = 99` ignored
}
