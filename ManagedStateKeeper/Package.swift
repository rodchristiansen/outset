// swift-tools-version:6.0
import PackageDescription

// The window, Outset engine and privileged service share one executable.
let package = Package(
    name: "ManagedStateKeeper",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "managedstatekeeper", targets: ["ManagedStateKeeperApp"])
    ],
    dependencies: [.package(name: "OutsetEngine", path: "..")],
    targets: [
        .target(
            name: "ManagedStateKeeperXPC",
            path: "Sources/ManagedStateKeeperXPC"
        ),
        .executableTarget(
            name: "ManagedStateKeeperApp",
            dependencies: [
                "ManagedStateKeeperXPC",
                "ManagedStateKeeperHelper",
                .product(name: "OutsetEngine", package: "OutsetEngine"),
            ],
            path: "Sources/ManagedStateKeeperApp"
        ),
        .target(
            name: "ManagedStateKeeperHelper",
            dependencies: [
                "ManagedStateKeeperXPC",
                .product(name: "OutsetEngine", package: "OutsetEngine"),
            ],
            path: "Sources/ManagedStateKeeperHelper"
        ),
        .testTarget(
            name: "ManagedStateKeeperAppTests",
            dependencies: [
                "ManagedStateKeeperApp",
                "ManagedStateKeeperXPC",
                .product(name: "OutsetEngine", package: "OutsetEngine"),
            ],
            path: "Tests/ManagedStateKeeperAppTests"
        )
    ]
)
