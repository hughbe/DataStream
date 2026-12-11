// swift-tools-version:5.5
// Benchmarks for DataStream. A separate package, so depending on DataStream never pulls this in.
//
//     swift run -c release --package-path Benchmarks

import PackageDescription

let package = Package(
    name: "DataStreamBenchmarks",
    dependencies: [
        .package(name: "DataStream", path: ".."),
    ],
    targets: [
        .executableTarget(
            name: "DataStreamBenchmarks",
            dependencies: [.product(name: "DataStream", package: "DataStream")]),
    ]
)
