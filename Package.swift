// swift-tools-version:5.9
// Only for testing without a Mac. The app itself is CardScanner.xcodeproj.
// Covers everything except the camera, Apple's text reader and the screens.
import PackageDescription

let package = Package(
    name: "CardScanner",
    targets: [
        .target(name: "UIKit", path: "Tests/Linux/UIKit"),
        .target(name: "CardScanner", dependencies: ["UIKit"], path: ".", sources: ["App/Model", "App/Scan/ScanModel.swift", "Tests/Linux/TextRecognizer.swift"], swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals"), .define("DEBUG")]),
        .testTarget(name: "CardScannerTests", dependencies: ["CardScanner", "UIKit"], path: "Tests", exclude: ["Linux"]),
    ]
)
