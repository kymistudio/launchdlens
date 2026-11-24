import Foundation

/// Everything the CLI and the app need to show about one job.
public struct JobReport: Equatable, Sendable {
    public var definition: JobDefinition
    public var live: LiveState?
    public var status: JobStatus
    public var hint: Hint?
    public var schedule: String
    public var isVendor: Bool

    public init(definition: JobDefinition, live: LiveState?, status: JobStatus,
                hint: Hint?, schedule: String, isVendor: Bool) {
        self.definition = definition
        self.live = live
        self.status = status
        self.hint = hint
        self.schedule = schedule
        self.isVendor = isVendor
    }

    public var label: String { definition.label }
    public var runs: Int? { live?.runs }
    public var exitCode: Int? { live?.lastExitCode }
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
