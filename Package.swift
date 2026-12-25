// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Thunk",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "ThunkCore"),
        .executableTarget(name: "Thunk", dependencies: ["ThunkCore"]),
        .testTarget(name: "ThunkCoreTests", dependencies: ["ThunkCore"]),
    ],
    swiftLanguageModes: [.v5]
)
