// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Rmitting",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .executable(name: "Rmitting", targets: ["Rmitting"])
    ],
    targets: [
        .executableTarget(
            name: "Rmitting",
            path: "Sources/Rmitting",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("EventKit")
            ]
        ),
        .testTarget(
            name: "RmittingTests",
            dependencies: ["Rmitting"],
            path: "Tests/RmittingTests"
        )
    ]
)
