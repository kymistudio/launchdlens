import Foundation
import Testing
@testable import LaunchdLensCore

private struct Rig {
    let dir: URL
    let runner = FakeRunner()
    /// Lives next to the plists but is not a `.plist`; absent unless a test seeds it.
    var historyURL: URL { dir.appendingPathComponent("history.json") }
    var env: CLIEnvironment { env(boot: Date(timeIntervalSince1970: 1_799_000_000)) }
    func env(boot: Date?) -> CLIEnvironment {
        CLIEnvironment(directory: dir, runner: runner, uid: 501, historyURL: historyURL,
                       fileExists: { _ in true }, bootTime: boot)
    }

    /// Fixed clock, calendar and home directory for the `Next:` / `Last run:` lines.
    func env(now: Date, calendar: Calendar) -> CLIEnvironment {
        CLIEnvironment(directory: dir, runner: runner, uid: 501, historyURL: historyURL,
                       fileExists: { _ in true }, bootTime: Date(timeIntervalSince1970: 1_799_000_000),
                       now: { now }, calendar: calendar, homeDirectory: "/Users/example")
    }

    init() throws {
        dir = try makeTempDir()
        try writePlist(["Label": "com.example.backup", "ProgramArguments": ["/bin/bash", "/Users/example/b.sh"]],
                       named: "backup.plist", in: dir)
        try writePlist(["Label": "com.example.sync", "ProgramArguments": ["/bin/bash", "/Users/example/s.sh"]],
                       named: "sync.plist", in: dir)
        try writePlist(["Label": "com.example.updater",
                        "ProgramArguments": ["/Users/example/Library/Example/Updater.app/Contents/MacOS/u"]],
                       named: "updater.plist", in: dir)
        runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: Fixtures.failing127)
        runner.responses["print gui/501/com.example.sync"] = CommandResult(status: 0, stdout: Fixtures.okExit0)
        runner.responses["print gui/501/com.example.updater"] = CommandResult(status: 0, stdout: Fixtures.failing127)
    }
}

@Test func defaultListHidesVendorJobsAndShowsFooter() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let result = CLIRunner.run([], env: rig.env)
    #expect(result.exitCode == 0)
    #expect(result.stdout.contains("com.example.backup"))
    #expect(result.stdout.contains("com.example.sync"))
    #expect(!result.stdout.contains("com.example.updater"))
    #expect(result.stdout.contains("1 vendor job hidden (use --all to show)"))
}

@Test func allShowsVendorJobs() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let result = CLIRunner.run(["--all"], env: rig.env)
    #expect(result.stdout.contains("com.example.updater"))
    #expect(!result.stdout.contains("vendor job"))
}

@Test func failedOnlyListsFailuresAndExitsOne() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let result = CLIRunner.run(["--failed"], env: rig.env)
    #expect(result.exitCode == 1)
    #expect(result.stdout.contains("com.example.backup"))
    #expect(!result.stdout.contains("com.example.sync"))
}

@Test func failedOnlyExitsZeroWhenNothingFails() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    rig.runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: Fixtures.okExit0)
    let result = CLIRunner.run(["--failed"], env: rig.env)
    #expect(result.exitCode == 0)
    #expect(result.stdout == "No failing jobs.\n")
}

@Test func jsonListIsValidJSON() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let result = CLIRunner.run(["--json"], env: rig.env)
    let array = try #require(try JSONSerialization.jsonObject(with: Data(result.stdout.utf8)) as? [[String: Any]])
    #expect(array.count == 2)   // vendor hidden
}

@Test func showPrintsDetailWithLogTail() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let log = rig.dir.appendingPathComponent("err.log")
    try Data("rclone: command not found\n".utf8).write(to: log)
    try writePlist(["Label": "com.example.backup", "ProgramArguments": ["/bin/bash", "/Users/example/b.sh"],
                    "StandardErrorPath": log.path], named: "backup.plist", in: rig.dir)
    let result = CLIRunner.run(["show", "com.example.backup"], env: rig.env)
    #expect(result.exitCode == 0)
    #expect(result.stdout.contains("Status:   failed (exit 127)"))
    #expect(result.stdout.contains("rclone: command not found"))
}

@Test func showUnknownLabelIsAnError() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let result = CLIRunner.run(["show", "com.example.nope"], env: rig.env)
    #expect(result.exitCode == 2)
    #expect(result.stderr == "launchdlens: no job with label 'com.example.nope'\n")
}

@Test func versionHelpAndParseErrors() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    #expect(CLIRunner.run(["--version"], env: rig.env).stdout == "launchdlens \(LaunchdLensVersion.current)\n")
    #expect(CLIRunner.run(["--help"], env: rig.env).stdout == CLIRunner.usage)
    let bad = CLIRunner.run(["--bogus"], env: rig.env)
    #expect(bad.exitCode == 2)
    #expect(bad.stderr == "launchdlens: unknown option '--bogus'\nTry 'launchdlens --help'.\n")
}

@Test func failedFooterCountsOnlyFailingHiddenVendorJobs() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let failing = CLIRunner.run(["--failed"], env: rig.env)
    #expect(failing.stdout.contains("1 vendor job hidden"))
    rig.runner.responses["print gui/501/com.example.updater"] = CommandResult(status: 0, stdout: Fixtures.okExit0)
    let healthy = CLIRunner.run(["--failed"], env: rig.env)
    #expect(!healthy.stdout.contains("vendor job"))
}

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

/// Seeds history as the app would have: backup seen at `seenRuns` and marked handled at that run.
private func seedHandled(_ rig: Rig, seenRuns: Int = 4) throws {
    var h = History()
    h.record(label: "com.example.backup", runs: seenRuns, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "com.example.backup", runs: seenRuns)
    try h.save(to: rig.historyURL)
}

@Test func failedOnlyExcludesHandledJobsAndExitsZeroWhenOnlyHandledFailuresExist() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try seedHandled(rig)   // Fixtures.failing127 has runs = 4
    let result = CLIRunner.run(["--failed"], env: rig.env)
    #expect(result.exitCode == 0)
    #expect(result.stdout == "No failing jobs.\n")
}

@Test func failedOnlyStillListsUnhandledFailuresAndExitsOne() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try seedHandled(rig)
    rig.runner.responses["print gui/501/com.example.sync"] = CommandResult(status: 0, stdout: Fixtures.failing127)
    let result = CLIRunner.run(["--failed"], env: rig.env)
    #expect(result.exitCode == 1)
    #expect(result.stdout.contains("com.example.sync"))
    #expect(!result.stdout.contains("com.example.backup"))
}

@Test func aMarkForAnOlderRunDoesNotHideTheFailure() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try seedHandled(rig, seenRuns: 3)   // job is at runs = 4 now
    let result = CLIRunner.run(["--failed"], env: rig.env)
    #expect(result.exitCode == 1)
    #expect(result.stdout.contains("com.example.backup"))
}

@Test func tableShowsTildeAndHandledBeforeTheHint() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try seedHandled(rig)
    let lines = CLIRunner.run([], env: rig.env).stdout.split(separator: "\n").map(String.init)
    let backup = try #require(lines.first { $0.contains("com.example.backup") })
    #expect(backup.hasPrefix("~  com.example.backup"))
    #expect(backup.hasSuffix("handled · command not found"))
    let sync = try #require(lines.first { $0.contains("com.example.sync") })
    #expect(sync.hasPrefix("✓  com.example.sync"))
}

@Test func failedFooterCountsOnlyUnhandledHiddenVendorFailures() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    var h = History()
    h.record(label: "com.example.updater", runs: 4, exitCode: 127, at: t0, notified: false)
    h.markHandled(label: "com.example.updater", runs: 4)
    try h.save(to: rig.historyURL)
    // backup stays failing and unhandled, so the table (and its footer) is printed.
    let result = CLIRunner.run(["--failed"], env: rig.env)
    #expect(result.exitCode == 1)
    #expect(result.stdout.contains("com.example.backup"))
    #expect(!result.stdout.contains("vendor job"))   // the handled updater is not counted as hidden
}

@Test func jsonHasAHandledFlagPerJob() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try seedHandled(rig)
    let result = CLIRunner.run(["--json"], env: rig.env)
    let array = try #require(try JSONSerialization.jsonObject(with: Data(result.stdout.utf8)) as? [[String: Any]])
    let flags = Dictionary(uniqueKeysWithValues: array.map { ($0["label"] as! String, $0["handled"] as? Bool) })
    #expect(flags == ["com.example.backup": true, "com.example.sync": false])
}

@Test func showAddsAHandledLineAndJsonFlagOnlyWhenHandled() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    #expect(!CLIRunner.run(["show", "com.example.backup"], env: rig.env).stdout.contains("Handled:"))
    try seedHandled(rig)
    let text = CLIRunner.run(["show", "com.example.backup"], env: rig.env).stdout
    #expect(text.contains("Status:   failed (exit 127)\n"))
    #expect(text.contains("Handled:  yes\n"))
    let json = CLIRunner.run(["show", "com.example.backup", "--json"], env: rig.env)
    let object = try #require(try JSONSerialization.jsonObject(with: Data(json.stdout.utf8)) as? [String: Any])
    #expect(object["handled"] as? Bool == true)
}

@Test func theCLINeverWritesOrMovesTheHistoryFile() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    // Missing file: nothing is created.
    _ = CLIRunner.run([], env: rig.env)
    _ = CLIRunner.run(["--failed", "--json"], env: rig.env)
    _ = CLIRunner.run(["show", "com.example.backup"], env: rig.env)
    #expect(!FileManager.default.fileExists(atPath: rig.historyURL.path))
    // Corrupt file: stays in place, byte for byte, with no .corrupt-* sibling.
    let garbage = Data("{not json".utf8)
    try garbage.write(to: rig.historyURL)
    _ = CLIRunner.run([], env: rig.env)
    _ = CLIRunner.run(["--failed"], env: rig.env)
    _ = CLIRunner.run(["show", "com.example.backup"], env: rig.env)
    #expect(try Data(contentsOf: rig.historyURL) == garbage)
    let siblings = try FileManager.default.contentsOfDirectory(atPath: rig.dir.path)
    #expect(!siblings.contains { $0.hasPrefix("history.json.corrupt-") })
    // Valid file: not rewritten either.
    try seedHandled(rig)
    let before = try Data(contentsOf: rig.historyURL)
    _ = CLIRunner.run([], env: rig.env)
    #expect(try Data(contentsOf: rig.historyURL) == before)
}

@Test func helpSaysFailedExcludesJobsMarkedHandledInTheApp() {
    #expect(CLIRunner.usage.contains("--failed   only failing jobs, excluding those marked handled in the app;"))
    #expect(CLIRunner.usage.contains("exit status 1 if any remain, else 0"))
}

@Test func marksFromAnEarlierBootAreIgnoredWithoutWritingTheHistory() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    var h = History()
    h.record(label: "com.example.backup", runs: 4, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "com.example.backup", runs: 4)
    h.bootTime = Date(timeIntervalSince1970: 1_700_000_000)
    try h.save(to: rig.historyURL)
    let before = try Data(contentsOf: rig.historyURL)
    let result = CLIRunner.run(["--failed"], env: rig.env)
    #expect(result.exitCode == 1)
    #expect(result.stdout.contains("com.example.backup"))
    #expect(!result.stdout.contains("handled"))
    #expect(try Data(contentsOf: rig.historyURL) == before)
}


private let cliBoot = Date(timeIntervalSince1970: 1_799_000_000)

private func seedHandled(_ rig: Rig, boot: Date?) throws {
    var h = History()
    h.record(label: "com.example.backup", runs: 4, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "com.example.backup", runs: 4)
    h.bootTime = boot
    try h.save(to: rig.historyURL)
}

@Test(arguments: [0.0, 1.0, 59.0, -59.0])
func marksUnderTheSameOrNearlySameBootAreHonoured(shift: Double) throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try seedHandled(rig, boot: cliBoot)
    let result = CLIRunner.run(["--failed"], env: rig.env(boot: cliBoot.addingTimeInterval(shift)))
    #expect(result.exitCode == 0)
    #expect(result.stdout == "No failing jobs.\n")
}

@Test func marksAreHonouredWhenTheCurrentBootTimeIsUnreadable() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try seedHandled(rig, boot: cliBoot)
    let before = try Data(contentsOf: rig.historyURL)
    let result = CLIRunner.run(["--failed"], env: rig.env(boot: nil))
    #expect(result.exitCode == 0)
    #expect(try Data(contentsOf: rig.historyURL) == before)
}

@Test func showPrintsNextAndLastRunLines() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try writePlist(["Label": "com.example.nightly", "ProgramArguments": ["/bin/bash", "/Users/example/n.sh"],
                    "StartCalendarInterval": ["Hour": 4, "Minute": 0]], named: "nightly.plist", in: rig.dir)
    rig.runner.responses["print gui/501/com.example.nightly"] = CommandResult(status: 0, stdout: Fixtures.okExit0)
    // The app saw run 3 at 04:44 today, exit 0 (run 2 first, so run 3 is recorded as an event).
    var history = History()
    history.record(label: "com.example.nightly", runs: 2, exitCode: 0, at: taipei(2026, 11, 26, 4, 44), notified: false)
    history.record(label: "com.example.nightly", runs: 3, exitCode: 0, at: taipei(2026, 11, 27, 4, 44), notified: false)
    try history.save(to: rig.historyURL)
    let env = rig.env(now: fixedNow, calendar: taipeiCalendar)

    let nightly = CLIRunner.run(["show", "com.example.nightly"], env: env).stdout
    #expect(nightly.contains("  Schedule: daily 04:00\n  Next:     tomorrow 04:00\n  Last run: about 04:44 today · ok\n"))

    // No schedule and no history entry for the job.
    let backup = CLIRunner.run(["show", "com.example.backup"], env: env).stdout
    #expect(backup.contains("  Next:     not scheduled\n"))
    #expect(backup.contains("  Last run: not seen yet\n"))
}

@Test func theListTableAndJSONHaveNoInfoLines() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let env = rig.env(now: fixedNow, calendar: taipeiCalendar)
    #expect(!CLIRunner.run([], env: env).stdout.contains("Next:"))
    #expect(!CLIRunner.run(["--json"], env: env).stdout.contains("Last run"))
    #expect(!CLIRunner.run(["show", "com.example.backup", "--json"], env: env).stdout.contains("Next"))
}
