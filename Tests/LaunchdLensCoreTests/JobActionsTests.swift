import Testing
@testable import LaunchdLensCore

@Test func commands() {
    #expect(JobActions.printCommand(label: "com.example.backup", uid: 501) == "launchctl print gui/501/com.example.backup")
    #expect(JobActions.kickstartArguments(label: "com.example.backup", uid: 501) == ["kickstart", "gui/501/com.example.backup"])
}

@Test func logPathPrefersStderr() {
    var job = JobDefinition(label: "a", plistPath: "/x.plist")
    #expect(JobActions.logPath(for: job) == nil)
    job.standardOutPath = "/Users/example/out.log"
    #expect(JobActions.logPath(for: job) == "/Users/example/out.log")
    job.standardErrorPath = "/Users/example/err.log"
    #expect(JobActions.logPath(for: job) == "/Users/example/err.log")
}

@Test func confirmationMentionsTheJob() {
    #expect(JobActions.confirmationText(for: "com.example.backup")
        == "Run com.example.backup now? This starts the job immediately, outside its schedule.")
}

@Test func notificationBodyCombinesStatusAndHint() {
    let report = JobReport(
        definition: JobDefinition(label: "com.example.backup", plistPath: "/x.plist"),
        live: LiveState(runs: 4, lastExitCode: 127), status: .failed(127),
        hint: Hint(short: "command not found", full: "command not found — use absolute paths"),
        schedule: "daily 04:00", isVendor: false)
    let content = NotificationContent.make(for: report)
    #expect(content.title == "com.example.backup")
    #expect(content.body == "failed (exit 127). command not found — use absolute paths")

    var noHint = report; noHint.hint = nil
    #expect(NotificationContent.make(for: noHint).body == "failed (exit 127)")
}

@Test func kickstartFailureMessageNilOnSuccess() {
    #expect(JobActions.kickstartFailureMessage(label: "a", result: CommandResult(status: 0, stdout: "")) == nil)
}

@Test func kickstartFailureMessageIncludesExitCodeAndOutput() {
    let msg = JobActions.kickstartFailureMessage(
        label: "com.example.backup",
        result: CommandResult(status: 113, stdout: "Could not find service\n"))
    #expect(msg == "launchctl kickstart for com.example.backup failed (exit 113).\nCould not find service")
    let bare = JobActions.kickstartFailureMessage(label: "a", result: CommandResult(status: 1, stdout: "  \n"))
    #expect(bare == "launchctl kickstart for a failed (exit 1).")
}
