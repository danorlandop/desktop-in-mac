// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DesktopInMac",
    platforms: [.macOS(.v13)],
    targets: [
        // Pure logic: matching, geometry, storage. No macOS UI APIs.
        .target(name: "LayoutCore"),
        // Reads displays and reads/moves windows through the Accessibility API.
        .target(name: "WindowSystem", dependencies: ["LayoutCore"]),
        // The menu bar app.
        .executableTarget(name: "DesktopInMac", dependencies: ["LayoutCore", "WindowSystem"]),
        .testTarget(name: "LayoutCoreTests", dependencies: ["LayoutCore"]),
        .testTarget(name: "WindowSystemTests", dependencies: ["WindowSystem", "LayoutCore"]),
    ]
)
