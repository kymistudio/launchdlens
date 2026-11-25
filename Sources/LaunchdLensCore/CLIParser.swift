public enum CLICommand: Equatable {
    case list(failedOnly: Bool, json: Bool, all: Bool)
    case show(label: String, json: Bool)
    case version
    case help
}

public enum CLIParseError: Error, Equatable {
    case unknownOption(String)
    case unexpectedArgument(String)
    case missingLabel

    public var message: String {
        switch self {
        case .unknownOption(let option): return "unknown option '\(option)'"
        case .unexpectedArgument(let argument): return "unexpected argument '\(argument)'"
        case .missingLabel: return "'show' needs a job label"
        }
    }
}

public enum CLIParser {
    public static func parse(_ args: [String]) throws -> CLICommand {
        var failedOnly = false, json = false, all = false
        var positionals: [String] = []
        for argument in args {
            switch argument {
            case "--help", "-h": return .help
            case "--version": return .version
            case "--failed": failedOnly = true
            case "--json": json = true
            case "--all": all = true
            default:
                if argument.hasPrefix("-") { throw CLIParseError.unknownOption(argument) }
                positionals.append(argument)
            }
        }
        guard let first = positionals.first else {
            return .list(failedOnly: failedOnly, json: json, all: all)
        }
        guard first == "show" else { throw CLIParseError.unexpectedArgument(first) }
        guard positionals.count >= 2 else { throw CLIParseError.missingLabel }
        guard positionals.count == 2 else { throw CLIParseError.unexpectedArgument(positionals[2]) }
        return .show(label: positionals[1], json: json)
    }
}
