// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ClipStack",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "ClipStackKit",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .executableTarget(
            name: "ClipStack",
            dependencies: ["ClipStackKit"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "ClipStackKitTests",
            dependencies: ["ClipStackKit"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
