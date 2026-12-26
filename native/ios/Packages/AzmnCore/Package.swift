// swift-tools-version: 6.0
import PackageDescription

// No external dependencies on purpose: this package is tokens, theme and shared helpers, and a design system that
// pulls in a dependency graph is a design system nobody can build offline.
let package = Package(
    name: "AzmnCore",
    // macOS is declared so `swift test` can run the package on a Mac runner: without it SwiftPM targets macOS 10.13 and
    // every SwiftUI symbol in the package is "only available in macOS ...". The apps still target iOS 17.
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AzmnCore", targets: ["AzmnCore"])
    ],
    targets: [
        // The Cairo files ship with the package so both apps get the brand face by linking AzmnCore, without either
        // project declaring a font. `.process` copies them to the bundle root, which is where `Bundle.module` looks.
        .target(name: "AzmnCore", resources: [.process("Resources")]),
        .testTarget(name: "AzmnCoreTests", dependencies: ["AzmnCore"])
    ]
)
