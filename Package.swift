// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AirPointer",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "AirPointerCore"),
        .target(name: "HandTrials", dependencies: ["AirPointerCore"]),
        .executableTarget(name: "AirPointer", dependencies: ["AirPointerCore", "HandTrials"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "AirPointerCoreTests", dependencies: ["AirPointerCore", "HandTrials"]),
    ]
)
