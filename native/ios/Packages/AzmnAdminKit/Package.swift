// swift-tools-version: 5.9
import PackageDescription

/**
 The admin app's logic, with no SwiftUI and no generated client in it: the screen models, the money and status formatting,
 the monitoring table and the sign-in gate. The live gateway over AzmnAPIAdmin and the screens themselves live in
 Apps/AzmnAdmin, exactly as the Android admin app keeps its gateway in :app:admin.

 Parity rule: every rule here has a twin in native/android/app/admin (AdminFormat, AdminStatus, MonitorSpecs, AdminModel),
 and both follow the Flutter admin app.
 */
let package = Package(
    name: "AzmnAdminKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "AzmnAdminKit", targets: ["AzmnAdminKit"])],
    targets: [
        .target(name: "AzmnAdminKit"),
        .testTarget(name: "AzmnAdminKitTests", dependencies: ["AzmnAdminKit"]),
    ]
)
