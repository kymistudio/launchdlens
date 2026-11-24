import Testing
@testable import LaunchLensCore

@Test func versionIsSemver() {
    let parts = LaunchLensVersion.current.split(separator: ".")
    #expect(parts.count == 3)
    #expect(parts.allSatisfy { Int($0) != nil })
}
