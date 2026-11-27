import Foundation

/// The three read-only info lines of a job (`Next`, `Last run`, `Command`).
/// Pure: every input (`now`, `calendar`, home directory, history entry) is injected.
public struct JobInfo: Equatable, Sendable {
    public var next: String
    public var lastRun: String
    /// nil when the plist has neither `ProgramArguments` nor `Program`.
    public var command: String?

    public init(next: String, lastRun: String, command: String?) {
        self.next = next
        self.lastRun = lastRun
        self.command = command
    }

    /// `Next: …`, `Last run: …` and, when there is one, `Command: …`.
    public var lines: [String] {
        var result = ["Next: \(next)", "Last run: \(lastRun)"]
        if let command { result.append("Command: \(command)") }
        return result
    }

    /// `history` is the label's entry in `history.json` (nil when never seen).
    public static func make(
        report: JobReport, history: LabelHistory?, now: Date, calendar: Calendar, homeDirectory: String
    ) -> JobInfo {
        JobInfo(
            next: nextText(report: report, now: now, calendar: calendar),
            lastRun: lastRunText(history: history, now: now, calendar: calendar),
            command: InfoFormat.command(for: report.definition, homeDirectory: homeDirectory))
    }

    /// Gregorian calendar in the current time zone. Deliberately not `Calendar.current`: a
    /// non-Gregorian preference (e.g. the ROC calendar in Taiwan) would change month and year
    /// numbering that `NextRun` and the Month matching rely on.
    public static func systemCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.autoupdatingCurrent
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    /// Rules, first match wins (see the design spec).
    static func nextText(report: JobReport, now: Date, calendar: Calendar) -> String {
        let job = report.definition
        switch report.status {
        case .notLoaded, .disabled, .invalidPlist:
            return "not loaded"
        default:
            break
        }
        if !job.calendar.isEmpty {
            guard let date = NextRun.next(after: now, entries: job.calendar, calendar: calendar) else {
                return "not scheduled"
            }
            return InfoFormat.nextTime(date, now: now, calendar: calendar)
        }
        if let interval = job.startInterval { return "every \(ScheduleText.interval(interval))" }
        if job.keepAlive { return "kept alive" }
        if job.runAtLoad { return "at next login" }
        return "not scheduled"
    }

    /// The newest observed run of the label; launchd does not expose the real time, so it is
    /// shown as approximate.
    static func lastRunText(history: LabelHistory?, now: Date, calendar: Calendar) -> String {
        guard let event = history?.events.last else { return "not seen yet" }
        let result: String
        switch event.exitCode {
        case 0?: result = "ok"
        case let code?: result = "exit \(code)"
        case nil: result = "unknown"
        }
        return "about \(InfoFormat.lastRunTime(event.observedAt, now: now, calendar: calendar)) · \(result)"
    }
}
