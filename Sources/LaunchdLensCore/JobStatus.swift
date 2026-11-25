public enum JobStatus: Equatable, Sendable {
    case running
    case ok
    case neverRun
    case failed(Int)
    case killed(Int)
    case notLoaded
    case disabled
    case invalidPlist

    /// Only a failed or killed last run counts as failing.
    public var isFailing: Bool {
        switch self {
        case .failed, .killed: return true
        default: return false
        }
    }

    public var displayName: String {
        switch self {
        case .running: return "running"
        case .ok: return "ok"
        case .neverRun: return "never run"
        case .failed(let code): return "failed (exit \(code))"
        case .killed(let signal): return "killed (signal \(signal))"
        case .notLoaded: return "not loaded"
        case .disabled: return "disabled"
        case .invalidPlist: return "invalid plist"
        }
    }

    /// Stable machine-readable name used in `--json`.
    public var name: String {
        switch self {
        case .running: return "running"
        case .ok: return "ok"
        case .neverRun: return "never-run"
        case .failed: return "failed"
        case .killed: return "killed"
        case .notLoaded: return "not-loaded"
        case .disabled: return "disabled"
        case .invalidPlist: return "invalid-plist"
        }
    }
}

public enum StatusEvaluator {
    public static func evaluate(_ job: JobDefinition, live: LiveState?) -> JobStatus {
        if job.isInvalid { return .invalidPlist }
        if job.disabled { return .disabled }
        guard let live else { return .notLoaded }
        if live.state == "running" || live.pid != nil { return .running }
        if let signal = live.lastSignal { return .killed(signal) }
        if let code = live.lastExitCode { return code == 0 ? .ok : .failed(code) }
        return .neverRun
    }
}
