import Foundation
import Testing
@testable import LaunchdLensCore

@Test func parsesAllSupportedKeys() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist([
        "Label": "com.example.backup",
        "ProgramArguments": ["/bin/bash", "/Users/example/bin/backup.sh"],
        "StandardOutPath": "/Users/example/Library/Logs/backup.out.log",
        "StandardErrorPath": "/Users/example/Library/Logs/backup.err.log",
        "StartInterval": 3600,
        "StartCalendarInterval": [["Hour": 4, "Minute": 0], ["Hour": 16, "Minute": 30]],
        "RunAtLoad": true,
        "KeepAlive": ["SuccessfulExit": false],
        "Disabled": false,
    ], named: "com.example.backup.plist", in: dir)

    let jobs = PlistDiscovery.discover(in: dir)
    #expect(jobs.count == 1)
    let job = jobs[0]
    #expect(job.label == "com.example.backup")
    #expect(job.plistPath == dir.appendingPathComponent("com.example.backup.plist").path)
    #expect(job.programArguments == ["/bin/bash", "/Users/example/bin/backup.sh"])
    #expect(job.executablePath == "/bin/bash")
    #expect(job.standardOutPath == "/Users/example/Library/Logs/backup.out.log")
    #expect(job.standardErrorPath == "/Users/example/Library/Logs/backup.err.log")
    #expect(job.startInterval == 3600)
    #expect(job.calendar == [["Hour": 4, "Minute": 0], ["Hour": 16, "Minute": 30]])
    #expect(job.runAtLoad)
    #expect(job.keepAlive)
    #expect(!job.disabled)
    #expect(!job.isInvalid)
}

@Test func programKeyWinsAndCalendarDictBecomesOneEntry() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist([
        "Label": "com.example.tool",
        "Program": "/usr/local/bin/tool",
        "ProgramArguments": ["tool", "--flag"],
        "StartCalendarInterval": ["Hour": 3, "Minute": 0, "Weekday": 6],
        "Disabled": true,
    ], named: "com.example.tool.plist", in: dir)

    let job = PlistDiscovery.discover(in: dir)[0]
    #expect(job.executablePath == "/usr/local/bin/tool")
    #expect(job.calendar == [["Hour": 3, "Minute": 0, "Weekday": 6]])
    #expect(job.disabled)
    #expect(!job.keepAlive)
}

@Test func unparseablePlistBecomesInvalidJobNamedAfterFile() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    try Data("this is not a plist".utf8).write(to: dir.appendingPathComponent("com.example.broken.plist"))

    let jobs = PlistDiscovery.discover(in: dir)
    #expect(jobs.count == 1)
    #expect(jobs[0].label == "com.example.broken")
    #expect(jobs[0].isInvalid)
}

@Test func ignoresNonPlistFilesAndSortsByLabel() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist(["Label": "com.example.zeta"], named: "z.plist", in: dir)
    try writePlist(["Label": "com.example.alpha"], named: "a.plist", in: dir)
    try Data("x".utf8).write(to: dir.appendingPathComponent("notes.txt"))

    #expect(PlistDiscovery.discover(in: dir).map(\.label) == ["com.example.alpha", "com.example.zeta"])
}

@Test func missingDirectoryYieldsNoJobs() {
    let missing = URL(fileURLWithPath: "/nonexistent/launchdlens-\(UUID().uuidString)")
    #expect(PlistDiscovery.discover(in: missing).isEmpty)
}

@Test func plistWithoutLabelOrEmptyIsInvalid() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist([:], named: "empty.plist", in: dir)
    try writePlist(["ProgramArguments": ["/bin/true"]], named: "nolabel.plist", in: dir)
    let jobs = PlistDiscovery.discover(in: dir)
    #expect(jobs.count == 2)
    #expect(jobs.allSatisfy { $0.isInvalid })
}

@Test func emptyDictPlistIsAnEmptyPlaceholder() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist([:], named: "com.example.keystone.agent.plist", in: dir)
    let jobs = PlistDiscovery.discover(in: dir)
    #expect(jobs.count == 1)
    #expect(jobs[0].label == "com.example.keystone.agent")
    #expect(jobs[0].isInvalid)
    #expect(jobs[0].isEmptyPlaceholder)
}

@Test func plistWithKeysButNoLabelIsNotAPlaceholder() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist(["ProgramArguments": ["/bin/true"]], named: "nolabel.plist", in: dir)
    let job = PlistDiscovery.discover(in: dir)[0]
    #expect(job.isInvalid)
    #expect(!job.isEmptyPlaceholder)
}

@Test func unparseableFileIsNotAPlaceholder() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try Data("this is not a plist".utf8).write(to: dir.appendingPathComponent("broken.plist"))
    let job = PlistDiscovery.discover(in: dir)[0]
    #expect(job.isInvalid)
    #expect(!job.isEmptyPlaceholder)
}

@Test func validJobIsNotAPlaceholder() throws {
    let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try writePlist(["Label": "com.example.ok"], named: "ok.plist", in: dir)
    #expect(!PlistDiscovery.discover(in: dir)[0].isEmptyPlaceholder)
}
