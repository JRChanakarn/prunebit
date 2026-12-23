// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Diskbit",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: finding worktrees, deciding what is safe to remove, removing it.
        .target(name: "DiskbitCore"),
        // The window app (SwiftUI).
        .executableTarget(name: "Diskbit", dependencies: ["DiskbitCore"]),
        .testTarget(name: "DiskbitCoreTests", dependencies: ["DiskbitCore"]),
    ]
)
