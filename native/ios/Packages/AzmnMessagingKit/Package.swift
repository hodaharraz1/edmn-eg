// swift-tools-version: 6.0
import PackageDescription

// AzmnMessagingKit: the inbox and one conversation on iOS. Models and views only.
//
// Like AzmnClassifiedsKit, the package holds no client and no generated type: the app implements MessagingCalling in its
// own Features06 group and hands the kit plain data.
let package = Package(
    name: "AzmnMessagingKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AzmnMessagingKit", targets: ["AzmnMessagingKit"]),
    ],
    dependencies: [
        .package(path: "../AzmnCore"),
    ],
    targets: [
        .target(name: "AzmnMessagingKit", dependencies: [.product(name: "AzmnCore", package: "AzmnCore")]),
    ]
)
