// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "JARVISiOS",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "JARVISCore", targets: ["JARVISCore"]),
        .library(name: "JARVISVoice", targets: ["JARVISVoice"]),
        .library(name: "JARVISLLM", targets: ["JARVISLLM"]),
        .library(name: "JARVISServerSync", targets: ["JARVISServerSync"]),
        .library(name: "JARVISLocation", targets: ["JARVISLocation"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ml-explore/mlx-swift.git", from: "0.12.0"),
        .package(url: "https://github.com/gerasimos/whisper.cpp-swift", from: "1.0.0"),
        .package(url: "https://github.com/supabase/supabase-swift", from: "2.0.0"),
        .package(url: "https://github.com/realm/SwiftLint", from: "0.54.0"),
    ],
    targets: [
        .target(
            name: "JARVISCore",
            dependencies: [],
            path: "JARVISApp/Models"
        ),
        .target(
            name: "JARVISVoice",
            dependencies: ["JARVISCore"],
            path: "JARVISApp/Services/Voice"
        ),
        .target(
            name: "JARVISLLM",
            dependencies: ["JARVISCore", .product(name: "MLX", package: "mlx-swift")],
            path: "JARVISApp/Services/LLM"
        ),
        .target(
            name: "JARVISServerSync",
            dependencies: ["JARVISCore"],
            path: "JARVISApp/Services/Sync"
        ),
        .target(
            name: "JARVISLocation",
            dependencies: ["JARVISCore"],
            path: "JARVISApp/Services/Location"
        ),
        .testTarget(
            name: "JARVISTests",
            dependencies: ["JARVISCore", "JARVISVoice", "JARVISLLM", "JARVISServerSync", "JARVISLocation"],
            path: "JARVISTests"
        ),
    ]
)