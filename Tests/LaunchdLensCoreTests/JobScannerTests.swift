import Foundation
import Testing
@testable import LaunchdLensCore

private func makeScanner(_ dir: URL, _ runner: FakeRunner) -> JobScanner {
    JobScanner(directory: dir, runner: runner, uid: 501, fileExists: { _ in true })
}

@Test func buildsReportsSortedFailingFirst() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist(["Label": "com.example.alpha", "ProgramArguments": ["/bin/bash", "/Users/example/a.sh"],
                    "StartCalendarInterval": ["Hour": 4, "Minute": 0]], named: "alpha.plist", in: dir)
    try writePlist(["Label": "com.example.backup", "ProgramArguments": ["/bin/bash", "/Users/example/b.sh"]],
                   named: "backup.plist", in: dir)
    try writePlist(["Label": "com.example.idle", "ProgramArguments": ["/bin/bash", "/Users/example/i.sh"]],
                   named: "idle.plist", in: dir)
    let runner = FakeRunner()
    runner.responses["print gui/501/com.example.alpha"] = CommandResult(status: 0, stdout: Fixtures.okExit0)
    runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: Fixtures.failing127)
    // com.example.idle: no response -> not loaded

    let reports = makeScanner(dir, runner).scan()
    #expect(reports.map(\.label) == ["com.example.backup", "com.example.alpha", "com.example.idle"])
    #expect(reports[0].status == .failed(127))
    #expect(reports[0].hint?.short == "command not found")
    #expect(reports[0].runs == 4)
    #expect(reports[0].exitCode == 127)
    #expect(reports[1].status == .ok)
    #expect(reports[1].schedule == "daily 04:00")
    #expect(reports[2].status == .notLoaded)
    #expect(reports[2].hint?.short == "not loaded")
}

@Test func flagsVendorJobs() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist(["Label": "com.example.updater",
                    "ProgramArguments": ["/Users/example/Library/Example/Updater.app/Contents/MacOS/u"]],
                   named: "u.plist", in: dir)
    let reports = makeScanner(dir, FakeRunner()).scan()
    #expect(reports.first?.isVendor == true)
}

@Test func invalidAndDisabledSkipLaunchctl() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try Data("junk".utf8).write(to: dir.appendingPathComponent("com.example.broken.plist"))
    try writePlist(["Label": "com.example.off", "ProgramArguments": ["/bin/true"], "Disabled": true],
                   named: "off.plist", in: dir)
    let runner = FakeRunner()
    let reports = makeScanner(dir, runner).scan()
    #expect(Set(reports.map(\.status.name)) == ["invalid-plist", "disabled"])
    #expect(runner.calls.isEmpty)
}

@Test func emptyPlistBecomesAHiddenVendorReportWithThePlaceholderHint() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist([:], named: "com.example.keystone.agent.plist", in: dir)
    let reports = makeScanner(dir, FakeRunner()).scan()
    #expect(reports.count == 1)
    #expect(reports[0].status == .invalidPlist)
    #expect(reports[0].isVendor)
    #expect(reports[0].hint?.short == "empty placeholder")
}
