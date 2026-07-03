// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GhostMirror",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "GhostMirrorCore", targets: ["GhostMirrorCore"]),
        .executable(name: "GhostMirror", targets: ["GhostMirror"]),
        .executable(name: "ghost-mirror-cli", targets: ["GhostMirrorCLI"]),
    ],
    targets: [
        .target(
            name: "GhostMirrorCore",
            path: "Sources/EaseMirrorCore",
            swiftSettings: [
                .define("GHOST_MIRROR_DEV", .when(configuration: .debug)),
            ]
        ),
        .executableTarget(
            name: "GhostMirror",
            dependencies: ["GhostMirrorCore"],
            path: "Sources/EaseMirror"
        ),
        .executableTarget(
            name: "GhostMirrorCLI",
            dependencies: ["GhostMirrorCore"],
            path: "Sources/EaseMirrorCLI"
        ),
    ]
)
