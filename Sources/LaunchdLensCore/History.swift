import Foundation

public struct RunEvent: Codable, Equatable, Sendable {
    public var runs: Int
    public var exitCode: Int?
    /// Poll time at which the run counter was seen to increase (approximate:
    /// launchd does not expose the real last-run time).
    public var observedAt: Date
    public init(runs: Int, exitCode: Int?, observedAt: Date) {
        self.runs = runs
        self.exitCode = exitCode
        self.observedAt = observedAt
    }
}

public struct LabelHistory: Codable, Equatable, Sendable {
    public var lastRuns: Int
    public var lastExitCode: Int?
    public var observedAt: Date
    /// `runs` value for which a failure notification was already emitted.
    public var lastNotifiedRuns: Int?
    public var events: [RunEvent]
    /// `runs` value at which the owner marked the current failure as handled.
    /// Optional so history files written before this field existed decode unchanged.
    public var handledRuns: Int?
}

public struct History: Codable, Equatable, Sendable {
    public static let maxEvents = 50

    public var labels: [String: LabelHistory] = [:]
    /// Boot time (whole seconds) seen when this file was last written by the app. Optional so
    /// history files written before this field existed decode unchanged.
    public var bootTime: Date?

    public init() {}

    public mutating func record(label: String, runs: Int, exitCode: Int?, at date: Date, notified: Bool) {
        var entry = labels[label] ?? LabelHistory(
            lastRuns: runs, lastExitCode: exitCode, observedAt: date, lastNotifiedRuns: nil, events: [])
        if let existing = labels[label], runs < existing.lastRuns {
            entry.lastNotifiedRuns = nil   // launchd counter reset (e.g. reboot): new epoch
        }
        if let existing = labels[label], runs > existing.lastRuns {
            entry.events.append(RunEvent(runs: runs, exitCode: exitCode, observedAt: date))
            if entry.events.count > History.maxEvents {
                entry.events.removeFirst(entry.events.count - History.maxEvents)
            }
        }
        if entry.handledRuns != runs { entry.handledRuns = nil }   // new run or counter reset: the mark no longer applies
        entry.lastRuns = runs
        entry.lastExitCode = exitCode
        entry.observedAt = date
        if notified { entry.lastNotifiedRuns = runs }
        labels[label] = entry
    }

    /// Treats every label as after a counter reset (reboot): clears handled marks and the
    /// notified marker and rewinds `lastRuns` to 0, so the next failing run counts as new.
    /// Events are kept.
    public mutating func resetForReboot() {
        for label in Array(labels.keys) {
            labels[label]?.handledRuns = nil
            labels[label]?.lastNotifiedRuns = nil
            labels[label]?.lastRuns = 0
        }
    }

    /// Marks the current failure of `label` as handled. A no-op (returns false) when there is
    /// no entry or `runs` is not the entry's latest run count (the job has moved on).
    @discardableResult
    public mutating func markHandled(label: String, runs: Int) -> Bool {
        guard var entry = labels[label], entry.lastRuns == runs else { return false }
        entry.handledRuns = runs
        labels[label] = entry
        return true
    }

    /// Removes the handled mark. Returns true when a mark was removed.
    @discardableResult
    public mutating func unmarkHandled(label: String) -> Bool {
        guard var entry = labels[label], entry.handledRuns != nil else { return false }
        entry.handledRuns = nil
        labels[label] = entry
        return true
    }

    public static func defaultURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/LaunchdLens/history.json")
    }

    private static func decode(_ data: Data) -> History? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(History.self, from: data)
    }

    /// Missing file -> empty history. A file that exists but cannot be decoded is
    /// moved aside to `history.json.corrupt-<unix-timestamp>` (best effort) and
    /// empty history is returned.
    public static func load(from url: URL) -> History {
        guard let data = try? Data(contentsOf: url) else { return History() }
        if let history = decode(data) { return history }
        let stamp = Int(Date().timeIntervalSince1970)
        let aside = url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).corrupt-\(stamp)")
        try? FileManager.default.moveItem(at: url, to: aside)
        return History()
    }

    /// Like `load`, but strictly read-only: a missing or undecodable file yields empty
    /// history and the file is left exactly where it is. Used by the CLI.
    public static func read(from url: URL) -> History {
        guard let data = try? Data(contentsOf: url) else { return History() }
        return decode(data) ?? History()
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
