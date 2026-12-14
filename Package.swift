// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "mISO",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "mISOCore", targets: ["mISOCore"]),
        .executable(name: "mISO", targets: ["mISO"])
    ],
    targets: [
        .target(
            name: "mISOCore",
            path: "Sources/mISOCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "mISO",
            dependencies: ["mISOCore"],
            path: "Sources/mISO",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "mISOTests",
            dependencies: ["mISOCore"],
            path: "Tests/mISOTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
