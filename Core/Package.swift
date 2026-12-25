// swift-tools-version: 6.2
import PackageDescription

// Everything DuoLoader does that isn't drawing. It builds and is tested on Linux as well as on a Mac.
let package = Package(
    name: "DuoLoaderCore",
    platforms: [.macOS("26.0")],
    products: [.library(name: "DuoLoaderCore", targets: ["DuoLoaderCore"])],
    targets: [
        .target(name: "DuoLoaderCore"),
        .testTarget(name: "DuoLoaderCoreTests", dependencies: ["DuoLoaderCore"]),
    ]
)
