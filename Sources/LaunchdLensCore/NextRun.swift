import Foundation

/// Next fire time of a launchd `StartCalendarInterval` (array of entries), per `launchd.plist(5)`.
public enum NextRun {
    /// Search horizon. Covers `Month 2, Day 29` except across non-leap century years (e.g. 2100),
    /// where such an entry returns nil.
    public static let horizonYears = 4

    /// Earliest time strictly after `now` (minute resolution: seconds are dropped) that matches
    /// any entry, in `calendar`'s time zone; nil when none matches within the horizon or the
    /// entry list is empty. A missing key is a wildcard; `Weekday` 0 and 7 are both Sunday;
    /// with both `Day` and `Weekday`, either may match; `Month` always has to match.
    public static func next(after now: Date, entries: [[String: Int]], calendar: Calendar) -> Date? {
        guard let floored = calendar.dateInterval(of: .minute, for: now)?.start,
              let start = calendar.date(byAdding: .minute, value: 1, to: floored),
              let limit = calendar.date(byAdding: .year, value: horizonYears, to: floored)
        else { return nil }
        return entries
            .compactMap { next(entry: $0, from: start, limit: limit, calendar: calendar) }
            .min()
    }

    /// Walks day by day (at most ~1,500 steps) and only looks inside days that match, so
    /// non-matching days and hours are skipped instead of stepping minute by minute.
    private static func next(entry: [String: Int], from start: Date, limit: Date,
                             calendar: Calendar) -> Date? {
        guard isValid(entry) else { return nil }
        let hours = entry["Hour"].map { [$0] } ?? Array(0...23)
        let minutes = entry["Minute"].map { [$0] } ?? Array(0...59)
        let startParts = calendar.dateComponents([.hour, .minute], from: start)
        let startMinuteOfDay = (startParts.hour ?? 0) * 60 + (startParts.minute ?? 0)

        var day = calendar.startOfDay(for: start)
        var isFirstDay = true
        while day <= limit {
            if matchesDay(entry, day: day, calendar: calendar) {
                for hour in hours {
                    for minute in minutes where !isFirstDay || hour * 60 + minute >= startMinuteOfDay {
                        // Intentional: on a DST fall-back day the repeated hour's earlier instance can be before `start`; this check rejects it.
                        if let candidate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                           candidate >= start, candidate <= limit {
                            return candidate
                        }
                    }
                }
            }
            guard let following = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = following
            isFirstDay = false
        }
        return nil
    }

    /// Out-of-range values can never match (and must not roll over into the next hour or day).
    private static func isValid(_ entry: [String: Int]) -> Bool {
        let ranges: [String: ClosedRange<Int>] = [
            "Minute": 0...59, "Hour": 0...23, "Day": 1...31, "Month": 1...12, "Weekday": 0...7,
        ]
        return entry.allSatisfy { key, value in ranges[key]?.contains(value) ?? true }
    }

    private static func matchesDay(_ entry: [String: Int], day: Date, calendar: Calendar) -> Bool {
        let parts = calendar.dateComponents([.month, .day, .weekday], from: day)
        if let month = entry["Month"], parts.month != month { return false }
        let weekday = (parts.weekday ?? 1) - 1   // Calendar: 1 = Sunday -> 0 = Sunday
        switch (entry["Day"], entry["Weekday"]) {
        case (nil, nil): return true
        case (let d?, nil): return parts.day == d
        case (nil, let w?): return weekday == w % 7
        case (let d?, let w?): return parts.day == d || weekday == w % 7
        }
    }
}
