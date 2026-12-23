// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HLogic",
    platforms: [.macOS(.v15)],
    products: [.library(name: "HLogic", targets: ["HLogic"])],
    targets: [
        .target(name: "HLogic", path: "Sources/HLogic"),
        .testTarget(name: "HLogicTests", dependencies: ["HLogic"], path: "Tests/HLogicTests"),
    ]
)
