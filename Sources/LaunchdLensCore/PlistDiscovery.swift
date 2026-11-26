import Foundation

public enum PlistDiscovery {
    public static func defaultDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }

    /// Every `*.plist` in `directory`, sorted by label. Unparseable files become
    /// `isInvalid` jobs named after the file.
    public static func discover(in directory: URL) -> [JobDefinition] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return []
        }
        return names
            .filter { $0.hasSuffix(".plist") }
            .map { parse(directory.appendingPathComponent($0)) }
            .sorted { $0.label < $1.label }
    }

    static func parse(_ url: URL) -> JobDefinition {
        let fallbackLabel = url.deletingPathExtension().lastPathComponent
        let invalid = JobDefinition(label: fallbackLabel, plistPath: url.path, isInvalid: true)
        guard let data = try? Data(contentsOf: url),
              let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = object as? [String: Any]
        else {
            return invalid
        }
        if dict.isEmpty {
            return JobDefinition(label: fallbackLabel, plistPath: url.path,
                                 isInvalid: true, isEmptyPlaceholder: true)
        }
        guard dict["Label"] is String else { return invalid }

        let keepAlive: Bool
        if let flag = dict["KeepAlive"] as? Bool { keepAlive = flag } else { keepAlive = dict["KeepAlive"] != nil }

        return JobDefinition(
            label: (dict["Label"] as? String) ?? fallbackLabel,
            plistPath: url.path,
            program: dict["Program"] as? String,
            programArguments: (dict["ProgramArguments"] as? [String]) ?? [],
            standardOutPath: dict["StandardOutPath"] as? String,
            standardErrorPath: dict["StandardErrorPath"] as? String,
            startInterval: dict["StartInterval"] as? Int,
            calendar: calendarEntries(dict["StartCalendarInterval"]),
            runAtLoad: (dict["RunAtLoad"] as? Bool) ?? false,
            keepAlive: keepAlive,
            disabled: (dict["Disabled"] as? Bool) ?? false
        )
    }

    private static func calendarEntries(_ value: Any?) -> [[String: Int]] {
        func ints(_ entry: [String: Any]) -> [String: Int] {
            entry.compactMapValues { ($0 as? NSNumber)?.intValue }
        }
        if let one = value as? [String: Any] { return [ints(one)] }
        if let many = value as? [[String: Any]] { return many.map(ints) }
        return []
    }
}
