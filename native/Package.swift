// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacTelemetry", platforms: [.macOS(.v14)],
    products: [.executable(name: "TelemetryMenu", targets: ["TelemetryMenu"]), .executable(name: "MacTelemetry", targets: ["MacTelemetry"])],
    targets: [
        .target(name: "AppleCounters", linkerSettings: [.linkedLibrary("IOReport")]),
        .target(name: "TelemetryCore", dependencies: ["AppleCounters"]),
        .executableTarget(name: "TelemetryMenu", dependencies: ["TelemetryCore"]),
        .executableTarget(name: "MacTelemetry", dependencies: ["TelemetryCore"]),
        .executableTarget(name: "Checks", dependencies: ["TelemetryCore"], path: "Tests/TelemetryCoreTests")
    ])
