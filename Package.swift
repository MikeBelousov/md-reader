// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "mdReader",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "mdReader", targets: ["mdReader"])
    ],
    targets: [
        .executableTarget(
            name: "mdReader",
            path: "Sources/mdReader",
            resources: [
                .copy("Resources/Web")
            ]
        )
    ]
)
