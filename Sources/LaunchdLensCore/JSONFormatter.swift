import Foundation

private struct LogJSON: Encodable {
    var path: String
    var lines: [String]
}

private struct JobJSON: Encodable {
    var label: String
    var status: String
    var exitCode: Int?
    var signal: Int?
    var runs: Int?
    var schedule: String
    var hint: String?
    var plistPath: String
    var program: String?
    var standardOutPath: String?
    var standardErrorPath: String?
    var vendor: Bool
    var handled: Bool
    var log: [LogJSON]?

    init(_ report: JobReport, logs: [LogSection]? = nil) {
        label = report.label
        status = report.status.name
        switch report.status {
        case .failed(let code): exitCode = code
        case .killed(let sig): signal = sig
        default: if report.exitCode != nil { exitCode = report.exitCode }
        }
        runs = report.runs
        schedule = report.schedule
        hint = report.hint?.full
        plistPath = report.definition.plistPath
        program = report.definition.executablePath
        standardOutPath = report.definition.standardOutPath
        standardErrorPath = report.definition.standardErrorPath
        vendor = report.isVendor
        handled = report.isHandled
        log = logs?.map { LogJSON(path: $0.path, lines: $0.lines) }
    }
}

public enum JSONFormatter {
    public static func list(_ reports: [JobReport]) -> String {
        encode(reports.map { JobJSON($0) })
    }

    public static func show(_ report: JobReport, logs: [LogSection]) -> String {
        encode(JobJSON(report, logs: logs))
    }

    private static func encode<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value) else { return "null\n" }
        return String(decoding: data, as: UTF8.self) + "\n"
    }
}
