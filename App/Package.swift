// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Lustra",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Lustra",
            path: "Sources/Lustra"
        ),
        .testTarget(
            name: "LustraTests",
            dependencies: ["Lustra"],
            path: "Tests/LustraTests"
        ),
    ]
)
