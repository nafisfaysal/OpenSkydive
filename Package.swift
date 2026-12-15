// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OpenSkydive",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "OpenSkydive", targets: ["OpenSkydive"])],
    targets: [
        .executableTarget(name: "OpenSkydive"),
        .testTarget(name: "OpenSkydiveTests", dependencies: ["OpenSkydive"])
    ],
    swiftLanguageModes: [.v5]
)
