// swift-tools-version: 6.0
import PackageDescription

// CamKit: what every Cam Group app shares. Design components, language, About panel, and GitHub release updates.
let package = Package(
    name: "CamKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.library(name: "CamKit", targets: ["CamKit"])],
    targets: [
        .target(name: "CamKit", resources: [.process("Resources")]),
        .testTarget(name: "CamKitTests", dependencies: ["CamKit"]),
    ]
)
