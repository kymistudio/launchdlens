import Testing
@testable import LaunchdLensCore

private func report(_ label: String, _ status: JobStatus, runs: Int?, schedule: String = "daily 04:00",
                    hint: Hint? = nil) -> JobReport {
    JobReport(
        definition: JobDefinition(
            label: label, plistPath: "/Users/example/Library/LaunchAgents/\(label).plist",
            programArguments: ["/bin/bash", "/Users/example/bin/job.sh"]),
        live: LiveState(runs: runs, lastExitCode: { if case .failed(let c) = status { return c } else { return nil } }()),
        status: status, hint: hint, schedule: schedule, isVendor: false)
}

@Test func tableShowsSymbolLabelScheduleRunsExitAndShortHint() {
    let text = TableFormatter.render([
        report("com.example.backup", .failed(127), runs: 4,
               hint: Hint(short: "command not found", full: "full")),
        report("com.example.sync", .ok, runs: 12),
    ], hiddenVendorCount: 0)
    let lines = text.split(separator: "\n").map(String.init)
    #expect(lines.count == 3)
    #expect(lines[0].contains("LABEL") && lines[0].contains("HINT"))
    #expect(lines[1].hasPrefix("✗  com.example.backup"))
    #expect(lines[1].contains("daily 04:00"))
    #expect(lines[1].contains("127"))
    #expect(lines[1].hasSuffix("command not found"))
    #expect(lines[2].hasPrefix("✓  com.example.sync"))
    #expect(lines.allSatisfy { !$0.hasSuffix(" ") })
}

@Test func footerCountsHiddenVendorJobs() {
    let text = TableFormatter.render([report("a", .ok, runs: 1)], hiddenVendorCount: 3)
    #expect(text.hasSuffix("3 vendor jobs hidden (use --all to show)\n"))
    #expect(TableFormatter.render([report("a", .ok, runs: 1)], hiddenVendorCount: 1)
        .hasSuffix("1 vendor job hidden (use --all to show)\n"))
}

@Test func emptyListSaysSo() {
    #expect(TableFormatter.render([], hiddenVendorCount: 0) == "No jobs to show.\n")
}

@Test func detailShowsEverythingAndLogTail() {
    let r = report("com.example.backup", .failed(127), runs: 4,
                   hint: Hint(short: "command not found", full: "command not found — use absolute paths"))
    let text = DetailFormatter.render(r, logs: [
        LogSection(path: "/Users/example/Library/Logs/backup.err.log", lines: ["backup.sh: line 3: rclone: command not found"]),
        LogSection(path: "/Users/example/Library/Logs/empty.log", lines: []),
    ])
    #expect(text.contains("com.example.backup\n"))
    #expect(text.contains("Status:   failed (exit 127)"))
    #expect(text.contains("Schedule: daily 04:00"))
    #expect(text.contains("Runs:     4"))
    #expect(text.contains("Plist:    /Users/example/Library/LaunchAgents/com.example.backup.plist"))
    #expect(text.contains("Program:  /bin/bash /Users/example/bin/job.sh"))
    #expect(text.contains("Hint:     command not found — use absolute paths"))
    #expect(text.contains("Log: /Users/example/Library/Logs/backup.err.log\n  backup.sh: line 3: rclone: command not found"))
    #expect(text.contains("Log: /Users/example/Library/Logs/empty.log\n  (empty)"))
}

@Test func handledRowUsesTildeAndPutsHandledBeforeTheHint() {
    var withHint = report("com.example.backup", .failed(127), runs: 4,
                          hint: Hint(short: "command not found", full: "full"))
    withHint.isHandled = true
    var noHint = report("com.example.other", .killed(9), runs: 2)
    noHint.isHandled = true
    let lines = TableFormatter.render([withHint, noHint], hiddenVendorCount: 0)
        .split(separator: "\n").map(String.init)
    #expect(lines[1].hasPrefix("~  com.example.backup"))
    #expect(lines[1].hasSuffix("handled · command not found"))
    #expect(lines[2].hasPrefix("~  com.example.other"))
    #expect(lines[2].hasSuffix("handled"))
    #expect(lines.allSatisfy { !$0.hasSuffix(" ") })
}

@Test func detailShowsHandledLineOnlyWhenHandled() {
    var r = report("com.example.backup", .failed(127), runs: 4)
    #expect(!DetailFormatter.render(r, logs: []).contains("Handled:"))
    r.isHandled = true
    let text = DetailFormatter.render(r, logs: [])
    #expect(text.contains("  Status:   failed (exit 127)\n"))
    #expect(text.contains("  Handled:  yes\n"))
}

@Test func detailShowsNextAndLastRunUnderScheduleOnlyWhenInfoIsGiven() {
    let r = report("com.example.backup", .ok, runs: 4)
    #expect(!DetailFormatter.render(r, logs: []).contains("Next:"))
    let info = JobInfo(next: "tomorrow 04:00", lastRun: "about 04:44 today · ok", command: "/bin/true")
    let text = DetailFormatter.render(r, logs: [], info: info)
    #expect(text.contains("  Schedule: daily 04:00\n  Next:     tomorrow 04:00\n  Last run: about 04:44 today · ok\n  Runs:"))
    #expect(!text.contains("Command:"))   // the CLI already prints "Program:"
}
