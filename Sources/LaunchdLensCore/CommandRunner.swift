import Foundation

public struct CommandResult: Equatable, Sendable {
    public var status: Int32
    public var stdout: String
    public init(status: Int32, stdout: String) {
        self.status = status
        self.stdout = stdout
    }
}

public protocol CommandRunner: Sendable {
    func run(_ executable: String, _ arguments: [String]) -> CommandResult
}

/// Runs a real process. stderr is discarded unless `mergeStderr` is set (then it is
/// appended to stdout); a launch failure reports status 127.
public struct ProcessCommandRunner: CommandRunner {
    private let mergeStderr: Bool
    public init(mergeStderr: Bool = false) { self.mergeStderr = mergeStderr }

    public func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = mergeStderr ? pipe : FileHandle.nullDevice
        do { try process.run() } catch { return CommandResult(status: 127, stdout: "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()   // read before wait: avoids pipe-full deadlock
        process.waitUntilExit()
        return CommandResult(status: process.terminationStatus, stdout: String(decoding: data, as: UTF8.self))
    }
}
