// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OutsetEngine",
    platforms: [.macOS(.v12)],
    products: [.library(name: "OutsetEngine", targets: ["OutsetEngine"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.2.0")
    ],
    targets: [
        .target(
            name: "OutsetEngine",
            dependencies: [.product(name: "ArgumentParser", package: "swift-argument-parser")],
            path: "Outset",
            exclude: ["Assets.xcassets", "Info.plist", "Outset.entitlements", "Preview Content"],
            swiftSettings: [.define("MANAGED_STATE_KEEPER")]
        )
    ],
    swiftLanguageModes: [.v5]
)
