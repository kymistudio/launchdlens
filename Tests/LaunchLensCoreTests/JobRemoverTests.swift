import Testing
import Foundation
@testable import LaunchLensCore

private final class EventLog: @unchecked Sendable { var events: [String] = [] }

private struct LoggingRunner: CommandRunner {
    let log: EventLog
    let result: CommandResult          // result of bootout
    let printResult: CommandResult     // result of the fresh `launchctl print`
    func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        log.events.append("run " + ([executable] + arguments).joined(separator: " "))
        return arguments.first == "print" ? printResult : result
    }
}

private let printCmd = "run /bin/launchctl print gui/501/com.example.old"
private let bootoutCmd = "run /bin/launchctl bootout gui/501/com.example.old"
private func printOutput(path: String? = plist) -> CommandResult {
    var lines = ["gui/501/com.example.old = {", "\tactive count = 0"]
    if let path { lines.append("\tpath = \(path)") }
    lines += ["\ttype = LaunchAgent", "\tstate = not running", "\tsome block = {",
              "\t\tpath = /Users/example/nested/other.plist", "\t}", "}"]
    return CommandResult(status: 0, stdout: lines.joined(separator: "\n"))
}
private let notFound = CommandResult(status: 113, stdout: "Could not find service \"com.example.old\" in domain for user gui: 501")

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
                     print printResult: CommandResult? = nil, trashFails: Bool = false) -> JobRemover {
    JobRemover(runner: LoggingRunner(log: log, result: result, printResult: printResult ?? printOutput()),
               trasher: LoggingTrasher(log: log, fail: trashFails),
               agentsDirectory: dir)
}

@Test func loadedJobIsBootedOutThenTrashed() {
    let log = EventLog()
    let outcome = remover(log).remove(report(loaded: true), uid: 501)
    #expect(outcome == .removed)
    #expect(log.events == [printCmd, bootoutCmd, "trash \(plist)"])
}

@Test func staleMenuReportDoesNotMatter_disabledJobThatIsLoadedIsBootedOut() {
    let log = EventLog()
    // menu report says not loaded (live == nil), but launchd has it
    #expect(remover(log).remove(report(loaded: false), uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, "trash \(plist)"])
}

@Test func freshPrintNotFoundMeansTrashOnly() {
    let log = EventLog()
    // menu report says loaded, but the fresh print says it is gone
    #expect(remover(log, print: notFound).remove(report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, "trash \(plist)"])
}

@Test func loadedFromOtherPathIsNotBootedOut() {
    let log = EventLog()
    let other = printOutput(path: "/Users/example/Library/LaunchAgents/other-copy.plist")
    #expect(remover(log, print: other).remove(report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, "trash \(plist)"])
}

@Test func loadedWithNoPathLineIsBootedOut() {
    let log = EventLog()
    #expect(remover(log, print: printOutput(path: nil)).remove(report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, "trash \(plist)"])
}

@Test func parserReadsDepthOnePathAndIgnoresNested() {
    #expect(LaunchctlPrintParser.parse(printOutput().stdout).path == plist)
    let onlyNested = "gui/501/x = {\n\tblock = {\n\t\tpath = /Users/example/nested/other.plist\n\t}\n}"
    #expect(LaunchctlPrintParser.parse(onlyNested).path == nil)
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
    #expect(log.events == [printCmd, bootoutCmd, "trash \(plist)"])
}

@Test func bootoutOtherFailureDoesNotTrash() {
    let log = EventLog()
    let outcome = remover(log, result: CommandResult(status: 5, stdout: "Input/output error"))
        .remove(report(loaded: true), uid: 501)
    guard case .bootoutFailed(let message) = outcome else { Issue.record("got \(outcome)"); return }
    #expect(message.contains("exit 5"))
    #expect(message.contains("com.example.old"))
    #expect(message.contains("Input/output error"))
    #expect(log.events == [printCmd, bootoutCmd])
}

@Test func trashFailureIsReported() {
    let log = EventLog()
    let outcome = remover(log, trashFails: true).remove(report(loaded: true), uid: 501)
    #expect(outcome == .trashFailed("Unloaded com.example.old, but could not move \(plist) to the Trash: disk on fire"))
    #expect(outcome.message == "Unloaded com.example.old, but could not move \(plist) to the Trash: disk on fire")
}

@Test func trashFailureWithoutUnloadSaysSo() {
    let log = EventLog()
    let outcome = remover(log, print: notFound, trashFails: true).remove(report(loaded: false), uid: 501)
    #expect(outcome == .trashFailed("Could not move \(plist) to the Trash: disk on fire"))
}

@Test func directoryNamedLikePlistIsRefused() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ll-\(UUID().uuidString)")
    let sub = tmp.appendingPathComponent("com.example.old.plist", isDirectory: true)
    try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let log = EventLog()
    let r = JobRemover(runner: LoggingRunner(log: log, result: CommandResult(status: 0, stdout: ""), printResult: printOutput()),
                       trasher: LoggingTrasher(log: log), agentsDirectory: tmp)
    guard case .refused = r.remove(report(path: sub.path, loaded: true), uid: 501) else { Issue.record("not refused"); return }
    #expect(log.events.isEmpty)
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

@Test func removalConfirmationTextValidPlist() {
    let text = JobActions.removalConfirmationText(for: report(loaded: true).definition, uid: 501)
    #expect(text == "This unloads the job if it is loaded from this file (launchctl bootout) and moves \(plist) to the Trash. To undo, put the file back from the Trash (and, if it was loaded, run: launchctl bootstrap gui/501 \(plist)).")
}

@Test func removalConfirmationTextInvalidPlist() {
    let text = JobActions.removalConfirmationText(for: report(invalid: true, loaded: false).definition, uid: 501)
    #expect(text == "This moves \(plist) to the Trash. To undo, put the file back from the Trash.")
}
