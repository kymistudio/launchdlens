// swift-tools-version:6.0
import Foundation
import PackageDescription

// Command Line Tools ship the Swift Testing macro plugin outside the compiler's
// default plugin search path (and no Xcode is installed); point the compiler at
// it when it exists so a plain `swift test` works.
let cltTestingPlugins = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
let testSwiftSettings: [SwiftSetting] =
    FileManager.default.fileExists(atPath: cltTestingPlugins)
    ? [.unsafeFlags(["-plugin-path", cltTestingPlugins])]
    : []

let package = Package(
    name: "LaunchLens",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "LaunchLensCore"),
        .executableTarget(name: "launchlens", dependencies: ["LaunchLensCore"]),
        .executableTarget(name: "LaunchLensApp", dependencies: ["LaunchLensCore"]),
        .testTarget(
            name: "LaunchLensCoreTests",
            dependencies: ["LaunchLensCore"],
            swiftSettings: testSwiftSettings
        ),
    ]
)
