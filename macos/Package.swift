// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "FloatTranslateMac",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(
            name: "FloatTranslateMac",
            path: "Sources/FloatTranslateMac"
        )
    ]
)
