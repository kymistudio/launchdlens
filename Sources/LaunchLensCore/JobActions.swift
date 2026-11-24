import Foundation

public enum JobActions {
    public static func printCommand(label: String, uid: Int) -> String {
        "launchctl print gui/\(uid)/\(label)"
    }

    /// Arguments for `/bin/launchctl`. Only ever run after the user confirms.
    public static func kickstartArguments(label: String, uid: Int) -> [String] {
        ["kickstart", "gui/\(uid)/\(label)"]
    }

    public static func logPath(for job: JobDefinition) -> String? {
        job.standardErrorPath ?? job.standardOutPath
    }

    public static func confirmationText(for label: String) -> String {
        "Run \(label) now? This starts the job immediately, outside its schedule."
    }

    /// User-facing error text for a finished `launchctl kickstart`; nil when it succeeded.
    public static func kickstartFailureMessage(label: String, result: CommandResult) -> String? {
        guard result.status != 0 else { return nil }
        let head = "launchctl kickstart for \(label) failed (exit \(result.status))."
        let output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return output.isEmpty ? head : head + "\n" + output
    }
}
