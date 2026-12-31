import AzmnCore
import SwiftUI
import UIKit

/// CHROME-01: the system bars wear the brand. Without this every pushed screen showed UIKit's own navigation bar: a
/// blue «رجوع» in the system face, a hairline under it and an empty title, above a screen drawn in Cairo and brand blue,
/// which read on the phone as a broken screen (owner, TestFlight build 100097). Set once at launch, before the first bar
/// is drawn, so every NavigationStack in the app picks it up.
@MainActor
enum AzmnChrome {
    static func apply() {
        // The bars are UIKit: they need the faces registered before the first one is laid out, not when the first
        // SwiftUI text happens to ask for Cairo.
        AzmnCairo.register()
        let tint = UIColor(AzmnColors.primary)
        let ink = UIColor(AzmnColors.textPrimary)
        let title = UIFont(name: "Cairo-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)
        let largeTitle = UIFont(name: "Cairo-Bold", size: 30) ?? .boldSystemFont(ofSize: 30)
        let button = UIFont(name: "Cairo-SemiBold", size: 16) ?? .systemFont(ofSize: 16, weight: .semibold)

        let plain = UIBarButtonItemAppearance(style: .plain)
        plain.normal.titleTextAttributes = [.font: button, .foregroundColor: tint]

        // The back button is the chevron alone, the way Arabic iOS apps draw it: the word «رجوع» beside it took the
        // whole bar on screens that have no title.
        let back = UIBarButtonItemAppearance(style: .plain)
        back.normal.titleTextAttributes = [.font: button, .foregroundColor: UIColor.clear]
        back.highlighted.titleTextAttributes = [.font: button, .foregroundColor: UIColor.clear]

        // Backgrounds stay the system's own (clear at the top, blurred once content scrolls under), so a screen that
        // draws its own header behind the status bar, as home does, is not covered by a painted bar.
        func dress(_ bar: UINavigationBarAppearance) -> UINavigationBarAppearance {
            bar.shadowColor = .clear
            bar.titleTextAttributes = [.font: title, .foregroundColor: ink]
            bar.largeTitleTextAttributes = [.font: largeTitle, .foregroundColor: ink]
            bar.buttonAppearance = plain
            bar.doneButtonAppearance = plain
            bar.backButtonAppearance = back
            return bar
        }
        let scrolled = UINavigationBarAppearance()
        scrolled.configureWithDefaultBackground()
        let atTop = UINavigationBarAppearance()
        atTop.configureWithTransparentBackground()

        let proxy = UINavigationBar.appearance()
        proxy.standardAppearance = dress(scrolled)
        proxy.compactAppearance = dress(scrolled)
        proxy.scrollEdgeAppearance = dress(atTop)
        proxy.compactScrollEdgeAppearance = dress(atTop)
        proxy.tintColor = tint
    }
}
