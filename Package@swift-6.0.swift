// swift-tools-version:6.0
// Swift 6 and later build with this manifest, in the Swift 6 language mode. Swift 5.9 and 5.10 use Package.swift, which
// is the same apart from the language mode: keep the two in step.

import PackageDescription

let package = Package(
    name: "DataStream",
    products: [
        .library(name: "DataStream", targets: ["DataStream"]),
    ],
    dependencies: [
        .package(url: "https://github.com/hughbe/SwiftBitField", from: "1.0.1"),
    ],
    targets: [
        .target(
            name: "DataStream",
            dependencies: [.product(name: "BitField", package: "SwiftBitField")]),
        .testTarget(
            name: "DataStreamTests",
            dependencies: ["DataStream"]),
    ],
    swiftLanguageModes: [.v6]
)
