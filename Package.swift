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
        .binaryTarget(
            name: "llama",
            url: "https://github.com/ggml-org/llama.cpp/releases/download/b13418/llama-b13418-xcframework.zip",
            checksum: "212ea52b2167d2672782ca25c163dba1bc75c3a8772a7e8a808893e0496153db"
        ),
        .target(
            name: "AkouoCore",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
                "llama",
            ],
            resources: [.process("Resources")]
        ),
        .executableTarget(name: "AkouoBench", dependencies: ["AkouoCore"]),
        .testTarget(name: "AkouoCoreTests", dependencies: ["AkouoCore"]),
    ]
)
