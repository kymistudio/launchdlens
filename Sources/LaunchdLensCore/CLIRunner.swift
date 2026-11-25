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
    public var fileExists: @Sendable (String) -> Bool

    public init(
        directory: URL,
        runner: any CommandRunner,
        uid: Int,
        fileExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        self.directory = directory
        self.runner = runner
        self.uid = uid
        self.fileExists = fileExists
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
      --failed   only failing jobs; exit status 1 if any are failing, else 0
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

    private static func list(env: CLIEnvironment, failedOnly: Bool, json: Bool, all: Bool) -> CLIResult {
        let reports = scanner(env).scan()
        var visible = all ? reports : reports.filter { !$0.isVendor }
        let hiddenJobs = all ? [] : reports.filter { $0.isVendor }
        if failedOnly { visible = visible.filter { $0.status.isFailing } }
        let hidden = failedOnly ? hiddenJobs.filter { $0.status.isFailing }.count : hiddenJobs.count
        let exitCode: Int32 = (failedOnly && !visible.isEmpty) ? 1 : 0

        if json { return CLIResult(stdout: JSONFormatter.list(visible), exitCode: exitCode) }
        if failedOnly && visible.isEmpty { return CLIResult(stdout: "No failing jobs.\n") }
        return CLIResult(stdout: TableFormatter.render(visible, hiddenVendorCount: hidden), exitCode: exitCode)
    }

    private static func show(label: String, json: Bool, env: CLIEnvironment) -> CLIResult {
        guard let report = scanner(env).scan().first(where: { $0.label == label }) else {
            return CLIResult(stderr: "launchdlens: no job with label '\(label)'\n", exitCode: 2)
        }
        let logs = LogReader.sections(for: report.definition)
        let text = json ? JSONFormatter.show(report, logs: logs) : DetailFormatter.render(report, logs: logs)
        return CLIResult(stdout: text)
    }
}
