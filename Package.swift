// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "swift-node-parser",
    dependencies: [
        // 1. FIXED: Moved dependencies out of the targets array to the top level.
        // 2. FIXED: Updated version to match your Swift 6.x environment.
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "600.0.0"),
    ],
    targets: [
        .executableTarget(
            name: "swift-node-parser",
            dependencies: [
                // 3. FIXED: Linked the actual compiler products to this specific target
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
            ]
        ),
        .testTarget(
            name: "swift-node-parserTests",
            dependencies: ["swift-node-parser"]
        ),
    ],
    swiftLanguageModes: [.v6]
)