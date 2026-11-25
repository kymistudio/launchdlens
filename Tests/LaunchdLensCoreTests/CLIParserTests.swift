import Testing
@testable import LaunchdLensCore

@Test func noArgumentsListsEverythingVisible() throws {
    #expect(try CLIParser.parse([]) == .list(failedOnly: false, json: false, all: false))
}

@Test func listFlags() throws {
    #expect(try CLIParser.parse(["--failed"]) == .list(failedOnly: true, json: false, all: false))
    #expect(try CLIParser.parse(["--all", "--json"]) == .list(failedOnly: false, json: true, all: true))
}

@Test func show() throws {
    #expect(try CLIParser.parse(["show", "com.example.backup"]) == .show(label: "com.example.backup", json: false))
    #expect(try CLIParser.parse(["show", "--json", "com.example.backup"]) == .show(label: "com.example.backup", json: true))
}

@Test func versionAndHelp() throws {
    #expect(try CLIParser.parse(["--version"]) == .version)
    #expect(try CLIParser.parse(["--help"]) == .help)
    #expect(try CLIParser.parse(["-h"]) == .help)
}

@Test func showWithoutLabelFails() {
    #expect(throws: CLIParseError.missingLabel) { try CLIParser.parse(["show"]) }
}

@Test func unknownOptionFails() {
    #expect(throws: CLIParseError.unknownOption("--bogus")) { try CLIParser.parse(["--bogus"]) }
}

@Test func unexpectedArgumentFails() {
    #expect(throws: CLIParseError.unexpectedArgument("frobnicate")) { try CLIParser.parse(["frobnicate"]) }
    #expect(throws: CLIParseError.unexpectedArgument("extra")) { try CLIParser.parse(["show", "a", "extra"]) }
}
