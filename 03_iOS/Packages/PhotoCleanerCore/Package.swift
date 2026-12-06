// swift-tools-version:5.9
import PackageDescription

// Package thuần Foundation: không import UIKit/Vision/Photos để `swift test` chạy được cả trên Linux/Windows.
let package = Package(
    name: "PhotoCleanerCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "PhotoCleanerCore", targets: ["PhotoCleanerCore"])
    ],
    targets: [
        .target(name: "PhotoCleanerCore"),
        .testTarget(name: "PhotoCleanerCoreTests", dependencies: ["PhotoCleanerCore"])
    ]
)
