import Testing
import Foundation
@testable import LaunchLensCore

private final class EventLog: @unchecked Sendable { var events: [String] = [] }

private struct LoggingRunner: CommandRunner {
    let log: EventLog
    let result: CommandResult
    func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        log.events.append("run " + ([executable] + arguments).joined(separator: " "))
        return result
    }
}

private struct LoggingTrasher: FileTrasher {
    struct Boom: LocalizedError { var errorDescription: String? { "disk on fire" } }
    let log: EventLog
    var fail = false
    func trash(_ url: URL) throws {
        log.events.append("trash " + url.path)
        if fail { throw Boom() }
    }
}

private let dir = URL(fileURLWithPath: "/Users/example/Library/LaunchAgents", isDirectory: true)
private let plist = "/Users/example/Library/LaunchAgents/com.example.old.plist"

private func report(path: String = plist, invalid: Bool = false, loaded: Bool) -> JobReport {
    let def = JobDefinition(label: "com.example.old", plistPath: path, isInvalid: invalid)
    let live: LiveState? = loaded ? LiveState(state: "not running", runs: 1, lastExitCode: 0) : nil
    return JobReport(definition: def, live: live,
                     status: invalid ? .invalidPlist : (loaded ? .ok : .notLoaded),
                     hint: nil, schedule: "", isVendor: false)
}

private func remover(_ log: EventLog, result: CommandResult = CommandResult(status: 0, stdout: ""),
                     trashFails: Bool = false) -> JobRemover {
    JobRemover(runner: LoggingRunner(log: log, result: result),
               trasher: LoggingTrasher(log: log, fail: trashFails),
               agentsDirectory: dir)
}

@Test func loadedJobIsBootedOutThenTrashed() {
    let log = EventLog()
    let outcome = remover(log).remove(report(loaded: true), uid: 501)
    #expect(outcome == .removed)
    #expect(log.events == ["run /bin/launchctl bootout gui/501/com.example.old", "trash \(plist)"])
}

@Test func notLoadedJobIsOnlyTrashed() {
    let log = EventLog()
    #expect(remover(log).remove(report(loaded: false), uid: 501) == .removed)
    #expect(log.events == ["trash \(plist)"])
}

@Test func invalidPlistIsOnlyTrashed() {
    let log = EventLog()
    // even if a live state were somehow attached, an invalid plist has no usable label
    var r = report(invalid: true, loaded: true)
    r.live = LiveState(state: "running", pid: 1)
    #expect(remover(log).remove(r, uid: 501) == .removed)
    #expect(log.events == ["trash \(plist)"])
}

@Test(arguments: ["Could not find service \"x\" in domain", "Boot-out failed: 3: No such process", "no such process"])
func bootoutAlreadyGoneStillTrashes(output: String) {
    let log = EventLog()
    let outcome = remover(log, result: CommandResult(status: 3, stdout: output)).remove(report(loaded: true), uid: 501)
    #expect(outcome == .removed)
    #expect(log.events.last == "trash \(plist)")
}

@Test func bootoutOtherFailureDoesNotTrash() {
    let log = EventLog()
    let outcome = remover(log, result: CommandResult(status: 5, stdout: "Input/output error"))
        .remove(report(loaded: true), uid: 501)
    guard case .bootoutFailed(let message) = outcome else { Issue.record("got \(outcome)"); return }
    #expect(message.contains("exit 5"))
    #expect(message.contains("com.example.old"))
    #expect(message.contains("Input/output error"))
    #expect(log.events == ["run /bin/launchctl bootout gui/501/com.example.old"])
}

@Test func trashFailureIsReported() {
    let log = EventLog()
    let outcome = remover(log, trashFails: true).remove(report(loaded: false), uid: 501)
    #expect(outcome == .trashFailed("disk on fire"))
    #expect(outcome.message == "disk on fire")
}

@Test(arguments: [
    "/tmp/com.example.old.plist",
    "/Users/example/Library/LaunchAgents/sub/com.example.old.plist",
    "/Users/example/Library/LaunchAgents/../com.example.old.plist",
    "/Users/example/Library/LaunchAgents/com.example.old.txt",
    "/Users/example/Library/LaunchAgents/.plist/../x",
    "/Users/example/Library/LaunchAgents",
    "/Users/example/Library/LaunchAgentsEvil/com.example.old.plist",
])
func pathOutsideAgentsDirectoryIsRefused(path: String) {
    let log = EventLog()
    let outcome = remover(log).remove(report(path: path, loaded: true), uid: 501)
    guard case .refused = outcome else { Issue.record("got \(outcome) for \(path)"); return }
    #expect(outcome.message != nil)
    #expect(log.events.isEmpty)
}

@Test func removedHasNoMessage() {
    #expect(RemovalOutcome.removed.message == nil)
}

@Test func bootoutArguments() {
    #expect(JobActions.bootoutArguments(label: "com.example.old", uid: 501) == ["bootout", "gui/501/com.example.old"])
}

@Test func removalConfirmationTextLoaded() {
    let text = JobActions.removalConfirmationText(for: report(loaded: true).definition, loaded: true, uid: 501)
    #expect(text == "This unloads the job (launchctl bootout) and moves \(plist) to the Trash. To undo, put the file back from the Trash and run: launchctl bootstrap gui/501 \(plist)")
}

@Test func removalConfirmationTextNotLoaded() {
    let text = JobActions.removalConfirmationText(for: report(loaded: false).definition, loaded: false, uid: 501)
    #expect(text == "This moves \(plist) to the Trash. To undo, put the file back from the Trash and run: launchctl bootstrap gui/501 \(plist)")
}
