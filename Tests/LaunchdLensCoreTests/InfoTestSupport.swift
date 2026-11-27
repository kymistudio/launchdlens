import Foundation

/// Fixed calendar for the job-info tests: Gregorian, Asia/Taipei (UTC+8, no DST), en_US_POSIX.
/// Nothing in these tests depends on the real clock or the machine's time zone.
let taipeiCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
    calendar.locale = Locale(identifier: "en_US_POSIX")
    return calendar
}()

/// A moment in `taipeiCalendar`'s time zone.
func taipei(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
    taipeiCalendar.date(from: DateComponents(
        year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
}

/// Friday 2026-11-27 10:30:45 (Asia/Taipei). 2026-11-27 is a Friday (verified with `cal 11 2026`).
let fixedNow = taipei(2026, 11, 27, 10, 30, 45)
