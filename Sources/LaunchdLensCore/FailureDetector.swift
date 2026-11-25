public struct JobSnapshot: Equatable, Sendable {
    public var label: String
    public var status: JobStatus
    public var runs: Int?
    public var exitCode: Int?
    public init(label: String, status: JobStatus, runs: Int?, exitCode: Int?) {
        self.label = label
        self.status = status
        self.runs = runs
        self.exitCode = exitCode
    }
}

public struct FailureEvent: Equatable, Sendable {
    public var label: String
    public var status: JobStatus
    public var runs: Int
    public init(label: String, status: JobStatus, runs: Int) {
        self.label = label
        self.status = status
        self.runs = runs
    }
}

public enum FailureDetector {
    /// New-failure events between the stored history and the current snapshot.
    public static func detect(previous: History, current: [JobSnapshot]) -> [FailureEvent] {
        var events: [FailureEvent] = []
        for snapshot in current where snapshot.status.isFailing {
            let runs = snapshot.runs ?? 0
            let known = previous.labels[snapshot.label]
            if let known {
                if runs < known.lastRuns {
                    // launchd counter reset (e.g. reboot): a new run; ignore stale notified marker
                } else {
                    if known.lastNotifiedRuns == runs { continue }   // never re-notify (label, runs)
                    guard runs > known.lastRuns else { continue }    // a new run happened
                }
            }                                                        // else: first sighting
            events.append(FailureEvent(label: snapshot.label, status: snapshot.status, runs: runs))
        }
        return events
    }
}
