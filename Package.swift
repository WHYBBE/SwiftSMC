// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "SwiftSMC",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "SwiftSMCCore", targets: ["SwiftSMCCore"]),
        .executable(name: "swift-smc", targets: ["SwiftSMCCLI"]),
        .executable(name: "SwiftSMC", targets: ["SwiftSMCGUI"])
    ],
    targets: [
        .target(
            name: "CSMCBridge",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("IOKit")
            ]
        ),
        .target(
            name: "SwiftSMCCore",
            dependencies: ["CSMCBridge"]
        ),
        .executableTarget(
            name: "SwiftSMCCLI",
            dependencies: ["SwiftSMCCore"]
        ),
        .executableTarget(
            name: "SwiftSMCGUI",
            dependencies: ["SwiftSMCCore"]
        )
    ]
)
