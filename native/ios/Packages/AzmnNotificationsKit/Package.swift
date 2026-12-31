// swift-tools-version: 6.0
import PackageDescription

// AzmnNotificationsKit: the notification centre, the push notice and the push registration surface on iOS. Models and
// views only: the app implements NotificationsCalling in its own Features06 group and hands the kit plain data.
let package = Package(
    name: "AzmnNotificationsKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AzmnNotificationsKit", targets: ["AzmnNotificationsKit"]),
    ],
    dependencies: [
        .package(path: "../AzmnCore"),
    ],
    targets: [
        .target(name: "AzmnNotificationsKit", dependencies: [.product(name: "AzmnCore", package: "AzmnCore")]),
    ]
)
