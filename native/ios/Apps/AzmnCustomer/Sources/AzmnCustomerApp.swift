import AzmnCore
import SwiftUI

@main
struct AzmnCustomerApp: App {
    var body: some Scene {
        WindowGroup { AzmnRootView() }
    }
}

/// Phase 0.1 has no screen: the app launches into the brand background and nothing else. The login screen is the first
/// thing that lands here, in 0.2.
struct AzmnRootView: View {
    var body: some View {
        AzmnColors.background.ignoresSafeArea()
    }
}
