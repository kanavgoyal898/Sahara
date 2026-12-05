// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sahara",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "sahara", targets: ["SaharaCLI"]),
        .library(name: "SaharaCore", targets: ["SaharaCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0")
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
        // Reads fan speeds from the System Management Controller.
        .target(
            name: "CSMC",
            linkerSettings: [
                .linkedFramework("IOKit")
            ]
        ),
        .target(
            name: "SaharaCore",
            dependencies: ["CIOHID", "CSMC"]
        ),
        .executableTarget(
            name: "SaharaCLI",
            dependencies: [
                "SaharaCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "SaharaCoreTests",
            dependencies: ["SaharaCore"]
        ),
        .testTarget(
            name: "SaharaCLITests",
            dependencies: ["SaharaCLI"]
        ),
    ]
)
