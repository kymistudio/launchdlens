import Foundation

public protocol FileTrasher: Sendable {
    func trash(_ url: URL) throws
}

/// Moves files to the user's Trash (never deletes). A symlink is trashed itself, not its target.
public struct FileManagerTrasher: FileTrasher {
    public init() {}
    public func trash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
}

public enum RemovalOutcome: Equatable, Sendable {
    case removed
    case refused(String)
    case bootoutFailed(String)
    case trashFailed(String)

    /// Text for the failure alert; nil when the removal succeeded.
    public var message: String? {
        switch self {
        case .removed: return nil
        case .refused(let m), .bootoutFailed(let m), .trashFailed(let m): return m
        }
    }
}

/// Unloads a job and moves its plist to the Trash. Only touches the plist: never the
/// job's program, logs, or history.
public struct JobRemover: Sendable {
    private let runner: any CommandRunner
    private let trasher: any FileTrasher
    private let agentsDirectory: URL

    public init(runner: any CommandRunner, trasher: any FileTrasher, agentsDirectory: URL) {
        self.runner = runner
        self.trasher = trasher
        self.agentsDirectory = agentsDirectory
    }

    public func remove(_ report: JobReport, uid: Int) -> RemovalOutcome {
        let plist = URL(fileURLWithPath: report.definition.plistPath).standardizedFileURL
        let directory = agentsDirectory.standardizedFileURL
        guard plist.pathExtension == "plist",
              plist.lastPathComponent != ".plist",
              plist.deletingLastPathComponent().standardizedFileURL.path == directory.path else {
            return .refused("Refusing to remove \(report.definition.plistPath): it is not a .plist file directly inside \(directory.path).")
        }

        // Only a regular file or a symlink may be trashed (a directory named x.plist is refused).
        // A path that does not exist is left to the trasher, which reports the error.
        if let values = try? URL(fileURLWithPath: report.definition.plistPath)
            .resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
           values.isRegularFile != true, values.isSymbolicLink != true {
            return .refused("Refusing to remove \(report.definition.plistPath): it is not a regular file.")
        }

        let label = report.label
        var unloaded = false
        if !report.definition.isInvalid {
            // Decide loaded-ness now; the menu report can be stale or miss disabled jobs.
            let live = LaunchctlClient(runner: runner, uid: uid).liveState(label: label)
            if let live, Self.sameJob(live.path, plist) {
                let result = runner.run("/bin/launchctl", JobActions.bootoutArguments(label: label, uid: uid))
                if result.status != 0 {
                    let output = result.stdout.lowercased()
                    let alreadyGone = output.contains("no such process") || output.contains("could not find service")
                    if !alreadyGone {
                        let head = "launchctl bootout for \(label) failed (exit \(result.status))."
                        let text = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                        return .bootoutFailed(text.isEmpty ? head : head + "\n" + text)
                    }
                }
                unloaded = true
            }
        }

        do { try trasher.trash(plist) } catch {
            let reason = error.localizedDescription
            return .trashFailed(unloaded
                ? "Unloaded \(label), but could not move \(plist.path) to the Trash: \(reason)"
                : "Could not move \(plist.path) to the Trash: \(reason)")
        }
        return .removed
    }

    /// Missing path in the print output is treated as the same job (never trash a plist whose job keeps running).
    private static func sameJob(_ livePath: String?, _ plist: URL) -> Bool {
        guard let livePath else { return true }
        return URL(fileURLWithPath: livePath).standardizedFileURL.path == plist.path
    }
}
