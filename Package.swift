// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacBookCoach",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "MacBookCoach",
            path: "Sources/MacBookCoach"
        )
    ]
)
