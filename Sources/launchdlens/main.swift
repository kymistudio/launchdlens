import Foundation
import LaunchdLensCore

let environment = CLIEnvironment(
    directory: PlistDiscovery.defaultDirectory(),
    runner: ProcessCommandRunner(),
    uid: Int(getuid()))
let result = CLIRunner.run(Array(CommandLine.arguments.dropFirst()), env: environment)
FileHandle.standardOutput.write(Data(result.stdout.utf8))
FileHandle.standardError.write(Data(result.stderr.utf8))
exit(result.exitCode)
