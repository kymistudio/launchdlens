import Foundation

/// Everything the CLI and the app need to show about one job.
public struct JobReport: Equatable, Sendable {
    public var definition: JobDefinition
    public var live: LiveState?
    public var status: JobStatus
    public var hint: Hint?
    public var schedule: String
    public var isVendor: Bool
    /// The owner marked this failure as handled (see `HandledMarker`). Never true for a non-failing job.
    public var isHandled: Bool

    public init(definition: JobDefinition, live: LiveState?, status: JobStatus,
                hint: Hint?, schedule: String, isVendor: Bool, isHandled: Bool = false) {
        self.definition = definition
        self.live = live
        self.status = status
        self.hint = hint
        self.schedule = schedule
        self.isVendor = isVendor
        self.isHandled = isHandled
    }

    public var label: String { definition.label }
    public var runs: Int? { live?.runs }
    public var exitCode: Int? { live?.lastExitCode }
    /// Failing and not marked handled: what the menu bar badge and `--failed` count.
    public var needsAttention: Bool { status.isFailing && !isHandled }
    /// `displayName`, plus ` · handled` for a handled failure.
    public var statusText: String { isHandled ? "\(status.displayName) · handled" : status.displayName }
    /// Status symbol; `~` for a handled failure.
    public var symbol: String { isHandled ? "~" : status.symbol }
}

public enum HandledMarker {
    /// Sets `isHandled` (failing, and the history's `handledRuns` equals the job's current
    /// `runs`) and orders the list: unhandled failing, handled failing, then the rest.
    /// Each group keeps the incoming order.
    public static func apply(_ history: History, to reports: [JobReport]) -> [JobReport] {
        let marked = reports.map { report -> JobReport in
            var copy = report
            copy.isHandled = isHandled(report, in: history)
            return copy
        }
        return marked.filter(\.needsAttention)
            + marked.filter { $0.status.isFailing && $0.isHandled }
            + marked.filter { !$0.status.isFailing }
    }

    private static func isHandled(_ report: JobReport, in history: History) -> Bool {
        guard report.status.isFailing,
              let runs = report.runs,
              let markedRuns = history.labels[report.label]?.handledRuns
        else { return false }
        return markedRuns == runs
    }
}

public struct JobScanner: Sendable {
    private let directory: URL
    private let client: LaunchctlClient
    private let uid: Int
    private let fileExists: @Sendable (String) -> Bool

    public init(
        directory: URL,
        runner: any CommandRunner,
        uid: Int,
        fileExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        self.directory = directory
        self.client = LaunchctlClient(runner: runner, uid: uid)
        self.uid = uid
        self.fileExists = fileExists
    }

    /// Failing jobs first, then the rest; each group sorted by label.
    public func scan() -> [JobReport] {
        let reports = PlistDiscovery.discover(in: directory).map(report(for:))
        return reports.filter { $0.status.isFailing } + reports.filter { !$0.status.isFailing }
    }

    private func report(for job: JobDefinition) -> JobReport {
        let live = (job.isInvalid || job.disabled) ? nil : client.liveState(label: job.label)
        let status = StatusEvaluator.evaluate(job, live: live)
        return JobReport(
            definition: job,
            live: live,
            status: status,
            hint: HintProvider.hint(for: job, status: status, uid: uid, fileExists: fileExists),
            schedule: ScheduleText.describe(job),
            isVendor: VendorFilter.isVendor(job))
    }
}
