import Testing
import Foundation
@testable import LaunchdLensCore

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


/// Real temp agents directory containing one real plist file, so the file-type/existence/identity checks run for real.
private final class Sandbox: @unchecked Sendable {
    let dir: URL
    let plist: String
    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ll-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        plist = dir.appendingPathComponent("com.example.old.plist").path
        try Data("x".utf8).write(to: URL(fileURLWithPath: plist))
    }
    deinit { try? FileManager.default.removeItem(at: dir) }

    func printOutput(path: String? = nil, usePlist: Bool = true) -> CommandResult {
        let shown = usePlist ? (path ?? plist) : path
        var lines = ["gui/501/com.example.old = {", "\tactive count = 0"]
        if let shown { lines.append("\tpath = \(shown)") }
        lines += ["\ttype = LaunchAgent", "\tstate = not running", "\tsome block = {",
                  "\t\tpath = /Users/example/nested/other.plist", "\t}", "}"]
        return CommandResult(status: 0, stdout: lines.joined(separator: "\n"))
    }

    func report(path: String? = nil, invalid: Bool = false, loaded: Bool, disabled: Bool = false) -> JobReport {
        let def = JobDefinition(label: "com.example.old", plistPath: path ?? plist, disabled: disabled, isInvalid: invalid)
        let live: LiveState? = loaded ? LiveState(state: "not running", runs: 1, lastExitCode: 0) : nil
        let status: JobStatus = invalid ? .invalidPlist : (disabled ? .disabled : (loaded ? .ok : .notLoaded))
        return JobReport(definition: def, live: live, status: status, hint: nil, schedule: "", isVendor: false)
    }

    func remover(_ log: EventLog, result: CommandResult = CommandResult(status: 0, stdout: ""),
                 print printResult: CommandResult? = nil, trashFails: Bool = false) -> JobRemover {
        JobRemover(runner: LoggingRunner(log: log, result: result, printResult: printResult ?? printOutput()),
                   trasher: LoggingTrasher(log: log, fail: trashFails),
                   agentsDirectory: dir)
    }

    func trashEvent() -> String { "trash \(plist)" }
}

@Test func loadedJobIsBootedOutThenTrashed() throws {
    let sb = try Sandbox(); let log = EventLog()
    #expect(sb.remover(log).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, sb.trashEvent()])
}

@Test func staleMenuReport_disabledJobThatIsLoadedIsBootedOut() throws {
    let sb = try Sandbox(); let log = EventLog()
    // menu report: disabled, no live state; launchd actually has it loaded
    let r = sb.report(loaded: false, disabled: true)
    #expect(r.status == .disabled && r.live == nil)
    #expect(sb.remover(log).remove(r, uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, sb.trashEvent()])
}

@Test func freshPrintNotFoundMeansTrashOnly() throws {
    let sb = try Sandbox(); let log = EventLog()
    #expect(sb.remover(log, print: notFound).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, sb.trashEvent()])
}

@Test func exit113MeansNotLoaded() throws {
    let sb = try Sandbox(); let log = EventLog()
    #expect(sb.remover(log, print: CommandResult(status: 113, stdout: "")).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, sb.trashEvent()])
}

@Test(arguments: [CommandResult(status: 127, stdout: ""), CommandResult(status: 5, stdout: "Operation not permitted")])
func indeterminatePrintIsRefused(printResult: CommandResult) throws {
    let sb = try Sandbox(); let log = EventLog()
    let outcome = sb.remover(log, print: printResult).remove(sb.report(loaded: true), uid: 501)
    #expect(outcome == .refused("Could not determine whether com.example.old is loaded (launchctl print exit \(printResult.status)); nothing was changed."))
    #expect(log.events == [printCmd])
}

@Test func loadedFromDifferentFileIsNotBootedOut() throws {
    let sb = try Sandbox(); let log = EventLog()
    let other = sb.dir.appendingPathComponent("other-copy.plist").path
    try Data("y".utf8).write(to: URL(fileURLWithPath: other))
    #expect(sb.remover(log, print: sb.printOutput(path: other)).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, sb.trashEvent()])
}

@Test func loadedWithNoPathLineIsBootedOut() throws {
    let sb = try Sandbox(); let log = EventLog()
    #expect(sb.remover(log, print: sb.printOutput(path: nil, usePlist: false)).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, sb.trashEvent()])
}

@Test func livePathThatDoesNotExistIsAssumedSameJob() throws {
    let sb = try Sandbox(); let log = EventLog()
    let out = sb.printOutput(path: "/Users/example/nowhere/gone.plist")
    #expect(sb.remover(log, print: out).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, sb.trashEvent()])
}

@Test func livePathViaSymlinkedDirectoryIsSameFile() throws {
    let sb = try Sandbox(); let log = EventLog()
    let linkDir = FileManager.default.temporaryDirectory.appendingPathComponent("ll-link-\(UUID().uuidString)")
    try FileManager.default.createSymbolicLink(at: linkDir, withDestinationURL: sb.dir)
    defer { try? FileManager.default.removeItem(at: linkDir) }
    let viaLink = linkDir.appendingPathComponent("com.example.old.plist").path
    #expect(sb.remover(log, print: sb.printOutput(path: viaLink)).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, sb.trashEvent()])
}

@Test func livePathDifferingOnlyInCaseIsSameFileOnCaseInsensitiveVolume() throws {
    let sb = try Sandbox(); let log = EventLog()
    let upper = sb.dir.appendingPathComponent("COM.EXAMPLE.OLD.plist").path
    guard FileManager.default.fileExists(atPath: upper) else { return }   // case-sensitive volume: nothing to assert
    #expect(sb.remover(log, print: sb.printOutput(path: upper)).remove(sb.report(loaded: true), uid: 501) == .removed)
    #expect(log.events == [printCmd, bootoutCmd, sb.trashEvent()])
}

@Test func parserReadsDepthOnePathAndIgnoresNested() throws {
    let sb = try Sandbox()
    #expect(LaunchctlPrintParser.parse(sb.printOutput().stdout).path == sb.plist)
    let onlyNested = "gui/501/x = {\n\tblock = {\n\t\tpath = /Users/example/nested/other.plist\n\t}\n}"
    #expect(LaunchctlPrintParser.parse(onlyNested).path == nil)
}

@Test func invalidPlistIsOnlyTrashed() throws {
    let sb = try Sandbox(); let log = EventLog()
    var r = sb.report(invalid: true, loaded: true)
    r.live = LiveState(state: "running", pid: 1)
    #expect(sb.remover(log).remove(r, uid: 501) == .removed)
    #expect(log.events == [sb.trashEvent()])
}

@Test(arguments: ["Could not find service \"x\" in domain", "Boot-out failed: 3: No such process", "no such process"])
func bootoutAlreadyGoneStillTrashes(output: String) throws {
    let sb = try Sandbox(); let log = EventLog()
    let outcome = sb.remover(log, result: CommandResult(status: 3, stdout: output)).remove(sb.report(loaded: true), uid: 501)
    #expect(outcome == .removed)
    #expect(log.events == [printCmd, bootoutCmd, sb.trashEvent()])
}

@Test func bootoutOtherFailureDoesNotTrash() throws {
    let sb = try Sandbox(); let log = EventLog()
    let outcome = sb.remover(log, result: CommandResult(status: 5, stdout: "Input/output error"))
        .remove(sb.report(loaded: true), uid: 501)
    guard case .bootoutFailed(let message) = outcome else { Issue.record("got \(outcome)"); return }
    #expect(message.contains("exit 5"))
    #expect(message.contains("com.example.old"))
    #expect(message.contains("Input/output error"))
    #expect(log.events == [printCmd, bootoutCmd])
}

@Test func trashFailureAfterUnloadSaysUnloaded() throws {
    let sb = try Sandbox(); let log = EventLog()
    let outcome = sb.remover(log, trashFails: true).remove(sb.report(loaded: true), uid: 501)
    #expect(outcome == .trashFailed("Unloaded com.example.old, but could not move \(sb.plist) to the Trash: disk on fire"))
}

@Test func trashFailureWhenBootoutSaidNotLoadedDoesNotClaimUnloaded() throws {
    let sb = try Sandbox(); let log = EventLog()
    let outcome = sb.remover(log, result: CommandResult(status: 3, stdout: "No such process"), trashFails: true)
        .remove(sb.report(loaded: true), uid: 501)
    #expect(outcome == .trashFailed("com.example.old is not loaded, but could not move \(sb.plist) to the Trash: disk on fire"))
}

@Test func trashFailureWithoutUnloadSaysSo() throws {
    let sb = try Sandbox(); let log = EventLog()
    let outcome = sb.remover(log, print: notFound, trashFails: true).remove(sb.report(loaded: false), uid: 501)
    #expect(outcome == .trashFailed("Could not move \(sb.plist) to the Trash: disk on fire"))
}

@Test func directoryNamedLikePlistIsRefused() throws {
    let sb = try Sandbox(); let log = EventLog()
    let sub = sb.dir.appendingPathComponent("dir.plist", isDirectory: true)
    try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
    guard case .refused = sb.remover(log).remove(sb.report(path: sub.path, loaded: true), uid: 501) else { Issue.record("not refused"); return }
    #expect(log.events.isEmpty)
}

@Test func missingPlistIsRefusedBeforeAnyCommand() throws {
    let sb = try Sandbox(); let log = EventLog()
    let gone = sb.dir.appendingPathComponent("gone.plist").path
    #expect(sb.remover(log).remove(sb.report(path: gone, loaded: true), uid: 501) == .refused("\(gone) no longer exists; nothing was changed."))
    #expect(log.events.isEmpty)
}

@Test func brokenSymlinkCountsAsExistingAndIsTrashed() throws {
    let sb = try Sandbox(); let log = EventLog()
    let link = sb.dir.appendingPathComponent("broken.plist")
    try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "/Users/example/nowhere")
    #expect(sb.remover(log, print: notFound).remove(sb.report(path: link.path, loaded: false), uid: 501) == .removed)
    #expect(log.events == [printCmd, "trash \(link.path)"])
}

@Test(arguments: [
    "/tmp/com.example.old.plist",
    "SUB/com.example.old.plist",
    "UP/com.example.old.plist",
    "DIR/com.example.old.txt",
    "DIR/.plist/../x",
    "DIR",
    "EVIL/com.example.old.plist",
])
func pathOutsideAgentsDirectoryIsRefused(template: String) throws {
    let sb = try Sandbox(); let log = EventLog()
    let d = sb.dir.path
    let path = template.replacingOccurrences(of: "SUB", with: d + "/sub")
        .replacingOccurrences(of: "UP", with: d + "/..")
        .replacingOccurrences(of: "EVIL", with: d + "Evil")
        .replacingOccurrences(of: "DIR", with: d)
    let outcome = sb.remover(log).remove(sb.report(path: path, loaded: true), uid: 501)
    guard case .refused = outcome else { Issue.record("got \(outcome) for \(path)"); return }
    #expect(log.events.isEmpty)
}

@Test func removedHasNoMessage() {
    #expect(RemovalOutcome.removed.message == nil)
}

@Test func bootoutArguments() {
    #expect(JobActions.bootoutArguments(label: "com.example.old", uid: 501) == ["bootout", "gui/501/com.example.old"])
}

private let fakePlist = "/Users/example/Library/LaunchAgents/com.example.old.plist"

@Test func removalConfirmationTextValidPlist() {
    let def = JobDefinition(label: "com.example.old", plistPath: fakePlist)
    #expect(JobActions.removalConfirmationText(for: def, uid: 501) == "This unloads the job if it is loaded from this file (launchctl bootout) and moves \(fakePlist) to the Trash. To undo, put the file back from the Trash (and, if it was loaded, run: launchctl bootstrap gui/501 \(fakePlist)).")
}

@Test func removalConfirmationTextInvalidPlist() {
    let def = JobDefinition(label: "com.example.old", plistPath: fakePlist, isInvalid: true)
    #expect(JobActions.removalConfirmationText(for: def, uid: 501) == "This moves \(fakePlist) to the Trash. To undo, put the file back from the Trash.")
}
