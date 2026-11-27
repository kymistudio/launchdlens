import Foundation

public struct CLIResult: Equatable {
    public var stdout: String
    public var stderr: String
    public var exitCode: Int32
    public init(stdout: String = "", stderr: String = "", exitCode: Int32 = 0) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
    }
}

public struct CLIEnvironment: Sendable {
    public var directory: URL
    public var runner: any CommandRunner
    public var uid: Int
    /// Read-only: the CLI follows the app's handled marks but never writes this file.
    public var historyURL: URL
    public var fileExists: @Sendable (String) -> Bool
    /// Marks stored under a different boot time are ignored (never rewritten).
    public var bootTime: Date?
    /// Clock, calendar and home directory used for the `Next:` / `Last run:` lines of `show`.
    /// Injectable so tests do not depend on the real time or time zone.
    public var now: @Sendable () -> Date
    public var calendar: Calendar
    public var homeDirectory: String

    public init(
        directory: URL,
        runner: any CommandRunner,
        uid: Int,
        historyURL: URL = History.defaultURL(),
        fileExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        bootTime: Date? = BootTime.current(),
        now: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = JobInfo.systemCalendar(),
        homeDirectory: String = NSHomeDirectory()
    ) {
        self.directory = directory
        self.runner = runner
        self.uid = uid
        self.historyURL = historyURL
        self.fileExists = fileExists
        self.bootTime = bootTime
        self.now = now
        self.calendar = calendar
        self.homeDirectory = homeDirectory
    }
}

public enum CLIRunner {
    public static let usage = """
    launchdlens — which of your LaunchAgents are failing, and why

    USAGE
      launchdlens [--failed] [--all] [--json]   list jobs (vendor updaters hidden unless --all)
      launchdlens show <label> [--json]         details, hint and log tail for one job
      launchdlens --version | --help

    OPTIONS
      --failed   only failing jobs, excluding those marked handled in the app;
                 exit status 1 if any remain, else 0
      --all      include vendor jobs (programs inside .app bundles or under /Library/)
      --json     machine-readable output

    """

    public static func run(_ args: [String], env: CLIEnvironment) -> CLIResult {
        let command: CLICommand
        do {
            command = try CLIParser.parse(args)
        } catch let error as CLIParseError {
            return CLIResult(stderr: "launchdlens: \(error.message)\nTry 'launchdlens --help'.\n", exitCode: 2)
        } catch {
            return CLIResult(stderr: "launchdlens: \(error)\n", exitCode: 2)
        }

        switch command {
        case .help:
            return CLIResult(stdout: usage)
        case .version:
            return CLIResult(stdout: "launchdlens \(LaunchdLensVersion.current)\n")
        case .list(let failedOnly, let json, let all):
            return list(env: env, failedOnly: failedOnly, json: json, all: all)
        case .show(let label, let json):
            return show(label: label, json: json, env: env)
        }
    }

    private static func scanner(_ env: CLIEnvironment) -> JobScanner {
        JobScanner(directory: env.directory, runner: env.runner, uid: env.uid, fileExists: env.fileExists)
    }

    /// The app's history (read-only, never moves a corrupt file).
    private static func history(_ env: CLIEnvironment) -> History {
        var history = History.read(from: env.historyURL)
        if BootTime.isDifferentBoot(stored: history.bootTime, current: env.bootTime) { history.resetForReboot() }   // in memory only
        return history
    }

    /// Scan + handled marks from that history.
    private static func reports(_ env: CLIEnvironment, history: History) -> [JobReport] {
        HandledMarker.apply(history, to: scanner(env).scan())
    }

    private static func list(env: CLIEnvironment, failedOnly: Bool, json: Bool, all: Bool) -> CLIResult {
        let scanned = reports(env, history: history(env))
        var visible = all ? scanned : scanned.filter { !$0.isVendor }
        let hiddenJobs = all ? [] : scanned.filter { $0.isVendor }
        if failedOnly { visible = visible.filter(\.needsAttention) }
        let hidden = failedOnly ? hiddenJobs.filter(\.needsAttention).count : hiddenJobs.count
        let exitCode: Int32 = (failedOnly && !visible.isEmpty) ? 1 : 0

        if json { return CLIResult(stdout: JSONFormatter.list(visible), exitCode: exitCode) }
        if failedOnly && visible.isEmpty { return CLIResult(stdout: "No failing jobs.\n") }
        return CLIResult(stdout: TableFormatter.render(visible, hiddenVendorCount: hidden), exitCode: exitCode)
    }

    private static func show(label: String, json: Bool, env: CLIEnvironment) -> CLIResult {
        let history = history(env)
        guard let report = reports(env, history: history).first(where: { $0.label == label }) else {
            return CLIResult(stderr: "launchdlens: no job with label '\(label)'\n", exitCode: 2)
        }
        let logs = LogReader.sections(for: report.definition)
        let info = JobInfo.make(
            report: report, history: history.labels[label], now: env.now(),
            calendar: env.calendar, homeDirectory: env.homeDirectory)
        let text = json ? JSONFormatter.show(report, logs: logs)
                        : DetailFormatter.render(report, logs: logs, info: info)
        return CLIResult(stdout: text)
    }
}
