// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sahara",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "sahara", targets: ["sahara"]),
        .library(name: "SaharaCore", targets: ["SaharaCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        // Thin C shim over the private IOHIDEventSystemClient API used to read
        // Apple Silicon temperature sensors without root privileges.
        .target(
            name: "CIOHID",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation"),
            ]
        ),
        .target(
            name: "SaharaCore",
            dependencies: ["CIOHID"]
        ),
        .executableTarget(
            name: "sahara",
            dependencies: [
                "SaharaCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "SaharaCoreTests",
            dependencies: ["SaharaCore"]
        ),
    ]
)
