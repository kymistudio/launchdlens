/// A LaunchAgent as described by its plist file.
public struct JobDefinition: Equatable, Sendable {
    public var label: String
    public var plistPath: String
    public var program: String?
    public var programArguments: [String]
    public var standardOutPath: String?
    public var standardErrorPath: String?
    public var startInterval: Int?
    public var calendar: [[String: Int]]
    public var runAtLoad: Bool
    public var keepAlive: Bool
    public var disabled: Bool
    public var isInvalid: Bool

    public init(
        label: String,
        plistPath: String,
        program: String? = nil,
        programArguments: [String] = [],
        standardOutPath: String? = nil,
        standardErrorPath: String? = nil,
        startInterval: Int? = nil,
        calendar: [[String: Int]] = [],
        runAtLoad: Bool = false,
        keepAlive: Bool = false,
        disabled: Bool = false,
        isInvalid: Bool = false
    ) {
        self.label = label
        self.plistPath = plistPath
        self.program = program
        self.programArguments = programArguments
        self.standardOutPath = standardOutPath
        self.standardErrorPath = standardErrorPath
        self.startInterval = startInterval
        self.calendar = calendar
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.disabled = disabled
        self.isInvalid = isInvalid
    }

    /// `Program` if present, else the first `ProgramArguments` entry.
    public var executablePath: String? { program ?? programArguments.first }
}
