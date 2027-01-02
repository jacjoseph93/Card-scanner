// swift-tools-version:5.9
// Only for testing without a Mac. The app itself is Jazka.xcodeproj.
// Covers everything except the camera, Apple's text reader and the screens.
import PackageDescription

let package = Package(
    name: "Jazka",
    targets: [
        .target(name: "UIKit", path: "Tests/Linux/UIKit"),
        .target(name: "Jazka", dependencies: ["UIKit"], path: ".", sources: ["App/Model", "App/Trade", "App/Scan/ScanModel.swift", "Tests/Linux/TextRecognizer.swift"], swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals"), .define("DEBUG")]),
        .testTarget(name: "JazkaTests", dependencies: ["Jazka", "UIKit"], path: "Tests", exclude: ["Linux"]),
    ]
)
