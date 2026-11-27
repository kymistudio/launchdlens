import Foundation

public struct PollResult: Sendable {
    public var reports: [JobReport]
    public var newFailures: [FailureEvent]

    public init(reports: [JobReport], newFailures: [FailureEvent]) {
        self.reports = reports
        self.newFailures = newFailures
    }

    public func report(for event: FailureEvent) -> JobReport? {
        reports.first { $0.label == event.label }
    }
}

/// Reference-type mutex shared by all copies of a `MonitorEngine`. `NSLock` is thread-safe,
/// so declaring the wrapper `@unchecked Sendable` is sound.
private final class EngineLock: @unchecked Sendable {
    private let lock = NSLock()

    func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

/// One polling step: scan jobs, detect new failures against stored history,
/// update and persist the history. Safe to call from a background thread.
/// `poll`, `markHandled` and `unmarkHandled` are serialized by one lock, so a mark made
/// while a poll is running waits for it and is never overwritten by that poll's save.
public struct MonitorEngine: Sendable {
    private let scanner: JobScanner
    private let historyURL: URL
    private let bootTime: Date?
    private let lock = EngineLock()

    /// `bootTime` is injectable so tests can simulate a reboot.
    public init(scanner: JobScanner, historyURL: URL, bootTime: Date? = BootTime.current()) {
        self.scanner = scanner
        self.historyURL = historyURL
        self.bootTime = bootTime
    }

    public func poll(now: Date) -> PollResult {
        lock.withLock {
            var history = History.load(from: historyURL)
            let reports = scanner.scan()

            // A new boot resets launchd's run counters, which a job that fails at every login
            // would not show as a drop: clear marks and counters so its failure counts as new.
            // An unreadable boot time skips the comparison; a small shift (clock step) keeps
            // the stored value so it does not churn.
            if BootTime.isDifferentBoot(stored: history.bootTime, current: bootTime) {
                history.resetForReboot()
                history.bootTime = bootTime
            } else if history.bootTime == nil {
                history.bootTime = bootTime
            }

            // Vendor updaters are recorded but never notify.
            let snapshots = reports.filter { !$0.isVendor }.map {
                JobSnapshot(label: $0.label, status: $0.status, runs: $0.runs, exitCode: $0.exitCode)
            }
            let events = FailureDetector.detect(previous: history, current: snapshots)
            let notified = Set(events.map(\.label))

            for report in reports {
                // Skip jobs without live state and jobs mid-run: launchd bumps `runs` at spawn,
                // so recording a running job would hide that run's later failure.
                guard let runs = report.runs, report.status != .running else { continue }
                history.record(
                    label: report.label, runs: runs, exitCode: report.exitCode,
                    at: now, notified: notified.contains(report.label))
            }
            try? history.save(to: historyURL)
            // Applied after recording, so a mark for an older run is already cleared.
            return PollResult(reports: HandledMarker.apply(history, to: reports), newFailures: events)
        }
    }

    /// The stored history (run events per label), read under the same lock as `poll` and the
    /// marks so it is never half-written. Read-only: a missing or corrupt file yields empty
    /// history and is left where it is. The app uses this for the job info lines.
    public func history() -> History {
        lock.withLock { History.read(from: historyURL) }
    }

    /// Marks the current failure of `label` (at `runs`) as handled. Returns false, writing
    /// nothing, when the job has no history or has moved on to a different run.
    @discardableResult
    public func markHandled(label: String, runs: Int) -> Bool {
        lock.withLock {
            var history = History.load(from: historyURL)
            guard history.markHandled(label: label, runs: runs) else { return false }
            try? history.save(to: historyURL)
            return true
        }
    }

    /// Removes the handled mark of `label`. Returns false when there was none.
    @discardableResult
    public func unmarkHandled(label: String) -> Bool {
        lock.withLock {
            var history = History.load(from: historyURL)
            guard history.unmarkHandled(label: label) else { return false }
            try? history.save(to: historyURL)
            return true
        }
    }
}
