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
}
