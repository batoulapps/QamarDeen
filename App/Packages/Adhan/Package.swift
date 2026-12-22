// swift-tools-version:6.0

import PackageDescription

// Vendored copy of batoulapps/adhan-swift (MIT), kept in-tree so the app builds
// without network access. See LICENSE for the original copyright notice.
let package = Package(
    name: "Adhan",
    // Upstream's floor, kept as-is: a package may support older systems than
    // the app that consumes it, and lowering nothing means an eventual watchOS
    // or widget target can link the same copy.
    platforms: [
        .iOS(.v13),
        .watchOS(.v6),
    ],
    products: [
        .library(name: "Adhan", targets: ["Adhan"])
    ],
    targets: [
        .target(name: "Adhan", path: "Sources")
    ]
)
