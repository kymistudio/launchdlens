import Foundation

/// The subset of `launchctl print` output LaunchdLens cares about.
public struct LiveState: Equatable, Sendable {
    public var state: String?
    public var pid: Int?
    public var runs: Int?
    public var lastExitCode: Int?
    public var lastSignal: Int?
    /// The plist launchd loaded this job from (depth-1 `path = …` line).
    public var path: String?

    public init(state: String? = nil, pid: Int? = nil, runs: Int? = nil,
                lastExitCode: Int? = nil, lastSignal: Int? = nil, path: String? = nil) {
        self.state = state
        self.pid = pid
        self.runs = runs
        self.lastExitCode = lastExitCode
        self.lastSignal = lastSignal
        self.path = path
    }
}

public enum LaunchctlPrintParser {
    /// Reads only keys that sit directly inside the outer `gui/<uid>/<label> = { ... }`
    /// block (brace depth 1). Nested blocks are skipped; unknown keys are ignored.
    public static func parse(_ text: String) -> LiveState {
        var live = LiveState()
        var depth = 0
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line == "}" { depth = max(0, depth - 1); continue }
            let opensBlock = line.hasSuffix("{")
            if !opensBlock, depth == 1, let split = line.range(of: " = ") {
                let key = String(line[..<split.lowerBound])
                let value = String(line[split.upperBound...]).trimmingCharacters(in: .whitespaces)
                switch key {
                case "state": if live.state == nil { live.state = value }
                case "path": if live.path == nil { live.path = value }
                case "pid": live.pid = Int(value)
                case "runs": live.runs = Int(value)
                case "last exit code": live.lastExitCode = Int(value)
                case "last terminating signal": live.lastSignal = trailingInt(value)
                default: break
                }
            }
            if opensBlock { depth += 1 }
        }
        return live
    }

    /// "Killed: 9" -> 9, "9" -> 9, anything else -> nil.
    private static func trailingInt(_ value: String) -> Int? {
        Int(value.split(separator: ":").last.map { $0.trimmingCharacters(in: .whitespaces) } ?? "")
    }
}
