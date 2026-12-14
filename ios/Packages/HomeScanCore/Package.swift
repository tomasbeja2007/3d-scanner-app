// swift-tools-version: 6.2
// HomeScanCore: pure logic, Foundation only. Builds and tests on Linux.
import PackageDescription

let package = Package(
    name: "HomeScanCore",
    platforms: [.iOS("26.0"), .macOS("15.0")],
    products: [
        .library(name: "HomeScanCore", targets: ["HomeScanCore"]),
        .executable(name: "homescan-core-cli", targets: ["homescan-core-cli"]),
    ],
    targets: [
        .target(name: "HomeScanCore"),
        .executableTarget(name: "homescan-core-cli", dependencies: ["HomeScanCore"]),
        .testTarget(name: "HomeScanCoreTests", dependencies: ["HomeScanCore"], resources: [.copy("Golden")]),
    ]
)
