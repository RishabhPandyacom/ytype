// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ytype",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.9.1")
    ],
    targets: [
        .executableTarget(
            name: "Ytype",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")],
            path: "Sources/Ytype",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
