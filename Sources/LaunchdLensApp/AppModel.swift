import Foundation
import LaunchdLensCore
import Observation

@MainActor
@Observable
final class AppModel {
    var reports: [JobReport] = []
    var showVendor: Bool {
        didSet { UserDefaults.standard.set(showVendor, forKey: "showVendorJobs") }
    }

    let uid = Int(getuid())
    /// The directory jobs are discovered in; Remove… refuses anything outside it.
    let agentsDirectory = PlistDiscovery.defaultDirectory()

    @ObservationIgnored private let engine: MonitorEngine
    @ObservationIgnored private var isRefreshing = false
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
    var failingCount: Int { visibleReports.filter { $0.status.isFailing }.count }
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
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let engine = self.engine
        let result = await Task.detached(priority: .utility) { engine.poll(now: Date()) }.value
        reports = result.reports
        for event in result.newFailures {
            if let report = result.report(for: event) { FailureNotifier.send(report) }
        }
    }
}
