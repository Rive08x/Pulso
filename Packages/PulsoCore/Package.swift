// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PulsoCore",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [.library(name: "PulsoCore", targets: ["PulsoCore"])],
    targets: [
        .target(name: "PulsoCore", resources: [.process("Resources")]),
        .testTarget(name: "PulsoCoreTests", dependencies: ["PulsoCore"]),
    ]
)
