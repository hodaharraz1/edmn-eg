// swift-tools-version: 6.0
import PackageDescription

// AzmnClassifiedsKit: the ads board on iOS. Models and views only.
//
// The package holds no client and no generated type: the app owns the generated client and the session, so it implements
// ClassifiedsCalling in its own Features06 group and hands the kit plain data. That keeps a generator rename away from
// these views and keeps one HTTP stack in the app.
let package = Package(
    name: "AzmnClassifiedsKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AzmnClassifiedsKit", targets: ["AzmnClassifiedsKit"]),
    ],
    dependencies: [
        .package(path: "../AzmnCore"),
    ],
    targets: [
        .target(name: "AzmnClassifiedsKit", dependencies: [.product(name: "AzmnCore", package: "AzmnCore")]),
    ]
)
