import Foundation
import Testing
@testable import LaunchdLensCore

private func write(_ text: String, to name: String, in dir: URL) throws -> String {
    let url = dir.appendingPathComponent(name)
    try Data(text.utf8).write(to: url)
    return url.path
}

@Test func returnsLastNLines() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let path = try write((1...50).map { "line \($0)" }.joined(separator: "\n") + "\n", to: "a.log", in: dir)
    let lines = LogReader.tailLines(atPath: path, count: 3)
    #expect(lines == ["line 48", "line 49", "line 50"])
}

@Test func shortFileReturnsEverythingAndEmptyFileReturnsEmpty() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let short = try write("one\ntwo", to: "s.log", in: dir)
    let empty = try write("", to: "e.log", in: dir)
    #expect(LogReader.tailLines(atPath: short) == ["one", "two"])
    #expect(LogReader.tailLines(atPath: empty) == [])
}

@Test func hugeFileIsReadFromTheEndOnly() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let filler = String(repeating: "x", count: 99) + "\n"
    let body = String(repeating: filler, count: 50_000) + "last-a\nlast-b\n"   // ~5 MB
    let path = try write(body, to: "huge.log", in: dir)
    #expect(LogReader.tailLines(atPath: path, count: 2, maxBytes: 4096) == ["last-a", "last-b"])
}

@Test func unreadableFileIsNil() {
    #expect(LogReader.tailLines(atPath: "/nonexistent/launchdlens.log") == nil)
}

@Test func sectionsListStderrFirstDedupeAndSkipUnreadable() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    let err = try write("boom\n", to: "err.log", in: dir)
    let out = try write("fine\n", to: "out.log", in: dir)
    var job = JobDefinition(label: "com.example.backup", plistPath: "/x.plist")

    job.standardErrorPath = err; job.standardOutPath = out
    #expect(LogReader.sections(for: job) == [LogSection(path: err, lines: ["boom"]), LogSection(path: out, lines: ["fine"])])

    job.standardOutPath = err   // same file for both
    #expect(LogReader.sections(for: job) == [LogSection(path: err, lines: ["boom"])])

    job.standardErrorPath = "/nonexistent/err.log"; job.standardOutPath = out
    #expect(LogReader.sections(for: job) == [LogSection(path: out, lines: ["fine"])])
}
