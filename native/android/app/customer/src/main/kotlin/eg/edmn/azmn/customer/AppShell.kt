package eg.edmn.azmn.customer

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.material3.AlertDialog
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnFloatingTabBar
import eg.edmn.azmn.core.design.AzmnFloatingTabItem
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnNavBarScroll
import eg.edmn.azmn.core.design.AzmnSnackbar
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.LocalSnackbarHostState
import eg.edmn.azmn.core.network.ProductQuery
import eg.edmn.azmn.core.network.api.models.Category
import eg.edmn.azmn.core.network.categories

private data class TabSpec(val tab: Tab, val glyph: Int, val activeGlyph: Int, val label: Int)

private val tabs = listOf(
    TabSpec(Tab.Home, AzmnIcons.HomeOutlined, AzmnIcons.HomeRounded, R.string.home),
    TabSpec(Tab.Categories, AzmnIcons.GridViewOutlined, AzmnIcons.GridViewRounded, R.string.categories),
    TabSpec(Tab.Wallet, AzmnIcons.WalletOutlined, AzmnIcons.WalletRounded, R.string.wallet),
    TabSpec(Tab.Cart, AzmnIcons.CartOutlined, AzmnIcons.CartRounded, R.string.cart_title),
    TabSpec(Tab.Orders, AzmnIcons.BagOutlined, AzmnIcons.BagRounded, R.string.my_orders),
)

/** Wallet, cart and orders need an account, so a signed-out user is sent to sign-in first (the Flutter redirect). */
private fun Tab.needsAccount(): Boolean = this == Tab.Wallet || this == Tab.Cart || this == Tab.Orders

/**
 * The signed-in and signed-out shell are the same: five tabs, each with its own back stack. Browsing never asks for an
 * account; only the three account tabs do. The sign-in screens sit above the tabs and close themselves on success.
 */
@Composable
fun AppShell(state: AppState, startAtLogin: Boolean = false) {
    val nav = remember { AzmnNavigator() }
    // One host for the whole shell, in the Scaffold's own snackbar slot: Flutter's ScaffoldMessenger draws it in the
    // same place, above the bottom bar.
    val snackbarHostState = remember { SnackbarHostState() }

    // The onboarding's sign-in link hands over here: the app has no route of its own above the shell.
    LaunchedEffect(Unit) { if (startAtLogin) nav.push(Route.Login) }

    // Signing in (or registering) completes on whichever screen asked for it: close the overlay.
    LaunchedEffect(state.session) {
        if (state.session != null) nav.closeOverlay()
    }
    BackHandler(enabled = nav.depth() > 0 || nav.tab != Tab.Home) { nav.pop() }

    // The cart badge is on the tab bar, so the cart is loaded once the app knows who is signed in; a sign-out empties it
    // in AppState.signOut and this effect does not refetch while there is no session.
    LaunchedEffect(state.session?.userId) {
        if (state.session != null) state.cart.refresh()
    }

    // A tapped notification or an app link arrives here as a route request (see ShellHooks) and is opened once.
    LaunchedEffect(ShellHooks.pending) {
        val route = ShellHooks.consume() ?: return@LaunchedEffect
        when (route) {
            Route.Home -> nav.openHome()
            Route.Wallet -> nav.openWallet()
            else -> nav.push(route)
        }
    }

    // LINK-CATEGORY-01: a `/category/{slug}` link carries a slug, and the id behind it is the server's, so the route is
    // built from the catalog's answer. A slug the server does not know opens nothing.
    LaunchedEffect(ShellHooks.pendingCategory) {
        val slug = ShellHooks.consumeCategory() ?: return@LaunchedEffect
        // The tree is searched at every level, so a subcategory link opens too (`children` is required in the spec).
        fun find(list: List<Category>): Category? {
            for (item in list) {
                if (item.slug == slug) return item
                find(item.children)?.let { return it }
            }
            return null
        }
        val categories = runCatching { state.api.categories(state.installationId()).items }.getOrNull()
            ?: return@LaunchedEffect
        val category = find(categories) ?: return@LaunchedEffect
        nav.push(Route.Category(category.id.toString(), category.slug, category.nameAr))
    }

    // The floating bar's hide-on-scroll state. Compose's answer to Flutter's `NotificationListener<ScrollNotification>`
    // above the tab body (floating_nav.dart:166-240) is one nested-scroll connection here: every scrollable below it
    // reports what it consumed, so the five tabs and every pushed screen are covered and no screen knows the bar exists.
    val barScroll = remember { AzmnNavBarScroll() }
    var barHidden by remember { mutableStateOf(false) }
    val barConnection = remember {
        object : NestedScrollConnection {
            override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                // Flutter's scrollDelta is positive when the page moves down; the delta a Compose scrollable consumes is
                // negative then, so the sign is flipped here. A horizontal rail consumes x only, which is this same
                // vertical-only filter.
                val delta = -consumed.y
                if (delta != 0f) barScroll.scroll(delta)
                // Flutter also shows the bar when the scroll ends at the very top. There is no scroll-end callback at
                // this level, so the top edge is read from a downward drag the scrollable could not take: a downward
                // delta it left unconsumed means it is already at its top.
                if (available.y > 0f && consumed.y < available.y) barScroll.topReached()
                if (barScroll.hidden != barHidden) barHidden = barScroll.hidden
                return Offset.Zero
            }
        }
    }

    // SAFE-DEALS: «+» opens the three ways to start a protected deal. It is not a tab: it never becomes the selected pill.
    var createOpen by remember { mutableStateOf(false) }

    // A tab change always brings the bar back, as `didUpdateWidget` does in Flutter.
    LaunchedEffect(nav.tab) {
        barScroll.tabChanged()
        barHidden = barScroll.hidden
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbarHostState) { data -> AzmnSnackbar(data) } },
        bottomBar = {
            if (!nav.inOverlay()) {
                // The floating pill stands in for the docked bar (EdmnMotionNavigation in Flutter). It sits in the
                // Scaffold's bottom slot, so a screen keeps its own bottom padding and nothing is hidden under it.
                AzmnFloatingTabBar(
                    items = tabs.map { spec ->
                        AzmnFloatingTabItem(
                            glyph = spec.glyph,
                            activeGlyph = spec.activeGlyph,
                            label = stringResource(spec.label),
                            badge = if (spec.tab == Tab.Cart) state.cart.cart?.itemCount ?: 0 else 0,
                        )
                    } + listOf(
                        // SAFE-DEALS: the «+» entry, drawn after the five tabs and handled below before any tab switch.
                        AzmnFloatingTabItem(
                            glyph = AzmnIcons.AddRounded,
                            activeGlyph = AzmnIcons.AddRounded,
                            label = stringResource(R.string.create_entry),
                            badge = 0,
                        ),
                    ),
                    selectedIndex = tabs.indexOfFirst { it.tab == nav.tab },
                    hidden = barHidden,
                    onSelect = { index ->
                        if (index == tabs.size) {
                            // The «+» entry: a chooser, not a tab.
                            createOpen = true
                        } else {
                            tabs.getOrNull(index)?.let { spec ->
                                if (spec.tab.needsAccount() && state.session == null) {
                                    nav.push(Route.Login)
                                } else {
                                    nav.select(spec.tab)
                                }
                            }
                        }
                    },
                )
            }
        },
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding).imePadding().nestedScroll(barConnection)) {
            CompositionLocalProvider(LocalSnackbarHostState provides snackbarHostState) {
                val route = nav.current()
                if (route != null) Screen(route, state, nav) else TabRoot(nav.tab, state, nav)
            }
        }
    }

    if (createOpen) {
        // SAFE-DEALS: the three ways to start a protected deal. Each closes the chooser, then opens its own screen.
        AlertDialog(
            onDismissRequest = { createOpen = false },
            title = { Text(stringResource(R.string.add_deal_title)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    TextButton(
                        onClick = {
                            createOpen = false
                            nav.push(Route.Feature("deals", "new"))
                        },
                    ) { Text(stringResource(R.string.add_deal_new_product)) }
                    TextButton(
                        onClick = {
                            createOpen = false
                            nav.push(Route.Feature("deals", "new-service", mapOf("type" to "SERVICE")))
                        },
                    ) { Text(stringResource(R.string.add_deal_service)) }
                    TextButton(
                        onClick = {
                            createOpen = false
                            nav.push(Route.Feature("deals", "join"))
                        },
                    ) { Text(stringResource(R.string.add_deal_join)) }
                }
            },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { createOpen = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
private fun TabRoot(tab: Tab, state: AppState, nav: AzmnNavigator) {
    when (tab) {
        Tab.Home -> HomeScreen(state, nav)
        Tab.Categories -> CategoriesScreen(state, nav)
        Tab.Wallet -> FeatureHost("wallet", "root", state, nav)
        Tab.Cart -> FeatureHost("cart", "root", state, nav)
        Tab.Orders -> FeatureHost("orders", "root", state, nav)
    }
}

@Composable
private fun FeatureHost(id: String, screen: String, state: AppState, nav: AzmnNavigator) {
    FeatureRegistry.find(id)?.Screen(Route.Feature(id, screen), FeatureEnv(nav, state))
}

@Composable
private fun Screen(route: Route, state: AppState, nav: AzmnNavigator) {
    when (route) {
        Route.Login -> LoginScreen(
            state,
            onRegister = { nav.push(Route.Register) },
            onForgot = { nav.push(Route.ForgotPassword) },
            onGuest = { nav.pop() },
        )
        Route.Register -> RegisterScreen(
            state,
            onDone = { nav.closeOverlay() },
            onBack = { nav.pop() },
            // The terms the register screen says you accept, on the account feature's own legal screen.
            onLegal = { nav.push(Route.Feature("account", "legal", mapOf("slug" to "terms"))) },
        )
        Route.ForgotPassword -> ForgotPasswordScreen(state, onBack = { nav.pop() }, onHaveLink = { nav.push(Route.ResetPassword(null)) })
        is Route.ResetPassword -> ResetPasswordScreen(state, token = route.token, onBack = { nav.pop() }, onDone = { nav.closeOverlay() })
        is Route.Verify -> VerifyScreen(state, route.channel, onBack = { nav.pop() }, onVerified = { nav.pop() })
        Route.Home -> HomeScreen(state, nav)
        Route.Wallet -> FeatureHost("wallet", "root", state, nav)
        Route.Categories -> CategoriesScreen(state, nav)
        is Route.Category -> CategoryScreen(state, nav, route)
        is Route.Search -> ProductListScreen(
            state, nav,
            title = stringResource(R.string.search_title),
            base = ProductQuery(q = route.query, sort = route.sort),
            searchable = true,
        )
        is Route.Product -> ProductScreen(state, nav, route.slug)
        is Route.ProductQA -> ProductScreen(state, nav, route.slug, focusQA = true)
        is Route.Store -> StoreScreen(state, nav, route.slug)
        is Route.Questions -> QuestionsScreen(state, nav, route)
        Route.RecentlyViewed -> RecentlyViewedScreen(state, nav)
        Route.Account -> MeScreen(state, nav)
        is Route.Feature -> FeatureHost(route.feature, route.screen, state, nav)
    }
}

@Suppress("unused")
private val noPadding = PaddingValues()
