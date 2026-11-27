import Foundation
import Testing
@testable import LaunchdLensCore

private struct Rig {
    let dir: URL
    let historyURL: URL
    let runner = FakeRunner()
    var engine: MonitorEngine { engine(boot: bootA) }
    func engine(boot: Date?) -> MonitorEngine {
        MonitorEngine(
            scanner: JobScanner(directory: dir, runner: runner, uid: 501, fileExists: { _ in true }),
            historyURL: historyURL, bootTime: boot)
    }

    init() throws {
        dir = try makeTempDir()
        historyURL = dir.appendingPathComponent("state/history.json")
        try writePlist(["Label": "com.example.backup", "ProgramArguments": ["/bin/bash", "/Users/example/b.sh"]],
                       named: "backup.plist", in: dir)
        runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: Fixtures.failing127)
    }
}

private let bootA = Date(timeIntervalSince1970: 1_799_000_000)
private let bootB = Date(timeIntervalSince1970: 1_799_900_000)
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

private func handledRuns(in rig: Rig) -> Int? {
    History.load(from: rig.historyURL).labels["com.example.backup"]?.handledRuns
}

@Test func markThenPollWithTheSameRunsIsHandledAndQuiet() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    let first = engine.poll(now: t0)
    #expect(first.reports.first?.needsAttention == true)
    #expect(engine.markHandled(label: "com.example.backup", runs: 4))
    let second = engine.poll(now: t0 + 60)
    #expect(second.reports.first?.label == "com.example.backup")
    #expect(second.reports.first?.isHandled == true)
    #expect(second.reports.first?.needsAttention == false)
    #expect(second.newFailures.isEmpty)
    #expect(handledRuns(in: rig) == 4)
}

@Test func theMarkSurvivesRepeatedPollsWithTheSameRuns() throws {
    // A mark written between polls must still be there for every later poll: the history
    // file is the single shared state, and poll never overwrites handledRuns for unchanged runs.
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    _ = engine.poll(now: t0)
    engine.markHandled(label: "com.example.backup", runs: 4)
    for step in 1...3 {
        #expect(engine.poll(now: t0 + Double(step) * 60).reports.first?.isHandled == true)
    }
    #expect(handledRuns(in: rig) == 4)
}

@Test func markWithStaleRunsOrBeforeAnyPollIsIgnored() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    #expect(!engine.markHandled(label: "com.example.backup", runs: 4))   // no history yet
    #expect(!FileManager.default.fileExists(atPath: rig.historyURL.path))
    _ = engine.poll(now: t0)
    #expect(!engine.markHandled(label: "com.example.backup", runs: 3))   // job already at runs 4
    #expect(engine.poll(now: t0 + 60).reports.first?.isHandled == false)
}

@Test func aNewFailingRunAfterTheMarkIsNotHandledAndNotifiesAgain() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    _ = engine.poll(now: t0)
    engine.markHandled(label: "com.example.backup", runs: 4)
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 5, exit: 127)
    let result = engine.poll(now: t0 + 60)
    #expect(result.reports.first?.isHandled == false)
    #expect(result.reports.first?.needsAttention == true)
    #expect(result.newFailures.map(\.runs) == [5])
    #expect(handledRuns(in: rig) == nil)
}

@Test func aSucceedingRunAfterTheMarkClearsItForGood() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    _ = engine.poll(now: t0)
    engine.markHandled(label: "com.example.backup", runs: 4)
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 5, exit: 0)
    #expect(engine.poll(now: t0 + 60).reports.first?.status == .ok)
    #expect(handledRuns(in: rig) == nil)
    rig.runner.responses[backupKey] = printOutput(state: "not running", runs: 6, exit: 1)
    #expect(engine.poll(now: t0 + 120).reports.first?.isHandled == false)
}

@Test func unmarkHandledRestoresAttention() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    _ = engine.poll(now: t0)
    engine.markHandled(label: "com.example.backup", runs: 4)
    #expect(engine.unmarkHandled(label: "com.example.backup"))
    #expect(!engine.unmarkHandled(label: "com.example.backup"))
    #expect(engine.poll(now: t0 + 60).reports.first?.needsAttention == true)
}

@Test func engineCallsWorkFromDetachedTasks() async throws {
    // Mirrors AppModel: poll and mark run on detached background tasks. Compiling this under
    // Swift 6 strict concurrency proves the engine and its lock are Sendable-correct.
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    _ = await Task.detached { engine.poll(now: t0) }.value
    let changed = await Task.detached { engine.markHandled(label: "com.example.backup", runs: 4) }.value
    #expect(changed)
    let again = await Task.detached { engine.poll(now: t0 + 60) }.value
    #expect(again.reports.first?.isHandled == true)
}

@Test func aRebootClearsTheMarkAndANewFailureAtTheSameRunsNotifies() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let runs1 = Fixtures.launchctlPrint(label: "com.example.backup", state: "not running",
                                        topLevel: ["runs = 1", "last exit code = 127"])
    rig.runner.responses["print gui/501/com.example.backup"] = CommandResult(status: 0, stdout: runs1)
    #expect(rig.engine(boot: bootA).poll(now: t0).newFailures.map(\.runs) == [1])
    #expect(rig.engine(boot: bootA).markHandled(label: "com.example.backup", runs: 1))
    let same = rig.engine(boot: bootA).poll(now: t0 + 60)
    #expect(same.reports.first?.isHandled == true)
    #expect(same.newFailures.isEmpty)

    let after = rig.engine(boot: bootB).poll(now: t0 + 120)
    #expect(after.reports.first?.isHandled == false)
    #expect(after.newFailures.map(\.runs) == [1])
    #expect(History.load(from: rig.historyURL).bootTime == bootB)

    // Same new boot again: the failure was already notified, so it must not repeat.
    let again = rig.engine(boot: bootB).poll(now: t0 + 180)
    #expect(again.newFailures.isEmpty)
}

@Test func aLegacyHistoryWithoutBootTimeIsNotResetOnFirstPoll() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    var h = History()
    h.record(label: "com.example.backup", runs: 4, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "com.example.backup", runs: 4)
    try h.save(to: rig.historyURL)
    let result = rig.engine(boot: bootA).poll(now: t0 + 60)
    #expect(result.reports.first?.isHandled == true)
    #expect(result.newFailures.isEmpty)
    #expect(History.load(from: rig.historyURL).bootTime == bootA)
}


@Test(arguments: [1.0, 59.0, -59.0])
func aSmallBootTimeShiftIsNotAReboot(shift: Double) throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    _ = rig.engine(boot: bootA).poll(now: t0)
    #expect(rig.engine(boot: bootA).markHandled(label: "com.example.backup", runs: 4))
    let result = rig.engine(boot: bootA.addingTimeInterval(shift)).poll(now: t0 + 60)
    #expect(result.reports.first?.isHandled == true)
    #expect(result.newFailures.isEmpty)
    #expect(History.load(from: rig.historyURL).bootTime == bootA)
}

@Test func anUnreadableBootTimeSkipsTheComparisonAndKeepsTheStoredValue() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    _ = rig.engine(boot: bootA).poll(now: t0)
    #expect(rig.engine(boot: bootA).markHandled(label: "com.example.backup", runs: 4))
    let result = rig.engine(boot: nil).poll(now: t0 + 60)
    #expect(result.reports.first?.isHandled == true)
    #expect(result.newFailures.isEmpty)
    #expect(History.load(from: rig.historyURL).bootTime == bootA)
}

@Test func historyAccessorIsEmptyBeforeAnyPollAndCreatesNothing() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    #expect(rig.engine.history() == History())
    #expect(!FileManager.default.fileExists(atPath: rig.historyURL.path))
}

@Test func historyAccessorExposesRunEventsAfterPolls() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    _ = engine.poll(now: t0)
    #expect(engine.history().labels["com.example.backup"]?.events.isEmpty == true)   // first sight is not a run
    rig.runner.responses["print gui/501/com.example.backup"] = CommandResult(
        status: 0, stdout: Fixtures.launchctlPrint(label: "com.example.backup", state: "not running",
                                                   topLevel: ["runs = 5", "last exit code = 127"]))
    _ = engine.poll(now: t0 + 60)
    let events = engine.history().labels["com.example.backup"]?.events
    #expect(events == [RunEvent(runs: 5, exitCode: 127, observedAt: t0 + 60)])
}

@Test func historyAccessorLeavesACorruptFileInPlace() throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    try FileManager.default.createDirectory(
        at: rig.historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("{not json".utf8).write(to: rig.historyURL)
    #expect(rig.engine.history() == History())
    #expect(try Data(contentsOf: rig.historyURL) == Data("{not json".utf8))
}

@Test func historyAccessorWorksFromADetachedTask() async throws {
    let rig = try Rig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
    let engine = rig.engine
    _ = engine.poll(now: t0)
    let stored = await Task.detached { engine.history() }.value
    #expect(stored.labels["com.example.backup"]?.lastRuns == 4)
}
