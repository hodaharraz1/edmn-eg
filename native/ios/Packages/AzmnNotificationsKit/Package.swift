// swift-tools-version: 6.0
import PackageDescription

// AzmnNotificationsKit: the notification centre and the push and deep-link handling.
//
// The package exists from NATIVE-06A because the app's project.yml names it; XcodeGen fails on a missing path. The screens
// and the gateway over the generated client land with NATIVE-06C.
let package = Package(
    name: "AzmnNotificationsKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AzmnNotificationsKit", targets: ["AzmnNotificationsKit"]),
    ],
    targets: [
        .target(name: "AzmnNotificationsKit"),
    ]
)
