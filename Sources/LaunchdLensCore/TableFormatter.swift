import Foundation

extension JobStatus {
    public var symbol: String {
        switch self {
        case .running: return "▶"
        case .ok: return "✓"
        case .neverRun: return "·"
        case .failed, .killed: return "✗"
        case .notLoaded: return "○"
        case .disabled: return "–"
        case .invalidPlist: return "!"
        }
    }
}

public enum TableFormatter {
    public static func render(_ reports: [JobReport], hiddenVendorCount: Int) -> String {
        var out = ""
        if reports.isEmpty {
            out = "No jobs to show.\n"
        } else {
            let header = ["", "LABEL", "SCHEDULE", "RUNS", "EXIT", "HINT"]
            let rows = [header] + reports.map { r in
                [r.symbol, r.label, r.schedule, r.runs.map(String.init) ?? "-",
                 exitText(r.status), hintText(r)]
            }
            let widths = (0..<header.count).map { column in rows.map { $0[column].count }.max() ?? 0 }
            for row in rows {
                let line = zip(row, widths)
                    .map { $0.padding(toLength: $1, withPad: " ", startingAt: 0) }
                    .joined(separator: "  ")
                out += line.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) + "\n"
            }
        }
        if hiddenVendorCount > 0 {
            out += "\n\(hiddenVendorCount) vendor job\(hiddenVendorCount == 1 ? "" : "s") hidden (use --all to show)\n"
        }
        return out
    }

    private static func hintText(_ report: JobReport) -> String {
        let hint = report.hint?.short
        guard report.isHandled else { return hint ?? "" }
        return hint.map { "handled · \($0)" } ?? "handled"
    }

    private static func exitText(_ status: JobStatus) -> String {
        switch status {
        case .ok: return "0"
        case .failed(let code): return "\(code)"
        case .killed(let signal): return "sig \(signal)"
        default: return "-"
        }
    }
}

public enum DetailFormatter {
    /// `info` (when given) adds the `Next:` and `Last run:` lines under `Schedule:`.
    public static func render(_ report: JobReport, logs: [LogSection], info: JobInfo? = nil) -> String {
        let job = report.definition
        var out = "\(report.label)\n"
        out += "  Status:   \(report.status.displayName)\n"
        if report.isHandled { out += "  Handled:  yes\n" }
        out += "  Schedule: \(report.schedule)\n"
        if let info {
            out += "  Next:     \(info.next)\n"
            out += "  Last run: \(info.lastRun)\n"
        }
        out += "  Runs:     \(report.runs.map(String.init) ?? "-")\n"
        out += "  Plist:    \(job.plistPath)\n"
        let command = (job.program.map { [$0] } ?? []) + job.programArguments
        if !command.isEmpty { out += "  Program:  \(command.joined(separator: " "))\n" }
        if let hint = report.hint { out += "  Hint:     \(hint.full)\n" }
        for section in logs {
            out += "\nLog: \(section.path)\n"
            if section.lines.isEmpty {
                out += "  (empty)\n"
            } else {
                for line in section.lines { out += "  \(line)\n" }
            }
        }
        return out
    }
}
