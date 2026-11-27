import Foundation
import LaunchdLensCore
import Observation

@MainActor
@Observable
final class AppModel {
    var reports: [JobReport] = []
    /// The engine's stored history as of the last poll; feeds the "Last run" info line.
    var history = History()
    var showVendor: Bool {
        didSet { UserDefaults.standard.set(showVendor, forKey: "showVendorJobs") }
    }

    let uid = Int(getuid())
    /// The directory jobs are discovered in; Remove… refuses anything outside it.
    let agentsDirectory = PlistDiscovery.defaultDirectory()

    @ObservationIgnored private let engine: MonitorEngine
    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private var rerunRequested = false
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    init() {
        showVendor = UserDefaults.standard.bool(forKey: "showVendorJobs")
        engine = MonitorEngine(
            scanner: JobScanner(
                directory: agentsDirectory,
                runner: ProcessCommandRunner(),
                uid: Int(getuid())),
            historyURL: History.defaultURL())
    }

    var visibleReports: [JobReport] { showVendor ? reports : reports.filter { !$0.isVendor } }
    /// Badge and VoiceOver count: failing jobs the owner has not marked handled.
    var failingCount: Int { visibleReports.filter(\.needsAttention).count }
    var hiddenVendorCount: Int { showVendor ? 0 : reports.filter(\.isVendor).count }

    /// Polls every 60 s. The scan itself runs on a background task, never on the main thread.
    func start() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    /// At most one poll in flight; a request made while one runs is skipped
    /// (the running poll is already fresh, and the next timer tick catches up).
    /// `force` is for callers that just changed state on disk (a handled mark): the
    /// running poll may have read the old state, so one more poll runs right after it.
    func refresh(force: Bool = false) async {
        guard !isRefreshing else {
            if force { rerunRequested = true }
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        let engine = self.engine
        repeat {
            rerunRequested = false
            let (result, stored) = await Task.detached(priority: .utility) {
                (engine.poll(now: Date()), engine.history())
            }.value
            reports = result.reports
            history = stored
            for event in result.newFailures {
                if let report = result.report(for: event) { FailureNotifier.send(report) }
            }
        } while rerunRequested
    }

    /// The three info lines of a job's submenu, computed from the current time and history.
    func jobInfo(for report: JobReport) -> JobInfo {
        JobInfo.make(
            report: report, history: history.labels[report.label], now: Date(),
            calendar: JobInfo.systemCalendar(), homeDirectory: NSHomeDirectory())
    }

    /// Marks or unmarks a failing job as handled. The engine call runs off the main thread
    /// (it takes the same lock as a poll), then the list is refreshed.
    func setHandled(_ report: JobReport, handled: Bool) async {
        let engine = self.engine
        let label = report.label
        let runs = report.runs
        await Task.detached(priority: .utility) {
            if handled {
                if let runs { engine.markHandled(label: label, runs: runs) }
            } else {
                engine.unmarkHandled(label: label)
            }
        }.value
        await refresh(force: true)
    }
}
