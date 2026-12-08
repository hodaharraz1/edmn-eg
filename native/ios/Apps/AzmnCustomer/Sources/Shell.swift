import AzmnCore
import SwiftUI

/// The signed-in and signed-out shell are the same: five tabs, each with its own back stack. Browsing never asks for an
/// account; only the three account tabs do. The sign-in screens sit above the tabs and close themselves on success.
struct AppShell: View {
    @ObservedObject var model: AppModel
    @StateObject private var router = AzmnRouter()
    @ObservedObject private var hooks = ShellHooks.shared

    var body: some View {
        TabView(selection: $router.tab) {
            tabStack(.home) { HomeView(model: model, router: router) }
                .tabItem { Label("home", systemImage: "house") }
                .tag(AzmnTab.home)
            tabStack(.categories) { CategoriesView(model: model, router: router) }
                .tabItem { Label("categories", systemImage: "square.grid.2x2") }
                .tag(AzmnTab.categories)
            tabStack(.wallet) { FeatureHost(feature: "wallet", model: model, router: router) }
                .tabItem { Label("wallet", systemImage: "creditcard") }
                .tag(AzmnTab.wallet)
            tabStack(.cart) { FeatureHost(feature: "cart", model: model, router: router) }
                .tabItem { Label("cartTitle", systemImage: "cart") }
                .badge(model.cart.cart?.itemCount ?? 0)
                .tag(AzmnTab.cart)
            tabStack(.orders) { FeatureHost(feature: "orders", model: model, router: router) }
                .tabItem { Label("myOrders", systemImage: "list.bullet") }
                .tag(AzmnTab.orders)
        }
        .tint(AzmnColors.primary)
        .onChange(of: router.tab) { _, newValue in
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
        .fullScreenCover(isPresented: $router.authOpen) {
            AuthFlow(model: model, router: router)
        }
        .onChange(of: model.session?.userId) { _, userId in
            if userId != nil {
                router.closeAuth()
                // The badge is on the tab bar, so the cart is loaded once the app knows who is signed in.
                Task { await model.cart.refresh() }
            }
        }
    }

    private func tabStack<Content: View>(_ tab: AzmnTab, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: router.path(for: tab)) {
            content()
                .navigationDestination(for: Route.self) { route in
                    RouteView(route: route, model: model, router: router)
                }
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
        case .search(let query):
            ProductListView(
                model: model,
                router: router,
                titleKey: "searchTitle",
                titleText: nil,
                base: ProductQuery(q: query),
                searchable: true
            )
        case .product(let slug):
            ProductView(model: model, router: router, slug: slug)
        case .store(let slug):
            StoreView(model: model, router: router, slug: slug)
        case .questions(let productId, _):
            QuestionsView(model: model, productId: productId)
        case .recentlyViewed:
            RecentlyViewedView(model: model, router: router)
        case .home:
            HomeView(model: model, router: router)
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
        .environment(\.layoutDirection, .rightToLeft)
    }
}
