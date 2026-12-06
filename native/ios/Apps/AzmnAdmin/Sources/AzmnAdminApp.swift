import AzmnCore
import SwiftUI

@main
struct AzmnAdminApp: App {
    var body: some Scene {
        WindowGroup { AzmnAdminRootView() }
    }
}

/// Phase 0.1 has no screen. The admin login (with its separate TOTP step) is the first screen, in 0.2.
struct AzmnAdminRootView: View {
    var body: some View {
        AzmnColors.background.ignoresSafeArea()
    }
}
