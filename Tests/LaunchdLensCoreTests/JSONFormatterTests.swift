import Foundation
import Testing
@testable import LaunchdLensCore

private let failed = JobReport(
    definition: JobDefinition(
        label: "com.example.backup", plistPath: "/Users/example/Library/LaunchAgents/com.example.backup.plist",
        programArguments: ["/bin/bash", "/Users/example/bin/job.sh"],
        standardErrorPath: "/Users/example/Library/Logs/backup.err.log"),
    live: LiveState(state: "not running", runs: 4, lastExitCode: 127),
    status: .failed(127),
    hint: Hint(short: "command not found", full: "command not found — use absolute paths"),
    schedule: "daily 04:00", isVendor: false)

@Test func listIsAnArrayOfJobObjects() throws {
    let text = JSONFormatter.list([failed])
    #expect(text.hasSuffix("\n"))
    let array = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [[String: Any]])
    #expect(array.count == 1)
    let job = array[0]
    #expect(job["label"] as? String == "com.example.backup")
    #expect(job["status"] as? String == "failed")
    #expect(job["exitCode"] as? Int == 127)
    #expect(job["runs"] as? Int == 4)
    #expect(job["schedule"] as? String == "daily 04:00")
    #expect(job["hint"] as? String == "command not found — use absolute paths")
    #expect(job["vendor"] as? Bool == false)
    #expect(job["signal"] == nil)
}

@Test func showIncludesLogSections() throws {
    let text = JSONFormatter.show(failed, logs: [LogSection(path: "/Users/example/Library/Logs/backup.err.log", lines: ["boom"])])
    let object = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    let log = try #require(object["log"] as? [[String: Any]])
    #expect(log[0]["path"] as? String == "/Users/example/Library/Logs/backup.err.log")
    #expect(log[0]["lines"] as? [String] == ["boom"])
    #expect(object["label"] as? String == "com.example.backup")
}

@Test func jsonCarriesTheHandledFlagInListAndShow() throws {
    var handled = failed
    handled.isHandled = true
    let list = try #require(try JSONSerialization.jsonObject(
        with: Data(JSONFormatter.list([failed, handled]).utf8)) as? [[String: Any]])
    #expect(list[0]["handled"] as? Bool == false)
    #expect(list[1]["handled"] as? Bool == true)
    let show = try #require(try JSONSerialization.jsonObject(
        with: Data(JSONFormatter.show(handled, logs: []).utf8)) as? [String: Any])
    #expect(show["handled"] as? Bool == true)
}
