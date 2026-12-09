// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Sill",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "SillKit",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .executableTarget(
            name: "Sill",
            dependencies: ["SillKit"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "SillKitTests",
            dependencies: ["SillKit"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
