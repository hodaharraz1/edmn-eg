// swift-tools-version: 6.0
import PackageDescription

// The generated clients: one target per API spec, produced at build time by swift-openapi-generator from the spec that
// scripts/native/generate-native-api.ts --stage puts inside each target (`openapi.json`), next to
// `openapi-generator-config.yaml`. Nothing generated is committed: 228 operations of generated Swift in a diff hides the
// hand-written code, and the spec's SHA-256 (native/api-spec.lock) is what a reviewer checks.
//
// Two targets, not one: the customer app must not link the admin API surface and the admin app must not link the
// customer one, so a wrong call fails at compile time instead of at review time.
let package = Package(
    name: "AzmnAPI",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AzmnAPIMobile", targets: ["AzmnAPIMobile"]),
        .library(name: "AzmnAPIAdmin", targets: ["AzmnAPIAdmin"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-openapi-generator", from: "1.14.0"),
        .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.13.0"),
        .package(url: "https://github.com/apple/swift-openapi-urlsession", from: "1.4.0"),
    ],
    targets: [
        .target(
            name: "AzmnAPIMobile",
            dependencies: [
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession"),
            ],
            plugins: [.plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator")]
        ),
        .target(
            name: "AzmnAPIAdmin",
            dependencies: [
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession"),
            ],
            plugins: [.plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator")]
        ),
    ]
)
