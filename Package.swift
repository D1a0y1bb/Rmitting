// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "AntaTODO",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .executable(name: "AntaTODO", targets: ["AntaTODO"])
    ],
    targets: [
        .executableTarget(
            name: "AntaTODO",
            path: "Sources/AntaTODO",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("EventKit")
            ]
        ),
        .testTarget(
            name: "AntaTODOTests",
            dependencies: ["AntaTODO"],
            path: "Tests/AntaTODOTests"
        )
    ]
)
