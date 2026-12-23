import Foundation
import SwiftUI

/// The five tabs, in the Flutter order.
enum AzmnTab: Int, CaseIterable, Hashable {
    /// `services` is the protected-deal home for service providers and the people who pay them (SERVICES-TAB-01).
    /// The cart is not a tab: it is pushed from the home header's cart button (CART-TOP-01).
    case home, categories, wallet, orders, services

    /// Wallet and orders need an account, so a signed-out user is sent to sign-in first.
    var needsAccount: Bool { self == .wallet || self == .orders }
}

/// Every screen a tab can push, plus the home root a link can name. Plain data, so a route can be compared and restored
/// without the feature importing views.
enum Route: Hashable {
    /// The home tab at its root. A link that carries no path means home, and the router answers it by switching to the
    /// tab and clearing its stack instead of pushing a screen.
    case home
    case category(id: UUID, slug: String, name: String)
    /// Flutter's `/search?sort=newest` (`catalog_home_screen.dart:100`): the list opens with the sort chosen.
    case search(String, sort: String?)
    case product(slug: String)
    /// `/wallet` and `/account/wallet` name the wallet TAB, not a screen: the router selects the tab and clears its stack,
    /// the answer `.home` gives a `/` link. Pushing the wallet root left the tab bar on another tab while it was showing.
    case wallet
    /// `/product/{slug}#qa`: the same page, opened at its questions section (LINK-QA-01). The anchor is the whole reason
    /// the link carries a fragment, so it gets its own case rather than a flag on every other product push.
    case productQuestions(slug: String)
    case store(slug: String)
    case questions(productId: UUID, title: String)
    case recentlyViewed
    case account
    /// A screen owned by a later package. `feature` picks the registry entry, `args` carry its parameters.
    case feature(feature: String, screen: String, args: [String: String])
}

/// The sign-in screens sit above every tab and close themselves on success.
enum AuthRoute: Hashable {
    case login, register, forgot
    case reset(token: String?)
    case verify(channel: String)
}

/// One back stack per tab, so a tab keeps its place when the user switches away and back (the Flutter shell does the same
/// with branches), and one stack for the sign-in overlay.
@MainActor
final class AzmnRouter: ObservableObject {
    @Published var tab: AzmnTab = .home
    @Published var homePath: [Route] = []
    @Published var categoriesPath: [Route] = []
    @Published var walletPath: [Route] = []
    @Published var ordersPath: [Route] = []
    @Published var servicesPath: [Route] = []
    @Published var authOpen = false
    @Published var authPath: [AuthRoute] = []

    func path(for tab: AzmnTab) -> Binding<[Route]> {
        switch tab {
        case .home: return Binding(get: { self.homePath }, set: { self.homePath = $0 })
        case .categories: return Binding(get: { self.categoriesPath }, set: { self.categoriesPath = $0 })
        case .wallet: return Binding(get: { self.walletPath }, set: { self.walletPath = $0 })
        case .orders: return Binding(get: { self.ordersPath }, set: { self.ordersPath = $0 })
        case .services: return Binding(get: { self.servicesPath }, set: { self.servicesPath = $0 })
        }
    }

    /// Opens a route that came from outside the app: a link or a notification. `.home` names a tab, not a screen, so
    /// it selects the tab and clears its stack - the answer the Android navigator gives `Route.Home`, and what
    /// `context.go('/')` does in the Flutter router.
    func open(_ route: Route) {
        switch route {
        case .home:
            tab = .home
            homePath = []
        case .wallet:
            tab = .wallet
            walletPath = []
        default:
            push(route)
        }
    }

    /// Flutter's `goBranch(i, initialLocation: i == shell.currentIndex)` (`apps/customer_mobile/lib/src/router.dart:187`):
    /// tapping the tab you are already on pops that tab's stack back to its root instead of doing nothing.
    func popToRoot(_ target: AzmnTab) {
        switch target {
        case .home: homePath.removeAll()
        case .categories: categoriesPath.removeAll()
        case .wallet: walletPath.removeAll()
        case .orders: ordersPath.removeAll()
        case .services: servicesPath.removeAll()
        }
    }

    func push(_ route: Route) {
        switch tab {
        case .home: homePath.append(route)
        case .categories: categoriesPath.append(route)
        case .wallet: walletPath.append(route)
        case .orders: ordersPath.append(route)
        case .services: servicesPath.append(route)
        }
    }

    func select(_ target: AzmnTab, signedIn: Bool) {
        if target.needsAccount && !signedIn {
            openLogin()
        } else {
            tab = target
        }
    }

    /// The cart is a screen pushed on the tab in hand, not a tab (CART-TOP-01). A guest is sent to sign-in first.
    func openCart(signedIn: Bool) {
        if signedIn {
            push(.feature(feature: "cart", screen: "root", args: [:]))
        } else {
            openLogin()
        }
    }

    func openLogin() {
        authPath = []
        authOpen = true
    }

    func pushAuth(_ route: AuthRoute) { authPath.append(route) }

    func closeAuth() {
        authOpen = false
        authPath = []
    }
}
