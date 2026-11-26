import Foundation

public enum BootTime {
    /// A stored and a current boot time further apart than this count as different boots.
    /// XNU shifts `kern.boottime` when the wall clock is stepped (e.g. a time sync after
    /// wake), so small differences are clock adjustments, not reboots.
    public static let rebootThreshold: TimeInterval = 60

    /// System boot time (`kern.boottime`) at whole-second precision, so values survive the
    /// history file's ISO-8601 round trip. `nil` when the sysctl fails; callers must then
    /// skip any boot comparison and leave stored values alone.
    public static func current() -> Date? {
        var tv = timeval()
        var size = MemoryLayout<timeval>.stride
        guard sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec))
    }

    /// True only when both values are known and differ by more than `rebootThreshold`.
    public static func isDifferentBoot(stored: Date?, current: Date?) -> Bool {
        guard let stored, let current else { return false }
        return abs(stored.timeIntervalSince(current)) > rebootThreshold
    }
}
