// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Zorp",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Zorp", targets: ["Zorp"])
    ],
    targets: [
        .executableTarget(
            name: "Zorp",
            dependencies: ["AstronomyEngineC"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .target(
            name: "AstronomyEngineC",
            path: "Vendor/AstronomyEngineC",
            publicHeadersPath: "include"
        ),
        .testTarget(
            name: "ZorpTests",
            dependencies: ["Zorp"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
