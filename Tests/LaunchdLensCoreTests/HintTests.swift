import Testing
@testable import LaunchdLensCore

private let job = JobDefinition(
    label: "com.example.backup",
    plistPath: "/Users/example/Library/LaunchAgents/com.example.backup.plist",
    programArguments: ["/bin/bash", "/Users/example/bin/backup.sh"])

private func hint(_ status: JobStatus, job j: JobDefinition = job, exists: Bool = true) -> Hint? {
    HintProvider.hint(for: j, status: status, uid: 501, fileExists: { _ in exists })
}

@Test func exit127() {
    let h = hint(.failed(127))
    #expect(h?.short == "command not found")
    #expect(h?.full == "command not found — launchd's PATH is only /usr/bin:/bin:/usr/sbin:/sbin; use absolute paths or set EnvironmentVariables.PATH")
}

@Test func exit126() {
    #expect(hint(.failed(126))?.full == "found but not executable — check chmod +x / shebang")
}

@Test func exit78() {
    #expect(hint(.failed(78))?.full == "EX_CONFIG — configuration error")
}

@Test func genericExit() {
    #expect(hint(.failed(3))?.short == "exit 3")
    #expect(hint(.failed(3))?.full == "exited with code 3 — see log")
}

@Test func signals() {
    #expect(hint(.killed(9))?.short == "killed (SIGKILL)")
    #expect(hint(.killed(15))?.short == "terminated (SIGTERM)")
    #expect(hint(.killed(11))?.full == "terminated by signal 11 — see log")
}

@Test func notLoadedShowsBootstrapCommand() {
    #expect(hint(.notLoaded)?.full ==
        "plist exists but is not loaded — `launchctl bootstrap gui/501 /Users/example/Library/LaunchAgents/com.example.backup.plist`")
}

@Test func missingProgramIsCheckedFirst() {
    let h = hint(.failed(127), exists: false)
    #expect(h?.short == "program not found")
    #expect(h?.full == "program not found at /bin/bash")
}

@Test func relativeProgramIsNotChecked() {
    var relative = job; relative.programArguments = ["tool"]
    #expect(hint(.failed(127), job: relative, exists: false)?.short == "command not found")
}

@Test func noHintForHealthyOrQuietStatuses() {
    #expect(hint(.ok) == nil)
    #expect(hint(.running) == nil)
    #expect(hint(.neverRun) == nil)
    #expect(hint(.disabled) == nil)
    #expect(hint(.invalidPlist)?.short == "invalid plist")
}

@Test func emptyPlaceholderHint() {
    var placeholder = job
    placeholder.isInvalid = true
    placeholder.isEmptyPlaceholder = true
    let h = hint(.invalidPlist, job: placeholder)
    #expect(h?.short == "empty placeholder")
    #expect(h?.full == "empty plist (no keys) — usually a placeholder left by another app's updater; launchd ignores it")
}

@Test func otherInvalidPlistsKeepTheParseHint() {
    var invalid = job
    invalid.isInvalid = true
    let h = hint(.invalidPlist, job: invalid)
    #expect(h?.short == "invalid plist")
    #expect(h?.full == "plist could not be parsed — check it with `plutil -lint /Users/example/Library/LaunchAgents/com.example.backup.plist`")
}
