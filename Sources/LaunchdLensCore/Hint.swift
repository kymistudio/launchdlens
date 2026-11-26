public struct Hint: Equatable, Sendable {
    /// Few words, fits a table column.
    public var short: String
    /// Full explanation (detail view, menu, notification body).
    public var full: String
    public init(short: String, full: String) {
        self.short = short
        self.full = full
    }
}

public enum HintProvider {
    public static func hint(
        for job: JobDefinition,
        status: JobStatus,
        uid: Int,
        fileExists: (String) -> Bool
    ) -> Hint? {
        switch status {
        case .ok, .running, .neverRun, .disabled:
            return nil
        case .invalidPlist:
            if job.isEmptyPlaceholder {
                return Hint(short: "empty placeholder",
                            full: "empty plist (no keys) — usually a placeholder left by another app's updater; launchd ignores it")
            }
            return Hint(short: "invalid plist",
                        full: "plist could not be parsed — check it with `plutil -lint \(job.plistPath)`")
        case .failed, .killed, .notLoaded:
            break
        }

        // A missing program explains almost everything else, so it is checked first.
        if let exe = job.executablePath, exe.hasPrefix("/"), !fileExists(exe) {
            return Hint(short: "program not found", full: "program not found at \(exe)")
        }

        switch status {
        case .notLoaded:
            return Hint(short: "not loaded",
                        full: "plist exists but is not loaded — `launchctl bootstrap gui/\(uid) \(job.plistPath)`")
        case .failed(let code):
            switch code {
            case 127:
                return Hint(short: "command not found",
                            full: "command not found — launchd's PATH is only /usr/bin:/bin:/usr/sbin:/sbin; use absolute paths or set EnvironmentVariables.PATH")
            case 126:
                return Hint(short: "not executable",
                            full: "found but not executable — check chmod +x / shebang")
            case 78:
                return Hint(short: "EX_CONFIG", full: "EX_CONFIG — configuration error")
            default:
                return Hint(short: "exit \(code)", full: "exited with code \(code) — see log")
            }
        case .killed(let signal):
            switch signal {
            case 9:
                return Hint(short: "killed (SIGKILL)",
                            full: "killed by SIGKILL — often the out-of-memory killer or a manual kill -9; see log")
            case 15:
                return Hint(short: "terminated (SIGTERM)",
                            full: "terminated by SIGTERM — stopped by launchd, a script or the system; see log")
            default:
                return Hint(short: "signal \(signal)", full: "terminated by signal \(signal) — see log")
            }
        default:
            return nil
        }
    }
}
