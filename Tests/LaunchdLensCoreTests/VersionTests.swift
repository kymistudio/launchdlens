import Testing
@testable import LaunchdLensCore

@Test func versionIsSemver() {
    let parts = LaunchdLensVersion.current.split(separator: ".")
    #expect(parts.count == 3)
    #expect(parts.allSatisfy { Int($0) != nil })
}
