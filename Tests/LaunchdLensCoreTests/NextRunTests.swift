import Foundation
import Testing
@testable import LaunchdLensCore

// `fixedNow` is Friday 2026-11-27 10:30:45 Asia/Taipei. Calendar for reference:
//   Nov 2026: Fri 27, Sat 28, Sun 29, Mon 30     Dec 2026: Tue 1, Mon 7, Fri 4, Thu 31
private func next(_ entries: [[String: Int]], after now: Date = fixedNow) -> Date? {
    NextRun.next(after: now, entries: entries, calendar: taipeiCalendar)
}

@Test func nextRunDailyLaterTodayAndTomorrow() {
    #expect(next([["Hour": 16, "Minute": 0]]) == taipei(2026, 11, 27, 16, 0))
    #expect(next([["Hour": 4, "Minute": 0]]) == taipei(2026, 11, 28, 4, 0))
}

@Test func nextRunResultIsStrictlyAfterNowAtMinuteResolution() {
    // now is 10:30:45; the minute 10:30 is not strictly after it, 10:31 is.
    #expect(next([["Hour": 10, "Minute": 30]]) == taipei(2026, 11, 28, 10, 30))
    #expect(next([["Hour": 10, "Minute": 31]]) == taipei(2026, 11, 27, 10, 31))
    // exactly on the minute (no seconds) is still "not after"
    #expect(next([["Hour": 10, "Minute": 30]], after: taipei(2026, 11, 27, 10, 30)) == taipei(2026, 11, 28, 10, 30))
}

@Test func nextRunWeeklyWeekdayIncludingSundayAsZeroOrSeven() {
    #expect(next([["Weekday": 1, "Hour": 9, "Minute": 0]]) == taipei(2026, 11, 30, 9, 0))    // Mon
    #expect(next([["Weekday": 0, "Hour": 3, "Minute": 0]]) == taipei(2026, 11, 29, 3, 0))    // Sun
    #expect(next([["Weekday": 7, "Hour": 3, "Minute": 0]]) == taipei(2026, 11, 29, 3, 0))    // Sun
    #expect(next([["Weekday": 5, "Hour": 11, "Minute": 0]]) == taipei(2026, 11, 27, 11, 0))  // today (Fri), later
    #expect(next([["Weekday": 5, "Hour": 9, "Minute": 0]]) == taipei(2026, 12, 4, 9, 0))     // today passed -> next Fri
}

@Test func nextRunMonthlySkipsMonthsWithoutThatDay() {
    #expect(next([["Day": 1, "Hour": 0, "Minute": 0]]) == taipei(2026, 12, 1, 0, 0))
    #expect(next([["Day": 15, "Hour": 8, "Minute": 0]]) == taipei(2026, 12, 15, 8, 0))
    // November has no 31st
    #expect(next([["Day": 31, "Hour": 1, "Minute": 0]]) == taipei(2026, 12, 31, 1, 0))
}

@Test func nextRunYearly() {
    #expect(next([["Month": 3, "Day": 5, "Hour": 6, "Minute": 7]]) == taipei(2027, 3, 5, 6, 7))
    // today's date but the time has passed -> next year
    #expect(next([["Month": 11, "Day": 27, "Hour": 9, "Minute": 0]]) == taipei(2027, 11, 27, 9, 0))
}

@Test func nextRunMinuteOnlyMeansEveryHour() {
    #expect(next([["Minute": 15]]) == taipei(2026, 11, 27, 11, 15))
    #expect(next([["Minute": 45]]) == taipei(2026, 11, 27, 10, 45))
}

@Test func nextRunHourOnlyMatchesEveryMinuteOfThatHour() {
    #expect(next([["Hour": 4]]) == taipei(2026, 11, 28, 4, 0))
    #expect(next([["Hour": 4]], after: taipei(2026, 11, 28, 4, 10, 20)) == taipei(2026, 11, 28, 4, 11))
    #expect(next([["Hour": 4]], after: taipei(2026, 11, 28, 4, 59, 30)) == taipei(2026, 11, 29, 4, 0))
}

@Test func nextRunEmptyEntryMatchesEveryMinuteAndNoEntriesNeverMatch() {
    #expect(next([[:]]) == taipei(2026, 11, 27, 10, 31))
    #expect(next([]) == nil)
}

@Test func nextRunMultipleEntriesTakeTheEarliest() {
    #expect(next([["Hour": 4, "Minute": 0], ["Hour": 16, "Minute": 30]]) == taipei(2026, 11, 27, 16, 30))
    // earliest is not the first entry
    #expect(next([["Weekday": 6, "Hour": 3, "Minute": 0], ["Hour": 16, "Minute": 30]]) == taipei(2026, 11, 27, 16, 30))
    #expect(next([["Hour": 16, "Minute": 30], ["Weekday": 6, "Hour": 3, "Minute": 0]]) == taipei(2026, 11, 27, 16, 30))
    // after 16:30 the Saturday 03:00 entry wins over tomorrow 16:30
    #expect(next([["Hour": 16, "Minute": 30], ["Weekday": 6, "Hour": 3, "Minute": 0]],
                 after: taipei(2026, 11, 27, 17, 0)) == taipei(2026, 11, 28, 3, 0))
}

@Test func nextRunRollsOverDayMonthAndYear() {
    #expect(next([["Hour": 0, "Minute": 0]], after: taipei(2026, 12, 31, 23, 59, 10)) == taipei(2027, 1, 1, 0, 0))
    #expect(next([["Day": 1, "Hour": 0, "Minute": 5]], after: taipei(2026, 11, 30, 23, 30)) == taipei(2026, 12, 1, 0, 5))
    #expect(next([["Month": 1, "Day": 1, "Hour": 0, "Minute": 0]], after: taipei(2026, 12, 31, 23, 59)) == taipei(2027, 1, 1, 0, 0))
}

@Test func nextRunDayAndWeekdayMatchWhenEitherMatches() {
    // From Sat 2026-11-28: Sun 29 matches Day 29 (not a Monday); Mon 30 would match Weekday 1.
    #expect(next([["Day": 29, "Weekday": 1, "Hour": 8, "Minute": 0]], after: taipei(2026, 11, 28, 10, 0))
        == taipei(2026, 11, 29, 8, 0))
    // From Fri 2026-11-27: Mon 30 (Weekday) comes before Tue Dec 1 (Day).
    #expect(next([["Day": 1, "Weekday": 1, "Hour": 8, "Minute": 0]]) == taipei(2026, 11, 30, 8, 0))
    // After Mon 30 08:00 the Day 1 match is next.
    #expect(next([["Day": 1, "Weekday": 1, "Hour": 8, "Minute": 0]], after: taipei(2026, 11, 30, 9, 0))
        == taipei(2026, 12, 1, 8, 0))
}

@Test func nextRunMonthMustAlwaysMatch() {
    // First Monday of December 2026 is Dec 7 (Dec 1 is a Tuesday).
    #expect(next([["Month": 12, "Weekday": 1, "Hour": 9, "Minute": 0]]) == taipei(2026, 12, 7, 9, 0))
}

@Test func nextRunLeapDayIsFoundWithinTheFourYearHorizon() {
    #expect(next([["Month": 2, "Day": 29, "Hour": 12, "Minute": 0]]) == taipei(2028, 2, 29, 12, 0))
}

@Test func nextRunImpossibleOrOutOfHorizonIsNil() {
    #expect(next([["Month": 2, "Day": 30]]) == nil)
    #expect(next([["Month": 4, "Day": 31]]) == nil)
    #expect(next([["Hour": 25]]) == nil)
    #expect(next([["Minute": 60]]) == nil)
    #expect(next([["Weekday": 8]]) == nil)
    // 2100 is not a leap year: from 2097-01-01 the next Feb 29 is in 2104, beyond the 4-year horizon.
    #expect(next([["Month": 2, "Day": 29]], after: taipei(2097, 1, 1, 0, 0)) == nil)
}

@Test func nextRunAnInvalidEntryDoesNotHideAValidOne() {
    #expect(next([["Hour": 25], ["Hour": 16, "Minute": 0]]) == taipei(2026, 11, 27, 16, 0))
}
