// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Photogram",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "PhotogrammetryKit", targets: ["PhotogrammetryKit"]),
        .executable(name: "photogram", targets: ["photogram"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "PhotogrammetryKit"
        ),
        .executableTarget(
            name: "photogram",
            dependencies: [
                "PhotogrammetryKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "PhotogrammetryKitTests",
            dependencies: ["PhotogrammetryKit"]
        ),
    ]
)
