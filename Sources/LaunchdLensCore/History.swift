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
}

public struct History: Codable, Equatable, Sendable {
    public static let maxEvents = 50

    public var labels: [String: LabelHistory] = [:]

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
        entry.lastRuns = runs
        entry.lastExitCode = exitCode
        entry.observedAt = date
        if notified { entry.lastNotifiedRuns = runs }
        labels[label] = entry
    }

    public static func defaultURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/LaunchdLens/history.json")
    }

    /// Missing file -> empty history. A file that exists but cannot be decoded is
    /// moved aside to `history.json.corrupt-<unix-timestamp>` (best effort) and
    /// empty history is returned.
    public static func load(from url: URL) -> History {
        guard let data = try? Data(contentsOf: url) else { return History() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let history = try? decoder.decode(History.self, from: data) { return history }
        let stamp = Int(Date().timeIntervalSince1970)
        let aside = url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).corrupt-\(stamp)")
        try? FileManager.default.moveItem(at: url, to: aside)
        return History()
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
