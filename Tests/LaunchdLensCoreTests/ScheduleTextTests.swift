import Testing
@testable import LaunchdLensCore

private func job(_ configure: (inout JobDefinition) -> Void) -> JobDefinition {
    var j = JobDefinition(label: "com.example.backup", plistPath: "/Users/example/Library/LaunchAgents/x.plist")
    configure(&j)
    return j
}

@Test func daily() {
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 4, "Minute": 0]] }) == "daily 04:00")
}

@Test func weeklyUsesWeekdayNameAndSundayAsZeroOrSeven() {
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 3, "Minute": 0, "Weekday": 6]] }) == "weekly Sat 03:00")
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 9, "Minute": 5, "Weekday": 0]] }) == "weekly Sun 09:05")
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 9, "Minute": 5, "Weekday": 7]] }) == "weekly Sun 09:05")
}

@Test func monthlyAndYearly() {
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 1, "Minute": 30, "Day": 15]] }) == "monthly day 15 01:30")
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 0, "Minute": 0, "Day": 1, "Month": 12]] }) == "yearly 12/1 00:00")
}

@Test func minuteOnlyMeansEveryHour() {
    #expect(ScheduleText.describe(job { $0.calendar = [["Minute": 30]] }) == "every hour at :30")
}

@Test func multipleEntriesAreJoinedAndManyAreCounted() {
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 4, "Minute": 0], ["Hour": 16, "Minute": 30]] })
        == "daily 04:00, daily 16:30")
    let many = (0..<5).map { ["Hour": $0, "Minute": 0] }
    #expect(ScheduleText.describe(job { $0.calendar = many }) == "5 calendar times")
}

@Test func intervalRunAtLoadKeepAlive() {
    #expect(ScheduleText.describe(job { $0.startInterval = 3600 }) == "every 3600s")
    #expect(ScheduleText.describe(job { $0.runAtLoad = true }) == "at load")
    #expect(ScheduleText.describe(job { $0.keepAlive = true }) == "keep alive")
    #expect(ScheduleText.describe(job { $0.startInterval = 60; $0.runAtLoad = true }) == "every 60s, at load")
}

@Test func nothingScheduledIsManual() {
    #expect(ScheduleText.describe(job { _ in }) == "manual")
}

@Test func outOfRangeWeekdaysDoNotCrash() {
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 9, "Minute": 5, "Weekday": -1]] }) == "weekly Sat 09:05")
    #expect(ScheduleText.describe(job { $0.calendar = [["Hour": 9, "Minute": 5, "Weekday": 8]] }) == "weekly Mon 09:05")
}
