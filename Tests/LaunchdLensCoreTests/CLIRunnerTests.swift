import Foundation
import Testing
@testable import LaunchdLensCore

private struct Rig {
    let dir: URL
    let runner = FakeRunner()
    var env: CLIEnvironment { CLIEnvironment(directory: dir, runner: runner, uid: 501, fileExists: { _ in true }) }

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
