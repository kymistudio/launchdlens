import Foundation
import Testing
@testable import LaunchdLensCore

// `fixedNow` is Friday 2026-11-27 10:30:45 Asia/Taipei.

// MARK: next time

@Test func infoNextTimeToday() {
    #expect(InfoFormat.nextTime(taipei(2026, 11, 27, 16, 0), now: fixedNow, calendar: taipeiCalendar) == "today 16:00")
}

@Test func infoNextTimeTomorrowIncludingAcrossMidnight() {
    #expect(InfoFormat.nextTime(taipei(2026, 11, 28, 4, 0), now: fixedNow, calendar: taipeiCalendar) == "tomorrow 04:00")
    // 23:59 now, a run at 00:05 is "tomorrow", not "today".
    #expect(InfoFormat.nextTime(taipei(2026, 11, 28, 0, 5), now: taipei(2026, 11, 27, 23, 59),
                                calendar: taipeiCalendar) == "tomorrow 00:05")
}

@Test func infoNextTimeWithinTheNextWeekUsesTheWeekdayName() {
    #expect(InfoFormat.nextTime(taipei(2026, 11, 30, 9, 0), now: fixedNow, calendar: taipeiCalendar) == "Mon 09:00")
    #expect(InfoFormat.nextTime(taipei(2026, 12, 3, 4, 0), now: fixedNow, calendar: taipeiCalendar) == "Thu 04:00")
}

@Test func infoNextTimeSevenDaysOrMoreUsesTheDate() {
    #expect(InfoFormat.nextTime(taipei(2026, 12, 4, 4, 0), now: fixedNow, calendar: taipeiCalendar) == "Dec 4 04:00")
    #expect(InfoFormat.nextTime(taipei(2027, 1, 5, 17, 30), now: fixedNow, calendar: taipeiCalendar) == "Jan 5 17:30")
}

// MARK: last run time

@Test func infoLastRunTimeTodayYesterdayAndOlder() {
    #expect(InfoFormat.lastRunTime(taipei(2026, 11, 27, 4, 44), now: fixedNow, calendar: taipeiCalendar) == "04:44 today")
    #expect(InfoFormat.lastRunTime(taipei(2026, 11, 26, 23, 50), now: fixedNow, calendar: taipeiCalendar) == "23:50 yesterday")
    #expect(InfoFormat.lastRunTime(taipei(2026, 11, 25, 4, 44), now: fixedNow, calendar: taipeiCalendar) == "Nov 25 04:44")
    #expect(InfoFormat.lastRunTime(taipei(2026, 1, 2, 9, 5), now: fixedNow, calendar: taipeiCalendar) == "Jan 2 09:05")
}

// MARK: command

private func commandJob(program: String? = nil, args: [String] = []) -> JobDefinition {
    JobDefinition(label: "com.example.job", plistPath: "/Users/example/Library/LaunchAgents/com.example.job.plist",
                  program: program, programArguments: args)
}

@Test func infoCommandJoinsArgumentsAndAbbreviatesHome() {
    let job = commandJob(args: ["/bin/zsh", "-i", "/Users/example/scripts/run_daily.sh"])
    #expect(InfoFormat.command(for: job, homeDirectory: "/Users/example") == "/bin/zsh -i ~/scripts/run_daily.sh")
}

@Test func infoCommandHomeMustMatchWholePathComponents() {
    let job = commandJob(args: ["/Users/example", "/Users/examples/x", "--out=/Users/example/y"])
    #expect(InfoFormat.command(for: job, homeDirectory: "/Users/example/") == "~ /Users/examples/x --out=/Users/example/y")
}

@Test func infoCommandQuotesArgumentsContainingSpaces() {
    let job = commandJob(args: ["/bin/bash", "-c", "echo hi", "/Users/example/My Scripts/a.sh"])
    #expect(InfoFormat.command(for: job, homeDirectory: "/Users/example")
        == "/bin/bash -c \"echo hi\" \"~/My Scripts/a.sh\"")
}

@Test func infoCommandFallsBackToProgramThenOmits() {
    #expect(InfoFormat.command(for: commandJob(program: "/Users/example/bin/tool"), homeDirectory: "/Users/example")
        == "~/bin/tool")
    // ProgramArguments wins when both are present
    #expect(InfoFormat.command(for: commandJob(program: "/bin/x", args: ["/bin/y", "z"]), homeDirectory: "/Users/example")
        == "/bin/y z")
    #expect(InfoFormat.command(for: commandJob(), homeDirectory: "/Users/example") == nil)
}

@Test func infoCommandAtSixtyCharactersIsNotTruncatedAndLongerIsTruncatedInTheMiddle() {
    let sixty = "/bin/zsh " + String(repeating: "a", count: 51)          // 9 + 51 = 60
    #expect(sixty.count == 60)
    #expect(InfoFormat.command(for: commandJob(args: ["/bin/zsh", String(repeating: "a", count: 51)]),
                               homeDirectory: "/Users/example") == sixty)

    let tail = "scripts/run_daily.sh"
    let long = commandJob(args: ["/bin/zsh", "-i", "/Users/example/Projects/Personal/idiom-pipeline/" + tail])
    // "/bin/zsh -i ~/Projects/Personal/idiom-pipeline/scripts/run_daily.sh" is 67 characters:
    // 30 kept at the start, "…", 29 kept at the end.
    let shown = InfoFormat.command(for: long, homeDirectory: "/Users/example")
    #expect(shown == "/bin/zsh -i ~/Projects/Persona…pipeline/scripts/run_daily.sh")
    #expect(shown?.count == 60)
}

// MARK: interval wording

@Test func scheduleTextIntervalIsReadable() {
    #expect(ScheduleText.interval(45) == "45s")
    #expect(ScheduleText.interval(300) == "5 min")
    #expect(ScheduleText.interval(60) == "1 min")
    #expect(ScheduleText.interval(5400) == "90 min")
    #expect(ScheduleText.interval(3600) == "1 hr")
    #expect(ScheduleText.interval(7200) == "2 hr")
    #expect(ScheduleText.interval(90) == "90s")
}
