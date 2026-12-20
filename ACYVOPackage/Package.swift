// swift-tools-version:5.9
import PackageDescription

// ACYVOCore is plain Swift and also builds on Linux (used for fast tests).
// ACYVOKit (SwiftUI + EventKit) and the snapshot tool only exist on macOS.
var products: [Product] = [
    .library(name: "ACYVOCore", targets: ["ACYVOCore"]),
]
var targets: [Target] = [
    .target(name: "ACYVOCore"),
    .testTarget(name: "ACYVOCoreTests", dependencies: ["ACYVOCore"]),
]

#if os(macOS)
products.append(.library(name: "ACYVOKit", targets: ["ACYVOKit"]))
targets.append(.target(name: "ACYVOKit", dependencies: ["ACYVOCore"]))
targets.append(.executableTarget(name: "ACYVOSnapshot", dependencies: ["ACYVOKit", "ACYVOCore"]))
#endif

let package = Package(
    name: "ACYVOPackage",
    platforms: [.macOS(.v14)],
    products: products,
    targets: targets
)
