// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sahara",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SaharaCore", targets: ["SaharaCore"]),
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
        .testTarget(
            name: "SaharaCoreTests",
            dependencies: ["SaharaCore"]
        ),
    ]
)
