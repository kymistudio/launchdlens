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

/// One polling step: scan jobs, detect new failures against stored history,
/// update and persist the history. Safe to call from a background thread.
public struct MonitorEngine: Sendable {
    private let scanner: JobScanner
    private let historyURL: URL

    public init(scanner: JobScanner, historyURL: URL) {
        self.scanner = scanner
        self.historyURL = historyURL
    }

    public func poll(now: Date) -> PollResult {
        var history = History.load(from: historyURL)
        let reports = scanner.scan()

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
        return PollResult(reports: reports, newFailures: events)
    }
}
