// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Zone",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "ZoneCore"),
        .executableTarget(
            name: "Zone",
            dependencies: ["ZoneCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "ZoneCoreTests", dependencies: ["ZoneCore"]),
    ]
)
