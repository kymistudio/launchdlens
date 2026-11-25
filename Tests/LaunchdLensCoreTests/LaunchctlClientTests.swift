import Testing
@testable import LaunchdLensCore

@Test func liveStateRunsLaunchctlPrintForTheGuiDomain() {
    let runner = FakeRunner()
    runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: Fixtures.failing127)
    let live = LaunchctlClient(runner: runner, uid: 501).liveState(label: "com.example.backup")
    #expect(runner.calls == [["/bin/launchctl", "print", "gui/501/com.example.backup"]])
    #expect(live?.lastExitCode == 127)
}

@Test func nonZeroExitMeansNotLoaded() {
    let runner = FakeRunner()   // unknown args -> status 113 ("Could not find service")
    #expect(LaunchctlClient(runner: runner, uid: 501).liveState(label: "com.example.missing") == nil)
}

@Test func processRunnerCapturesStdoutAndStatus() {
    let ok = ProcessCommandRunner().run("/bin/echo", ["hello"])
    #expect(ok.status == 0)
    #expect(ok.stdout == "hello\n")
    let bad = ProcessCommandRunner().run("/nonexistent/binary", [])
    #expect(bad.status == 127)
}
