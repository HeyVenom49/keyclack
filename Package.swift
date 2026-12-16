// swift-tools-version:6.0
// KeyClack has NO third-party dependencies on purpose: only Apple frameworks.
import PackageDescription

let package = Package(
    name: "KeyClack",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic, no UI or audio. Everything here is checked by KeyClackChecks.
        .target(name: "KeyClackCore"),
        // The menu-bar app itself.
        .executableTarget(name: "KeyClack", dependencies: ["KeyClackCore"]),
        // A tiny test runner (XCTest/Swift Testing aren't available without Xcode).
        .executableTarget(name: "KeyClackChecks", dependencies: ["KeyClackCore"]),
    ]
)
