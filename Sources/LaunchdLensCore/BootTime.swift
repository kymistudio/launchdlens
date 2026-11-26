import Foundation

public enum BootTime {
    /// System boot time (`kern.boottime`) at whole-second precision, so values compare
    /// reliably and survive the history file's ISO-8601 round trip. Falls back to the
    /// epoch if the sysctl fails (the value is then constant, so no spurious resets).
    public static func current() -> Date {
        var tv = timeval()
        var size = MemoryLayout<timeval>.stride
        guard sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0 else {
            return Date(timeIntervalSince1970: 0)
        }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec))
    }
}
