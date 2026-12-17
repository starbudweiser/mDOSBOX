// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "mDOSBOX",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "mDOSBOXCore", targets: ["mDOSBOXCore"]),
        .executable(name: "mDOSBOX", targets: ["mDOSBOX"])
    ],
    targets: [
        .target(
            name: "mDOSBOXCore",
            path: "Sources/mDOSBOXCore",
            resources: [
                .copy("Resources/Locales"),
                .copy("Resources/Database"),
                .copy("Resources/Logos")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "mDOSBOX",
            dependencies: ["mDOSBOXCore"],
            path: "Sources/mDOSBOX",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "mDOSBOXTests",
            dependencies: ["mDOSBOXCore"],
            path: "Tests/mDOSBOXTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
