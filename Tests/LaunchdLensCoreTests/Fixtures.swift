/// Sanitized `launchctl print gui/501/<label>` output. Structure mirrors the real
/// thing: tab-indented `key = value` lines, nested `{ }` blocks (some containing
/// their own `state = ...` lines that must be ignored).
enum Fixtures {
    static func launchctlPrint(label: String, state: String, topLevel: [String]) -> String {
        var lines = [
            "gui/501/\(label) = {",
            "\tactive count = 0",
            "\tpath = /Users/example/Library/LaunchAgents/\(label).plist",
            "\ttype = LaunchAgent",
            "\tstate = \(state)",
            "",
            "\tprogram = /bin/bash",
            "\targuments = {",
            "\t\t/bin/bash",
            "\t\t/Users/example/bin/job.sh",
            "\t}",
            "",
            "\tdefault environment = {",
            "\t\tPATH => /usr/bin:/bin:/usr/sbin:/sbin",
            "\t}",
            "",
            "\tresource coalition = {",
            "\t\tID = 930",
            "\t\tstate = active",
            "\t}",
            "",
            "\tdomain = gui/501 [100002]",
        ]
        lines += topLevel.map { "\t" + $0 }
        lines += [
            "",
            "\tevent triggers = {",
            "\t\tcom.example.trigger => {",
            "\t\t\tstate = active",
            "\t\t\tpid = 1",
            "\t\t}",
            "\t}",
            "\tjob state = exited",
            "}",
        ]
        return lines.joined(separator: "\n")
    }

    static let failing127 = launchctlPrint(
        label: "com.example.backup", state: "not running",
        topLevel: ["runs = 4", "last exit code = 127"])
    static let okExit0 = launchctlPrint(
        label: "com.example.backup", state: "not running",
        topLevel: ["runs = 3813", "last exit code = 0"])
    static let running = launchctlPrint(
        label: "com.example.backup", state: "running",
        topLevel: ["pid = 4242", "runs = 1"])
    static let killed9 = launchctlPrint(
        label: "com.example.backup", state: "not running",
        topLevel: ["runs = 2", "last exit code = (never exited)", "last terminating signal = Killed: 9"])
    static let neverRun = launchctlPrint(
        label: "com.example.backup", state: "not running",
        topLevel: ["runs = 0", "last exit code = (never exited)"])
    static let unknownKeys = launchctlPrint(
        label: "com.example.backup", state: "not running",
        topLevel: ["some future key = whatever", "runs = 7", "last exit code = 1", "weird block = {", "\tlast exit code = 99", "}"])
}
