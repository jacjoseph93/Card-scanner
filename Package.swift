// swift-tools-version:5.9
// Only for testing the card logic without a Mac. The app itself is built from project.yml.
import PackageDescription

let package = Package(
    name: "CardScanner",
    targets: [
        .target(name: "CardScanner", path: "App/Model", exclude: ["CardCollection.swift"], swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals")]),
        .testTarget(name: "CardScannerTests", dependencies: ["CardScanner"], path: "Tests", exclude: ["AppTests.swift"]),
    ]
)
