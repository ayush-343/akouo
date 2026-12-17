// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Akouo",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AkouoCore", targets: ["AkouoCore"]),
        .executable(name: "akouo-bench", targets: ["AkouoBench"]),
    ],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.7"),
    ],
    targets: [
        .target(
            name: "AkouoCore",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")],
            resources: [.process("Resources")]
        ),
        .executableTarget(name: "AkouoBench", dependencies: ["AkouoCore"]),
        .testTarget(name: "AkouoCoreTests", dependencies: ["AkouoCore"]),
    ]
)
