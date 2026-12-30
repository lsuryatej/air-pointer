// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AirPointer",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "AirPointerCore"),
        .executableTarget(name: "AirPointer", dependencies: ["AirPointerCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "AirPointerCoreTests", dependencies: ["AirPointerCore"]),
    ]
)
