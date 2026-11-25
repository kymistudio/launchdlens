import Foundation
@testable import LaunchdLensCore

func makeTempDir() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("launchdlens-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func writePlist(_ dict: [String: Any], named name: String, in dir: URL) throws {
    let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
    try data.write(to: dir.appendingPathComponent(name))
}

/// Scripted CommandRunner. Key = arguments joined by a space, e.g. "print gui/501/com.example.backup".
final class FakeRunner: CommandRunner, @unchecked Sendable {
    var responses: [String: CommandResult] = [:]
    private(set) var calls: [[String]] = []

    func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        calls.append([executable] + arguments)
        return responses[arguments.joined(separator: " ")] ?? CommandResult(status: 113, stdout: "")
    }
}
