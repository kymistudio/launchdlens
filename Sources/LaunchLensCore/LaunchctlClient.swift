public struct LaunchctlClient: Sendable {
    private let runner: any CommandRunner
    private let uid: Int

    public init(runner: any CommandRunner, uid: Int) {
        self.runner = runner
        self.uid = uid
    }

    /// Live state of `gui/<uid>/<label>`, or nil when launchctl does not know the
    /// service (non-zero exit, e.g. "Could not find service").
    public func liveState(label: String) -> LiveState? {
        let result = runner.run("/bin/launchctl", ["print", "gui/\(uid)/\(label)"])
        guard result.status == 0 else { return nil }
        return LaunchctlPrintParser.parse(result.stdout)
    }
}
