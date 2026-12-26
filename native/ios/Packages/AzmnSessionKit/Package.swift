// swift-tools-version: 6.0
import PackageDescription

// The session on iOS: the tokens in the Keychain, and the one place that decides whether the app is signed in. Kept out
// of AzmnCore (design tokens only) so `swift test` runs it on macOS with no simulator, like the Android module's JVM
// tests. The module is "Kit" so the type inside it can keep the platform-neutral name `AzmnSession`.
let package = Package(
    name: "AzmnSessionKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "AzmnSessionKit", targets: ["AzmnSessionKit"])],
    targets: [
        .target(name: "AzmnSessionKit"),
        .testTarget(name: "AzmnSessionKitTests", dependencies: ["AzmnSessionKit"]),
    ]
)
