// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ConsentKit",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "ConsentKit", targets: ["ConsentKit"])],
    targets: [
        // Everything that is not drawing: Foundation only, so it is tested on Linux too.
        .target(name: "ConsentKitCore"),
        .target(
            name: "ConsentKit",
            dependencies: ["ConsentKitCore"],
            resources: [
                .copy("Resources/consentkit_parity.json"),
                .copy("Resources/consentkit_words.json"),
                .copy("Resources/PrivacyInfo.xcprivacy"),
            ]
        ),
        .testTarget(name: "ConsentKitCoreTests", dependencies: ["ConsentKitCore"]),
        .testTarget(name: "ConsentKitTests", dependencies: ["ConsentKit"]),
    ]
)
