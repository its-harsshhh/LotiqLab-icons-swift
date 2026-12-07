// swift-tools-version:5.9
// LotiqLab animated icons for SwiftUI. https://lotiqlab.com/animated-icons
import PackageDescription

let package = Package(
    name: "LotiqLabIcons",
    platforms: [.iOS(.v15), .macOS(.v12), .tvOS(.v15), .watchOS(.v8), .visionOS(.v1)],
    products: [.library(name: "LotiqLabIcons", targets: ["LotiqLabIcons"])],
    targets: [
        .target(name: "LotiqLabIcons"),
        .testTarget(name: "LotiqLabIconsTests", dependencies: ["LotiqLabIcons"], resources: [.copy("golden.json")]),
    ]
)
