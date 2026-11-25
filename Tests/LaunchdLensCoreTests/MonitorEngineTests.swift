import Foundation
import Testing
@testable import LaunchdLensCore

private struct Rig {
    let dir: URL
    let historyURL: URL
    let runner = FakeRunner()
    var engine: MonitorEngine {
        MonitorEngine(
            scanner: JobScanner(directory: dir, runner: runner, uid: 501, fileExists: { _ in true }),
            historyURL: historyURL)
    }

    init() throws {
        dir = try makeTempDir()
        historyURL = dir.appendingPathComponent("state/history.json")
        try writePlist(["Label": "com.example.backup", "ProgramArguments": ["/bin/bash", "/Users/example/b.sh"]],
                       named: "backup.plist", in: dir)
        runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: Fixtures.failing127)
    }
}

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Test func existingFailureSurfacesOnceThenStaysQuiet() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let first = rig.engine.poll(now: t0)
    #expect(first.newFailures == [FailureEvent(label: "com.example.backup", status: .failed(127), runs: 4)])
    #expect(first.report(for: first.newFailures[0])?.label == "com.example.backup")
    #expect(rig.engine.poll(now: t0 + 60).newFailures.isEmpty)
    #expect(FileManager.default.fileExists(atPath: rig.historyURL.path))
}

@Test func aNewFailingRunNotifiesAgain() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    _ = rig.engine.poll(now: t0)
    let fifthRun = Fixtures.launchctlPrint(label: "com.example.backup", state: "not running",
                                           topLevel: ["runs = 5", "last exit code = 127"])
    rig.runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: fifthRun)
    let result = rig.engine.poll(now: t0 + 60)
    #expect(result.newFailures.map(\.runs) == [5])
}

@Test func vendorFailuresNeverNotifyButAreStillReported() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try writePlist(["Label": "com.example.updater",
                    "ProgramArguments": ["/Users/example/Library/Example/Updater.app/Contents/MacOS/u"]],
                   named: "updater.plist", in: rig.dir)
    rig.runner.responses["print gui/501/com.example.updater"] = CommandResult(status: 0, stdout: Fixtures.failing127)
    let result = rig.engine.poll(now: t0)
    #expect(result.newFailures.map(\.label) == ["com.example.backup"])
    #expect(result.reports.contains { $0.label == "com.example.updater" })
}

@Test func healthyJobsNeverNotify() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    rig.runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: Fixtures.okExit0)
    #expect(rig.engine.poll(now: t0).newFailures.isEmpty)
}

private func printOutput(state: String, runs: Int, exit: Int) -> CommandResult {
    CommandResult(status: 0, stdout: Fixtures.launchctlPrint(
        label: "com.example.backup", state: state,
        topLevel: ["runs = \(runs)", "last exit code = \(exit)"]))
}

private let backupKey = "print gui/501/com.example.backup"

@Test func failureAfterAPollSawTheRunningJobIsNotMissed() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 4, exit: 0)
    #expect(rig.engine.poll(now: t0).newFailures.isEmpty)
    rig.runner.responses[backupKey] = printOutput(state: "running", runs: 5, exit: 0)
    #expect(rig.engine.poll(now: t0 + 60).newFailures.isEmpty)
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 5, exit: 1)
    #expect(rig.engine.poll(now: t0 + 120).newFailures.map(\.runs) == [5])
    #expect(rig.engine.poll(now: t0 + 180).newFailures.isEmpty)
}

@Test func transientMissingLiveStateDoesNotRenotify() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 5, exit: 1)
    #expect(rig.engine.poll(now: t0).newFailures.map(\.runs) == [5])
    rig.runner.responses[backupKey] = CommandResult(status: 113, stdout: "")
    #expect(rig.engine.poll(now: t0 + 60).newFailures.isEmpty)
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 5, exit: 1)
    #expect(rig.engine.poll(now: t0 + 120).newFailures.isEmpty)
}

@Test func counterResetOfAFailingJobNotifiesOnceThroughTheEngine() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 5, exit: 1)
    #expect(rig.engine.poll(now: t0).newFailures.map(\.runs) == [5])
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 2, exit: 1)
    #expect(rig.engine.poll(now: t0 + 60).newFailures.map(\.runs) == [2])
    #expect(rig.engine.poll(now: t0 + 120).newFailures.isEmpty)
}
