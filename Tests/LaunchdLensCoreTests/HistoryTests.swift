import Foundation
import Testing
@testable import LaunchdLensCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Test func firstSightingStoresStateWithoutAnEvent() {
    var h = History()
    h.record(label: "com.example.backup", runs: 4, exitCode: 127, at: t0, notified: false)
    let entry = h.labels["com.example.backup"]
    #expect(entry?.lastRuns == 4)
    #expect(entry?.lastExitCode == 127)
    #expect(entry?.events.isEmpty == true)
    #expect(entry?.lastNotifiedRuns == nil)
}

@Test func increasingRunsAppendsAnEventAtPollTime() {
    var h = History()
    h.record(label: "a", runs: 4, exitCode: 0, at: t0, notified: false)
    h.record(label: "a", runs: 5, exitCode: 1, at: t0 + 60, notified: true)
    let entry = h.labels["a"]
    #expect(entry?.events == [RunEvent(runs: 5, exitCode: 1, observedAt: t0 + 60)])
    #expect(entry?.lastNotifiedRuns == 5)
}

@Test func sameOrLowerRunsAppendNothing() {
    var h = History()
    h.record(label: "a", runs: 4, exitCode: 0, at: t0, notified: false)
    h.record(label: "a", runs: 4, exitCode: 0, at: t0 + 60, notified: false)
    h.record(label: "a", runs: 1, exitCode: 0, at: t0 + 120, notified: false)   // counter reset after reboot
    #expect(h.labels["a"]?.events.isEmpty == true)
    #expect(h.labels["a"]?.lastRuns == 1)
}

@Test func keepsAtMostFiftyEventsPerLabel() {
    var h = History()
    h.record(label: "a", runs: 0, exitCode: nil, at: t0, notified: false)
    for run in 1...60 { h.record(label: "a", runs: run, exitCode: 0, at: t0 + Double(run), notified: false) }
    let events = h.labels["a"]!.events
    #expect(events.count == History.maxEvents)
    #expect(events.first?.runs == 11)
    #expect(events.last?.runs == 60)
}

@Test func saveAndLoadRoundTripCreatingDirectories() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appendingPathComponent("nested/LaunchdLens/history.json")
    var h = History()
    h.record(label: "a", runs: 1, exitCode: 0, at: t0, notified: false)
    h.record(label: "a", runs: 2, exitCode: 1, at: t0 + 60, notified: true)
    try h.save(to: url)
    #expect(History.load(from: url) == h)
}

@Test func missingOrCorruptFileLoadsEmpty() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    #expect(History.load(from: dir.appendingPathComponent("nope.json")) == History())
    let bad = dir.appendingPathComponent("bad.json")
    try Data("{not json".utf8).write(to: bad)
    #expect(History.load(from: bad) == History())
}

@Test func counterDecreaseClearsLastNotifiedRunsAndKeepsEvents() {
    var h = History()
    h.record(label: "a", runs: 4, exitCode: 0, at: t0, notified: false)
    h.record(label: "a", runs: 5, exitCode: 1, at: t0 + 60, notified: true)
    h.record(label: "a", runs: 1, exitCode: 0, at: t0 + 120, notified: false)
    #expect(h.labels["a"]?.lastNotifiedRuns == nil)
    #expect(h.labels["a"]?.events.count == 1)
    #expect(h.labels["a"]?.lastRuns == 1)
}

private func corruptFiles(in dir: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasPrefix("history.json.corrupt-") }
}

@Test(arguments: ["garbage\u{1}\u{2}bytes", "{}", "{\"labels\":[1,2]}"])
func undecodableFileIsMovedAsideAndLoadsEmpty(content: String) throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appendingPathComponent("history.json")
    try Data(content.utf8).write(to: url)
    #expect(History.load(from: url) == History())
    #expect(!FileManager.default.fileExists(atPath: url.path))
    let moved = corruptFiles(in: dir)
    #expect(moved.count == 1)
    if let name = moved.first {
        #expect(try Data(contentsOf: dir.appendingPathComponent(name)) == Data(content.utf8))
        #expect(Int(name.dropFirst("history.json.corrupt-".count)) != nil)
    }
}

@Test func missingFileLoadsEmptyAndCreatesNothing() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    #expect(History.load(from: dir.appendingPathComponent("history.json")) == History())
    #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
}

@Test func oldHistoryJSONWithoutHandledRunsStillDecodes() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appendingPathComponent("history.json")
    let json = """
    {"labels":{"a":{"lastRuns":4,"lastExitCode":127,"observedAt":"2027-01-15T08:00:00Z","events":[]}}}
    """
    try Data(json.utf8).write(to: url)
    let h = History.load(from: url)
    #expect(h.labels["a"]?.lastRuns == 4)
    #expect(h.labels["a"]?.handledRuns == nil)
    #expect(FileManager.default.fileExists(atPath: url.path))   // decoded, so not moved aside
}

@Test func markHandledNeedsAnEntryWithMatchingRuns() {
    var h = History()
    // Bind results first: Swift Testing rejects mutating calls inside #expect.
    let unknown = h.markHandled(label: "a", runs: 4)              // unknown label
    #expect(!unknown)
    h.record(label: "a", runs: 4, exitCode: 127, at: t0, notified: true)
    let movedOn = h.markHandled(label: "a", runs: 3)              // the job has moved on
    #expect(!movedOn)
    #expect(h.labels["a"]?.handledRuns == nil)
    let marked = h.markHandled(label: "a", runs: 4)
    #expect(marked)
    #expect(h.labels["a"]?.handledRuns == 4)
}

@Test func recordWithTheSameRunsKeepsTheMark() {
    var h = History()
    h.record(label: "a", runs: 4, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "a", runs: 4)
    h.record(label: "a", runs: 4, exitCode: 127, at: t0 + 60, notified: false)
    #expect(h.labels["a"]?.handledRuns == 4)
}

@Test func recordWithIncreasedRunsClearsTheMark() {
    var h = History()
    h.record(label: "a", runs: 4, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "a", runs: 4)
    h.record(label: "a", runs: 5, exitCode: 127, at: t0 + 60, notified: true)
    #expect(h.labels["a"]?.handledRuns == nil)
}

@Test func recordWithDecreasedRunsAfterRebootClearsTheMark() {
    var h = History()
    h.record(label: "a", runs: 4, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "a", runs: 4)
    h.record(label: "a", runs: 1, exitCode: 127, at: t0 + 60, notified: false)
    #expect(h.labels["a"]?.handledRuns == nil)
}

@Test func unmarkHandledClearsTheMark() {
    var h = History()
    // Bind results first: Swift Testing rejects mutating calls inside #expect.
    let unknown = h.unmarkHandled(label: "a")                     // unknown label
    #expect(!unknown)
    h.record(label: "a", runs: 4, exitCode: 127, at: t0, notified: true)
    let nothingMarked = h.unmarkHandled(label: "a")               // nothing marked
    #expect(!nothingMarked)
    h.markHandled(label: "a", runs: 4)
    let unmarked = h.unmarkHandled(label: "a")
    #expect(unmarked)
    #expect(h.labels["a"]?.handledRuns == nil)
}

@Test func handledRunsSurvivesSaveAndLoad() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appendingPathComponent("history.json")
    var h = History()
    h.record(label: "a", runs: 4, exitCode: 127, at: t0, notified: true)
    h.markHandled(label: "a", runs: 4)
    try h.save(to: url)
    #expect(History.load(from: url).labels["a"]?.handledRuns == 4)
    #expect(History.read(from: url) == h)
}

@Test func readNeverMovesACorruptFileAside() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appendingPathComponent("history.json")
    try Data("{not json".utf8).write(to: url)
    #expect(History.read(from: url) == History())
    #expect(try Data(contentsOf: url) == Data("{not json".utf8))
    #expect(corruptFiles(in: dir).isEmpty)
}

@Test func readOfAMissingFileIsEmptyAndCreatesNothing() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    #expect(History.read(from: dir.appendingPathComponent("history.json")) == History())
    #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
}

@Test func legacyJSONWithoutBootTimeDecodes() throws {
    let json = #"{"labels":{}}"#
    let decoder = JSONDecoder()
    let h = try decoder.decode(History.self, from: Data(json.utf8))
    #expect(h.bootTime == nil)
}

@Test func bootTimeRoundTrips() throws {
    var h = History()
    h.bootTime = Date(timeIntervalSince1970: 1_799_000_000)
    let url = try makeTempDir().appendingPathComponent("h.json")
    try h.save(to: url)
    #expect(History.read(from: url).bootTime == h.bootTime)
}
