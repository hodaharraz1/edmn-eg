// swift-tools-version: 6.0
import PackageDescription

// AzmnClassifiedsKit: the ads sections, browse, one listing, my ads and the new-ad wizard.
//
// The package exists from NATIVE-06A because the app's project.yml names it; XcodeGen fails on a missing path. The screens
// and the gateway over the generated client land with the iOS classifieds package.
let package = Package(
    name: "AzmnClassifiedsKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AzmnClassifiedsKit", targets: ["AzmnClassifiedsKit"]),
    ],
    targets: [
        .target(name: "AzmnClassifiedsKit"),
    ]
)
