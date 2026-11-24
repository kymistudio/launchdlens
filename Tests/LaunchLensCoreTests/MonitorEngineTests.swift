import Foundation
import Testing
@testable import LaunchLensCore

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
