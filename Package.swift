// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EvenBetterSnapTool",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "EvenBetterSnap", targets: ["EvenBetterSnap"]),
    ],
    targets: [
        // Pure geometry / layout / co-resize logic. No AppKit, fully unit-testable.
        .target(name: "SnapCore"),
        // The menu bar app: Accessibility API, hotkeys, overlays, UI.
        .executableTarget(
            name: "EvenBetterSnap",
            dependencies: ["SnapCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(name: "SnapCoreTests", dependencies: ["SnapCore"]),
    ]
)
