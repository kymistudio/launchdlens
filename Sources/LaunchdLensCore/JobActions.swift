import Foundation

public enum JobActions {
    public static func printCommand(label: String, uid: Int) -> String {
        "launchctl print gui/\(uid)/\(label)"
    }

    /// Arguments for `/bin/launchctl`. Only ever run after the user confirms.
    public static func kickstartArguments(label: String, uid: Int) -> [String] {
        ["kickstart", "gui/\(uid)/\(label)"]
    }

    /// Arguments for `/bin/launchctl bootout`. Only ever run after the user confirms.
    public static func bootoutArguments(label: String, uid: Int) -> [String] {
        ["bootout", "gui/\(uid)/\(label)"]
    }

    /// Loaded-ness is decided at removal time, so the wording is conditional for valid plists.
    public static func removalConfirmationText(for job: JobDefinition, uid: Int) -> String {
        if job.isInvalid {
            return "This moves \(job.plistPath) to the Trash. To undo, put the file back from the Trash."
        }
        return "This unloads the job if it is loaded from this file (launchctl bootout) and moves \(job.plistPath) to the Trash. To undo, put the file back from the Trash (and, if it was loaded, run: launchctl bootstrap gui/\(uid) \(job.plistPath))."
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
