import Foundation

/// Text helpers for the job info lines (pure: `now`, `calendar` and the home directory are inputs).
public enum InfoFormat {
    /// Longest command line shown before it is middle-truncated.
    public static let maxCommandLength = 60

    /// A future run time relative to `now`: `today 16:00`, `tomorrow 04:00`, `Tue 07:00`
    /// (2 to 6 days ahead, so a weekday name is never ambiguous), otherwise `Dec 3 04:00`.
    public static func nextTime(_ date: Date, now: Date, calendar: Calendar) -> String {
        switch dayOffset(of: date, from: now, calendar: calendar) {
        case 0: return "today \(format(date, "HH:mm", calendar))"
        case 1: return "tomorrow \(format(date, "HH:mm", calendar))"
        case 2...6: return format(date, "EEE HH:mm", calendar)
        default: return format(date, "MMM d HH:mm", calendar)
        }
    }

    /// A past time relative to `now`: `04:44 today`, `04:44 yesterday`, otherwise `Nov 25 04:44`.
    public static func lastRunTime(_ date: Date, now: Date, calendar: Calendar) -> String {
        switch dayOffset(of: date, from: now, calendar: calendar) {
        case 0: return "\(format(date, "HH:mm", calendar)) today"
        case -1: return "\(format(date, "HH:mm", calendar)) yesterday"
        default: return format(date, "MMM d HH:mm", calendar)
        }
    }

    /// What the job executes: `ProgramArguments` joined by spaces (an argument containing a
    /// space is wrapped in double quotes), else `Program`, else nil. A leading home directory
    /// becomes `~`; a line longer than `maxCommandLength` is truncated in the middle with `…`.
    public static func command(for job: JobDefinition, homeDirectory: String) -> String? {
        let parts: [String]
        if !job.programArguments.isEmpty {
            parts = job.programArguments
        } else if let program = job.program {
            parts = [program]
        } else {
            return nil
        }
        let line = parts
            .map { argument -> String in
                let shown = abbreviateHome(argument, homeDirectory: homeDirectory)
                return shown.contains(" ") ? "\"\(shown)\"" : shown
            }
            .joined(separator: " ")
        return middleTruncate(line, limit: maxCommandLength)
    }

    static func middleTruncate(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        let keep = limit - 1   // one character is the ellipsis
        let head = (keep + 1) / 2
        let tail = keep - head
        return String(text.prefix(head)) + "…" + String(text.suffix(tail))
    }

    private static func abbreviateHome(_ argument: String, homeDirectory: String) -> String {
        var home = homeDirectory
        while home.hasSuffix("/") { home.removeLast() }
        guard !home.isEmpty else { return argument }
        if argument == home { return "~" }
        if argument.hasPrefix(home + "/") { return "~" + argument.dropFirst(home.count) }
        return argument
    }

    /// Calendar days from `now` to `date` (0 = same day, 1 = next day, -1 = previous day).
    private static func dayOffset(of date: Date, from now: Date, calendar: Calendar) -> Int {
        calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    private static func format(_ date: Date, _ pattern: String, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
