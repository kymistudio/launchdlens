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

        // lstat semantics: a broken symlink still exists. Only a regular file or a symlink may be trashed.
        let fileType: FileAttributeType
        do {
            fileType = try (FileManager.default.attributesOfItem(atPath: report.definition.plistPath)[.type] as? FileAttributeType) ?? .typeUnknown
        } catch {
            return .refused("\(report.definition.plistPath) no longer exists; nothing was changed.")
        }
        guard fileType == .typeRegular || fileType == .typeSymbolicLink else {
            return .refused("Refusing to remove \(report.definition.plistPath): it is not a regular file.")
        }

        let label = report.label
        var unloaded = false
        var notLoaded = false
        if !report.definition.isInvalid {
            // Decide loaded-ness now (fail closed); the menu report can be stale or miss disabled jobs.
            let printed = runner.run("/bin/launchctl", ["print", "gui/\(uid)/\(label)"])
            var shouldBootout = false
            if printed.status == 0 {
                let live = LaunchctlPrintParser.parse(printed.stdout)
                shouldBootout = !Self.provablyDifferentFile(live.path, report.definition.plistPath)
            } else if printed.status == 113 || printed.stdout.lowercased().contains("could not find service") {
                // not loaded: trash only
            } else {
                return .refused("Could not determine whether \(label) is loaded (launchctl print exit \(printed.status)); nothing was changed.")
            }
            if shouldBootout {
                let result = runner.run("/bin/launchctl", JobActions.bootoutArguments(label: label, uid: uid))
                if result.status == 0 {
                    unloaded = true
                } else {
                    let output = result.stdout.lowercased()
                    guard output.contains("no such process") || output.contains("could not find service") else {
                        let head = "launchctl bootout for \(label) failed (exit \(result.status))."
                        let text = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                        return .bootoutFailed(text.isEmpty ? head : head + "\n" + text)
                    }
                    notLoaded = true
                }
            }
        }

        do { try trasher.trash(plist) } catch {
            let reason = error.localizedDescription
            if unloaded { return .trashFailed("Unloaded \(label), but could not move \(plist.path) to the Trash: \(reason)") }
            if notLoaded { return .trashFailed("\(label) is not loaded, but could not move \(plist.path) to the Trash: \(reason)") }
            return .trashFailed("Could not move \(plist.path) to the Trash: \(reason)")
        }
        return .removed
    }

    /// True only when both paths are readable (symlinks followed) and are different files.
    /// Anything uncertain (no path, missing, unreadable) is "not provably different" so we boot out.
    private static func provablyDifferentFile(_ livePath: String?, _ plistPath: String) -> Bool {
        guard let livePath, let a = identity(livePath), let b = identity(plistPath) else { return false }
        return a != b
    }

    private static func identity(_ path: String) -> [UInt64]? {
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        return [UInt64(st.st_dev), UInt64(st.st_ino)]
    }
}
