// swift-tools-version: 6.2
import PackageDescription

// Everything DuoSign does that isn't drawing. It builds and is tested on Linux as well as on a Mac.
let package = Package(
    name: "DuoSignCore",
    platforms: [.macOS("26.0")],
    products: [.library(name: "DuoSignCore", targets: ["DuoSignCore"])],
    dependencies: [.package(path: "../../Core")],
    targets: [
        .target(name: "DuoSignCore", dependencies: [.product(name: "DuoLoaderCore", package: "Core")]),
        .testTarget(name: "DuoSignCoreTests", dependencies: ["DuoSignCore"]),
    ]
)
