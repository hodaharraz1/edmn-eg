import AzmnCore
import SwiftUI
import UIKit

/// The signed-in and signed-out shell are the same: five tabs, each with its own back stack. Browsing never asks for an
/// account; only the three account tabs do. The sign-in screens sit above the tabs and close themselves on success.
struct AppShell: View {
    @ObservedObject var model: AppModel
    /// The onboarding's sign-in link hands over here: the app has no route of its own above the shell.
    var startAtLogin = false
    @StateObject private var router = AzmnRouter()
    @ObservedObject private var hooks = ShellHooks.shared
    /// The floating bar's hide-on-scroll state: the reader feeds it, the bar draws it.
    @StateObject private var navBar = AzmnNavBarScrollModel()
    /// Flutter's ScaffoldMessenger: one snackbar for the whole shell, drawn above the floating bar.
    @StateObject private var snackbar = AzmnSnackbarPresenter()
    @State private var keyboardShown = false
    // SAFE-DEALS: the «+» entry and what it opens. The provider's creation sheet is its own presentation; the two other
    // options are routes, pushed on the tab in hand.
    @State private var createOpen = false
    @State private var createService = false
    @State private var createLink: String?

    /// The «+» is not a tab: it never becomes the selected pill and it is handled before the tab switch below.
    private static let createEntryId = 99

    var body: some View {
        ZStack(alignment: .bottom) {
            // The system tab bar is hidden and the floating pill stands in its place (EdmnMotionNavigation in Flutter).
            // The inset is the bar's clearance, so a scrolling screen can pass under the pill without losing its last row.
            TabView(selection: $router.tab) {
                tabStack(.home) { HomeView(model: model, router: router) }
                    .tag(AzmnTab.home)
                tabStack(.categories) { CategoriesView(model: model, router: router) }
                    .tag(AzmnTab.categories)
                tabStack(.wallet) { FeatureHost(feature: "wallet", model: model, router: router) }
                    .tag(AzmnTab.wallet)
                tabStack(.cart) { FeatureHost(feature: "cart", model: model, router: router) }
                    .tag(AzmnTab.cart)
                tabStack(.orders) { FeatureHost(feature: "orders", model: model, router: router) }
                    .tag(AzmnTab.orders)
            }
            // The bar hands back the tapped item's id, not its place in the list. Reading it as a place made the «+»
            // (id 99) index past the end of the six items, and the app closed on the tap.
            AzmnFloatingTabBar(items: barItems, selected: router.tab.rawValue, scroll: navBar) { id in
                if id == Self.createEntryId {
                    createOpen = true
                    return
                }
                guard let tab = AzmnTab(rawValue: id) else { return }
                // Re-tapping the tab in hand pops it to its root, the way Flutter's `goBranch` does; tapping another
                // tab switches, keeping that tab where the user left it.
                if tab == router.tab {
                    router.popToRoot(tab)
                } else {
                    router.tab = tab
                }
            }
            // A system tab bar stays behind the keyboard. The pill lives in a stack that shrinks above the keyboard, so it
            // rode up and covered the results under a search field (UI test screenshot); it steps aside while typing.
            .opacity(keyboardShown ? 0 : 1)
            .allowsHitTesting(!keyboardShown)
            .accessibilityHidden(keyboardShown)
            // Feeds the bar from the scroll views on screen. It draws nothing and is not in the way.
            if !router.authOpen {
                AzmnNavBarScrollReader(model: navBar)
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
        .sheet(isPresented: $createOpen) {
            DealCreateSheet { pick in openCreate(pick) }
        }
        .sheet(isPresented: $createService) {
            NewServiceDealView(model: model, initialType: "SERVICE") { link in
                createService = false
                createLink = link
            }
        }
        .alert("safeDealsLinkTitle", isPresented: Binding(get: { createLink != nil }, set: { if !$0 { createLink = nil } })) {
            Button("safeDealsCopyLink") {
                UIPasteboard.general.string = createLink
                createLink = nil
            }
            Button("done", role: .cancel) { createLink = nil }
        } message: {
            Text("safeDealsCopyHint")
        }
        .azmnSnackbar(snackbar, bottomInset: AzmnFloatingTabBar.clearance)
        .environmentObject(snackbar)
        .onChange(of: router.tab) { _, newValue in
            // A tab change always brings the bar back, as `didUpdateWidget` does in Flutter.
            navBar.tabChanged()
            // A signed-out user who reaches for wallet, cart or orders is sent to sign-in, as the Flutter redirect does.
            if newValue.needsAccount && model.session == nil {
                router.tab = .home
                router.openLogin()
            }
        }
        .onChange(of: hooks.pending) { _, route in
            guard let route = hooks.consume() else { return }
            router.open(route)
        }
        .onChange(of: hooks.pendingCategory) { _, slug in
            guard let slug = hooks.consumeCategory() else { return }
            Task { await openCategory(slug) }
        }
        // The bar is under the sign-in cover while it is up, so it comes back shown when the cover closes.
        .fullScreenCover(isPresented: $router.authOpen, onDismiss: { navBar.topReached() }) {
            AuthFlow(model: model, router: router)
        }
        .onChange(of: model.session?.userId) { _, userId in
            if userId != nil {
                router.closeAuth()
                // The badge is on the tab bar, so the cart is loaded once the app knows who is signed in.
                Task { await model.cart.refresh() }
            }
        }
        .task {
            if startAtLogin { router.openLogin() }
            // LINK-COLD-01: a link that launched the app is handed to `ShellHooks` before this view exists, so the two
            // `onChange` handlers above never saw it. Whatever is still waiting is opened once, here.
            if let route = hooks.consume() { router.open(route) }
            if let slug = hooks.consumeCategory() { await openCategory(slug) }
        }
    }

    /// A `/category/{slug}` link: the catalog owns the id behind the slug, so the route is built from the server's
    /// answer. A slug the server does not know opens nothing, which is the same rule every other unknown link follows.
    private func openCategory(_ slug: String) async {
        guard let category = await model.category(slug: slug) else { return }
        router.open(.category(id: category.id, slug: category.slug, name: category.nameAr))
    }

    /// The five tabs, in the Flutter router's order, with the cart badge the app already tracked.
    private var barItems: [AzmnFloatingTabBar.Item] {
        [
            .init(
                id: AzmnTab.home.rawValue,
                glyph: AzmnIcons.homeOutlined,
                activeGlyph: AzmnIcons.homeRounded,
                titleKey: "home"
            ),
            .init(
                id: AzmnTab.categories.rawValue,
                glyph: AzmnIcons.gridViewOutlined,
                activeGlyph: AzmnIcons.gridViewRounded,
                titleKey: "categories"
            ),
            .init(
                id: AzmnTab.wallet.rawValue,
                glyph: AzmnIcons.walletOutlined,
                activeGlyph: AzmnIcons.walletRounded,
                titleKey: "wallet"
            ),
            .init(
                id: AzmnTab.cart.rawValue,
                glyph: AzmnIcons.cartOutlined,
                activeGlyph: AzmnIcons.cartRounded,
                titleKey: "cartTitle",
                badge: model.cart.cart?.itemCount ?? 0
            ),
            .init(
                id: AzmnTab.orders.rawValue,
                glyph: AzmnIcons.bagOutlined,
                activeGlyph: AzmnIcons.bagRounded,
                titleKey: "myOrders"
            ),
            // SAFE-DEALS: «+» opens the three ways to start a protected deal.
            .init(
                id: Self.createEntryId,
                glyph: AzmnIcons.addRounded,
                activeGlyph: AzmnIcons.addRounded,
                titleKey: "createEntry"
            ),
        ]
    }

    /// The «+» options: the product deal and joining by link are pushed on the tab in hand; the provider's creation
    /// sheet is a sheet of its own, exactly as the home page opens it. The sheet closes first, then the next thing opens,
    /// so two presentations never fight over the screen.
    private func openCreate(_ pick: String) {
        createOpen = false
        switch pick {
        case "product":
            router.push(.feature(feature: "deals", screen: "new", args: [:]))
        case "service":
            // The chooser's dismissal has to land before the next sheet goes up, or the two presentations collide.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                createService = true
            }
        default:
            router.push(.feature(feature: "deals", screen: "join", args: [:]))
        }
    }

    private func tabStack<Content: View>(_ tab: AzmnTab, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: router.path(for: tab)) {
            content()
                .modifier(FloatingBarClearance())
                .navigationDestination(for: Route.self) { route in
                    RouteView(route: route, model: model, router: router)
                        .modifier(FloatingBarClearance())
                }
                .toolbar(.hidden, for: .tabBar)
        }
    }
}

/// APP-05: the room the floating pill takes, reserved on every screen of every tab. It used to be one inset on the
/// TabView, but the TabView hosts its pages (and the NavigationStack its pushed screens) in UIKit controllers that do not
/// pass a SwiftUI inset down, so a screen's own bottom bar (the product page's add-to-cart and buy-now) sat under the
/// pill. Put on the screen itself, the inset is honoured, and a screen's own `safeAreaInset` lands above it.
private struct FloatingBarClearance: ViewModifier {
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: AzmnFloatingTabBar.clearance)
        }
    }
}

/// The screen a route names. One switch, so a new screen is one line here and one case in `Route`.
struct RouteView: View {
    let route: Route
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    var body: some View {
        switch route {
        case .category(_, _, let name):
            ProductListView(
                model: model,
                router: router,
                titleKey: nil,
                titleText: name,
                base: ProductQuery(categoryId: categoryId(route))
            )
        case .search(let query, let sort):
            ProductListView(
                model: model,
                router: router,
                titleKey: "searchTitle",
                titleText: nil,
                base: ProductQuery(q: query, sort: sort),
                searchable: true
            )
        case .product(let slug):
            ProductView(model: model, router: router, slug: slug)
        case .productQuestions(let slug):
            ProductView(model: model, router: router, slug: slug, focusQA: true)
        case .store(let slug):
            StoreView(model: model, router: router, slug: slug)
        case .questions(let productId, _):
            QuestionsView(model: model, productId: productId)
        case .recentlyViewed:
            RecentlyViewedView(model: model, router: router)
        case .home:
            HomeView(model: model, router: router)
        case .wallet:
            FeatureHost(feature: "wallet", model: model, router: router)
        case .account:
            MeView(model: model, router: router)
        case .feature(let feature, let screen, let args):
            FeatureRegistry.find(feature)?.screen(screen, args: args, env: FeatureEnv(router: router, model: model))
                ?? AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }

    private func categoryId(_ route: Route) -> UUID? {
        if case .category(let id, _, _) = route { return id }
        return nil
    }
}

/// A tab that a later package owns: the registry entry for its root screen.
struct FeatureHost: View {
    let feature: String
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    var body: some View {
        FeatureRegistry.find(feature)?.screen("root", args: [:], env: FeatureEnv(router: router, model: model))
            ?? AnyView(AzmnMessageState(titleKey: "unavailable"))
    }
}

/// The sign-in stack: login at the root, registration, recovery and verification pushed on top.
struct AuthFlow: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    var body: some View {
        NavigationStack(path: $router.authPath) {
            LoginView(model: model, onRegister: { router.pushAuth(.register) }, onForgot: { router.pushAuth(.forgot) })
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { router.closeAuth() } label: { Text("continueAsGuest") }
                    }
                }
                .navigationDestination(for: AuthRoute.self) { route in
                    switch route {
                    case .login:
                        LoginView(model: model)
                    case .register:
                        RegisterView(model: model, onBack: { router.authPath.removeLast() })
                    case .forgot:
                        ForgotPasswordView(
                            model: model,
                            onBack: { router.authPath.removeLast() },
                            onHaveLink: { router.pushAuth(.reset(token: nil)) }
                        )
                    case .reset(let token):
                        ResetPasswordView(
                            model: model,
                            token: token,
                            onBack: { router.authPath.removeLast() },
                            onDone: { router.closeAuth() }
                        )
                    case .verify(let channel):
                        VerifyView(
                            model: model,
                            channel: channel,
                            onBack: { router.authPath.removeLast() },
                            onVerified: { router.authPath.removeLast() }
                        )
                    }
                }
        }
        // The direction comes from RootView, which follows the chosen language; forcing right-to-left here laid the
        // English sign-in screens out mirrored.
    }
}
