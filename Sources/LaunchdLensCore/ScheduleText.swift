import Foundation

public enum ScheduleText {
    private static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    public static func describe(_ job: JobDefinition) -> String {
        var parts: [String] = []
        if let interval = job.startInterval { parts.append("every \(interval)s") }
        if !job.calendar.isEmpty { parts.append(calendarText(job.calendar)) }
        if job.runAtLoad { parts.append("at load") }
        if job.keepAlive { parts.append("keep alive") }
        return parts.isEmpty ? "manual" : parts.joined(separator: ", ")
    }

    /// Readable length of a `StartInterval`: `45s`, `5 min`, `90 min`, `2 hr`.
    /// (`describe` keeps its existing `every 3600s` wording for the table.)
    public static func interval(_ seconds: Int) -> String {
        if seconds >= 3600, seconds % 3600 == 0 { return "\(seconds / 3600) hr" }
        if seconds >= 60, seconds % 60 == 0 { return "\(seconds / 60) min" }
        return "\(seconds)s"
    }

    private static func calendarText(_ entries: [[String: Int]]) -> String {
        if entries.count > 3 { return "\(entries.count) calendar times" }
        return entries.map(entryText).joined(separator: ", ")
    }

    private static func entryText(_ entry: [String: Int]) -> String {
        let hour = entry["Hour"], minute = entry["Minute"]
        let time: String
        if let hour {
            time = String(format: "%02d:%02d", hour, minute ?? 0)
        } else if let minute {
            time = String(format: "every hour at :%02d", minute)
        } else {
            time = "every minute"
        }
        if let month = entry["Month"] { return "yearly \(month)/\(entry["Day"] ?? 1) \(time)" }
        if let day = entry["Day"] { return "monthly day \(day) \(time)" }
        if let weekday = entry["Weekday"] { return "weekly \(weekdays[((weekday % 7) + 7) % 7]) \(time)" }
        return hour != nil ? "daily \(time)" : time
    }
}
