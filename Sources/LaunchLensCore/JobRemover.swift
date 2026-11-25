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

        let label = report.label
        if !report.definition.isInvalid && report.live != nil {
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
        }

        do { try trasher.trash(plist) } catch { return .trashFailed(error.localizedDescription) }
        return .removed
    }
}
