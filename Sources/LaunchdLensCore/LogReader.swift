import Foundation

public struct LogSection: Equatable, Sendable {
    public var path: String
    public var lines: [String]
    public init(path: String, lines: [String]) {
        self.path = path
        self.lines = lines
    }
}

public enum LogReader {
    /// Last `count` lines of the file, reading at most `maxBytes` from the end.
    /// Returns nil when the file cannot be opened or read.
    public static func tailLines(atPath path: String, count: Int = 20, maxBytes: Int = 65_536) -> [String]? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        do {
            let size = try handle.seekToEnd()
            let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
            try handle.seek(toOffset: start)
            let data = try handle.readToEnd() ?? Data()
            var lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
            if lines.last == "" { lines.removeLast() }
            if start > 0, !lines.isEmpty { lines.removeFirst() }   // first line is cut mid-way
            return Array(lines.suffix(count))
        } catch {
            return nil
        }
    }

    /// stderr first, then stdout; one section when both paths are the same file;
    /// unreadable files are skipped.
    public static func sections(for job: JobDefinition, count: Int = 20) -> [LogSection] {
        var seen = Set<String>()
        var result: [LogSection] = []
        for path in [job.standardErrorPath, job.standardOutPath].compactMap({ $0 }) {
            guard seen.insert(path).inserted, let lines = tailLines(atPath: path, count: count) else { continue }
            result.append(LogSection(path: path, lines: lines))
        }
        return result
    }
}
