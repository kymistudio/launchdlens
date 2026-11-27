import Foundation
import Testing
@testable import LaunchdLensCore

// `fixedNow` is Friday 2026-11-27 10:30:45 Asia/Taipei.
private let home = "/Users/example"

private func infoReport(
    _ status: JobStatus = .ok,
    calendar: [[String: Int]] = [], interval: Int? = nil, keepAlive: Bool = false, runAtLoad: Bool = false,
    program: String? = nil, args: [String] = ["/bin/zsh", "-i", "/Users/example/scripts/run_daily.sh"]
) -> JobReport {
    JobReport(
        definition: JobDefinition(
            label: "com.example.job", plistPath: "/Users/example/Library/LaunchAgents/com.example.job.plist",
            program: program, programArguments: args, startInterval: interval, calendar: calendar,
            runAtLoad: runAtLoad, keepAlive: keepAlive),
        live: nil, status: status, hint: nil, schedule: "", isVendor: false)
}

private func info(_ report: JobReport, history: LabelHistory? = nil) -> JobInfo {
    JobInfo.make(report: report, history: history, now: fixedNow, calendar: taipeiCalendar, homeDirectory: home)
}

private func entry(_ events: [RunEvent]) -> LabelHistory {
    LabelHistory(lastRuns: events.last?.runs ?? 0, lastExitCode: events.last?.exitCode,
                 observedAt: events.last?.observedAt ?? fixedNow, lastNotifiedRuns: nil, events: events)
}

// MARK: Next rules, one test per row (first match wins)

@Test func jobInfoNextNotLoadedDisabledAndInvalidShowNotLoadedEvenWithASchedule() {
    let daily = [["Hour": 4, "Minute": 0]]
    #expect(info(infoReport(.notLoaded, calendar: daily)).next == "not loaded")
    #expect(info(infoReport(.disabled, calendar: daily)).next == "not loaded")
    #expect(info(infoReport(.invalidPlist, calendar: daily)).next == "not loaded")
}

@Test func jobInfoNextCalendarShowsTheNextMatchingTime() {
    #expect(info(infoReport(calendar: [["Hour": 4, "Minute": 0]])).next == "tomorrow 04:00")
    #expect(info(infoReport(.running, calendar: [["Hour": 16, "Minute": 0]])).next == "today 16:00")
    #expect(info(infoReport(.failed(1), calendar: [["Weekday": 1, "Hour": 9, "Minute": 0]])).next == "Mon 09:00")
    #expect(info(infoReport(.neverRun, calendar: [["Month": 3, "Day": 5, "Hour": 6, "Minute": 7]])).next == "Mar 5 06:07")
}

@Test func jobInfoNextCalendarWithNoMatchWithinTheHorizonIsNotScheduled() {
    #expect(info(infoReport(calendar: [["Month": 2, "Day": 30, "Hour": 4, "Minute": 0]])).next == "not scheduled")
}

@Test func jobInfoNextIntervalShowsTheInterval() {
    #expect(info(infoReport(interval: 300)).next == "every 5 min")
    #expect(info(infoReport(interval: 3600)).next == "every 1 hr")
    #expect(info(infoReport(interval: 45)).next == "every 45s")
}

@Test func jobInfoNextKeepAlive() {
    #expect(info(infoReport(keepAlive: true)).next == "kept alive")
}

@Test func jobInfoNextRunAtLoadOnly() {
    #expect(info(infoReport(runAtLoad: true)).next == "at next login")
}

@Test func jobInfoNextOtherwiseNotScheduled() {
    #expect(info(infoReport()).next == "not scheduled")
}

@Test func jobInfoNextRulePrecedence() {
    #expect(info(infoReport(calendar: [["Hour": 4, "Minute": 0]], interval: 300, keepAlive: true, runAtLoad: true)).next
        == "tomorrow 04:00")
    #expect(info(infoReport(interval: 300, keepAlive: true, runAtLoad: true)).next == "every 5 min")
    #expect(info(infoReport(keepAlive: true, runAtLoad: true)).next == "kept alive")
}

// MARK: Last run

@Test func jobInfoLastRunUsesTheNewestEventAndShowsOkOrTheExitCode() {
    let events = [
        RunEvent(runs: 3, exitCode: 1, observedAt: taipei(2026, 11, 25, 4, 44)),
        RunEvent(runs: 4, exitCode: 0, observedAt: taipei(2026, 11, 27, 4, 44)),
    ]
    #expect(info(infoReport(), history: entry(events)).lastRun == "about 04:44 today · ok")

    let failing = events + [RunEvent(runs: 5, exitCode: 1, observedAt: taipei(2026, 11, 26, 23, 50))]
    #expect(info(infoReport(), history: entry(failing)).lastRun == "about 23:50 yesterday · exit 1")

    let older = [RunEvent(runs: 2, exitCode: 127, observedAt: taipei(2026, 11, 25, 4, 44))]
    #expect(info(infoReport(), history: entry(older)).lastRun == "about Nov 25 04:44 · exit 127")
}

@Test func jobInfoLastRunWithoutAnExitCodeIsUnknown() {
    let events = [RunEvent(runs: 2, exitCode: nil, observedAt: taipei(2026, 11, 27, 9, 0))]
    #expect(info(infoReport(), history: entry(events)).lastRun == "about 09:00 today · unknown")
}

@Test func jobInfoLastRunWithoutEventsIsNotSeenYet() {
    #expect(info(infoReport(), history: nil).lastRun == "not seen yet")
    #expect(info(infoReport(), history: entry([])).lastRun == "not seen yet")
}

// MARK: Command and lines

@Test func jobInfoCommandAndLines() {
    let events = [RunEvent(runs: 4, exitCode: 0, observedAt: taipei(2026, 11, 27, 4, 44))]
    let result = info(infoReport(calendar: [["Hour": 4, "Minute": 0]]), history: entry(events))
    #expect(result.command == "/bin/zsh -i ~/scripts/run_daily.sh")
    #expect(result.lines == [
        "Next: tomorrow 04:00",
        "Last run: about 04:44 today · ok",
        "Command: /bin/zsh -i ~/scripts/run_daily.sh",
    ])
}

@Test func jobInfoOmitsTheCommandLineWhenThereIsNoProgram() {
    let result = info(infoReport(args: []))
    #expect(result.command == nil)
    #expect(result.lines == ["Next: not scheduled", "Last run: not seen yet"])
}

@Test func jobInfoSystemCalendarIsGregorian() {
    #expect(JobInfo.systemCalendar().identifier == .gregorian)
}
