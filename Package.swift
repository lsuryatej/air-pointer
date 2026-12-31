// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AirPointer",
    platforms: [.macOS(.v15), .watchOS(.v11)],
    targets: [
        .target(name: "RemoteLink"),
        .target(name: "AirPointerCore", dependencies: ["RemoteLink"]),
        .target(name: "HandSight", dependencies: ["AirPointerCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "Sightings", dependencies: ["AirPointerCore", "HandSight"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "HandTrials", dependencies: ["AirPointerCore"]),
        .executableTarget(name: "AirPointer", dependencies: ["AirPointerCore", "HandSight", "HandTrials", "RemoteLink"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "AirPointerCoreTests", dependencies: ["AirPointerCore", "HandTrials", "RemoteLink"]),
        .testTarget(name: "AirPointerTests", dependencies: ["AirPointer", "AirPointerCore", "HandTrials"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
