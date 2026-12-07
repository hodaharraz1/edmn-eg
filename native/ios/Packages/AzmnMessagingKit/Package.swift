// swift-tools-version: 6.0
import PackageDescription

// AzmnMessagingKit: the chat list and one conversation.
//
// The package exists from NATIVE-06A because the app's project.yml names it; XcodeGen fails on a missing path. The screens
// and the gateway over the generated client land with NATIVE-06B.
let package = Package(
    name: "AzmnMessagingKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AzmnMessagingKit", targets: ["AzmnMessagingKit"]),
    ],
    targets: [
        .target(name: "AzmnMessagingKit"),
    ]
)
