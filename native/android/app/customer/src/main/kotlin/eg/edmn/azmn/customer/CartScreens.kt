package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import eg.edmn.azmn.core.design.AzmnBackButton
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnIconGlyph
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnQuantityStepper
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.Cart
import eg.edmn.azmn.core.network.api.models.CartGroupsInner
import eg.edmn.azmn.core.network.api.models.CartGroupsInnerLinesInner
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * The cart tab. One card per store, exactly as the server groups it, with that store's own shipping and total; then the
 * coupon box and the cart total. Every change is a round trip, so the numbers here are the numbers checkout will charge.
 */
@Composable
fun CartScreen(state: AppState, nav: AzmnNavigator) {
    // CART-TOP-01: the cart and the wishlist share one page, switched by the two tabs under the title.
    var showWishlist by rememberSaveable { mutableStateOf(false) }
    val cartCount = state.cart.cart?.itemCount ?: 0
    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.cart_title), help = stringResource(R.string.cart_title_help))
        }
        Row(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs)
                .clip(RoundedCornerShape(AzmnRadii.card))
                .background(AzmnColors.primaryLight)
                .padding(4.dp),
        ) {
            CartSegment(
                glyph = AzmnIcons.CartRounded,
                label = if (cartCount > 0) "${stringResource(R.string.cart_title)} ($cartCount)" else stringResource(R.string.cart_title),
                selected = !showWishlist,
                modifier = Modifier.weight(1f),
            ) { showWishlist = false }
            CartSegment(
                glyph = AzmnIcons.FavoriteRounded,
                label = stringResource(R.string.wishlist_title),
                selected = showWishlist,
                modifier = Modifier.weight(1f),
            ) { showWishlist = true }
        }
        if (showWishlist) WishlistScreen(state, nav, embedded = true) else CartContent(state, nav)
    }
}

@Composable
private fun CartSegment(glyph: Int, label: String, selected: Boolean, modifier: Modifier, onTap: () -> Unit) {
    Row(
        modifier
            .height(44.dp)
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(if (selected) AzmnColors.surface else AzmnColors.primaryLight)
            .clickable(onClick = onTap)
            .semantics { this.selected = selected },
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val tint = if (selected) AzmnColors.primary else AzmnColors.textSecondary
        AzmnIconGlyph(glyph, 20.dp, tint)
        Spacer(Modifier.width(AzmnSpacing.xxs))
        Text(label, style = AzmnType.bodyStrong.toTextStyle(), color = tint)
    }
}

@Composable
private fun CartContent(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var coupon by remember { mutableStateOf("") }
    var clearing by remember { mutableStateOf(false) }
    var confirmingClear by remember { mutableStateOf(false) }
    // CART-WISHLIST-02: the line being moved to the wishlist, and what the move said when it finished.
    var movingId by remember { mutableStateOf<UUID?>(null) }
    var moveNotice by remember { mutableStateOf<Int?>(null) }

    LaunchedEffect(state.session?.userId) {
        if (state.session != null) state.cart.refresh()
    }

    val cart = state.cart.cart
    Column(Modifier.fillMaxSize()) {
        when {
            state.cart.loading && cart == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            state.cart.error != null && cart == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(state.cart.error)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { state.cart.refresh() } },
            )
            cart == null || cart.groups.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.cart_empty_title),
                body = stringResource(R.string.cart_empty_body),
                actionLabel = stringResource(R.string.browse_products),
                onAction = { nav.push(Route.Categories) },
            )
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md),
            ) {
                moveNotice?.let { notice ->
                    item { AzmnNotice(message = stringResource(notice), tone = AzmnTone.Info) }
                }
                item {
                    // The Flutter cart's first child: one button above the lines, destructive, and it asks first.
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                        TextButton(onClick = { confirmingClear = true }, enabled = !clearing) {
                            Icon(
                                imageVector = Icons.Filled.Delete,
                                contentDescription = null,
                                tint = AzmnColors.error,
                                modifier = Modifier.size(18.dp),
                            )
                            Spacer(Modifier.width(AzmnSpacing.xxs))
                            Text(
                                text = stringResource(R.string.clear_cart),
                                style = AzmnType.secondary.toTextStyle().copy(fontWeight = FontWeight.Bold),
                                color = AzmnColors.error,
                            )
                        }
                    }
                }
                if (cart.hasIssues) {
                    item {
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                Text(
                                    text = stringResource(R.string.price_changed_review),
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.warning,
                                )
                                AzmnPrimaryButton(label = stringResource(R.string.acknowledge_prices)) {
                                    scope.launch { state.cart.acknowledgePrices() }
                                }
                            }
                        }
                    }
                }
                items(cart.groups, key = { it.store.slug }) { group ->
                    StoreGroupCard(
                        group = group,
                        onQuantity = { variantId, quantity ->
                            scope.launch { state.cart.setQuantity(variantId, quantity) }
                        },
                        onMoveToWishlist = { line ->
                            if (movingId == null) {
                                movingId = line.variantId
                                moveNotice = null
                                scope.launch {
                                    // Save first, remove second (the rule lives in `moveToWishlist`, where a test drives
                                    // the order): a refused save leaves the product in the cart.
                                    val outcome = moveToWishlist(
                                        productId = line.productId,
                                        variantId = line.variantId,
                                        save = { state.wishlist.add(it) },
                                        removeFromCart = { state.cart.remove(it) },
                                    )
                                    moveNotice = if (outcome == MoveToWishlist.Moved) {
                                        R.string.moved_to_wishlist
                                    } else {
                                        R.string.move_to_wishlist_failed
                                    }
                                    movingId = null
                                }
                            }
                        },
                        moving = movingId != null,
                    )
                }
                item {
                    CouponBox(
                        cart = cart,
                        code = coupon,
                        onChange = { coupon = it },
                        onApply = { scope.launch { state.cart.applyCoupon(coupon) } },
                        onRemove = { scope.launch { state.cart.removeCoupon() } },
                    )
                }
                item { CartTotals(cart) }
                item {
                    AzmnPrimaryButton(
                        label = stringResource(R.string.checkout_cta),
                        // Not canCheckout: this cart is fetched without a place, so its shipping is never priced and
                        // canCheckout stays false. The place is picked on the checkout screen this opens, which places
                        // nothing until the server allows it (as the reference app: cart_screen.dart:65).
                        enabled = cart.groups.isNotEmpty() && !cart.hasIssues,
                    ) { nav.push(Route.Feature("cart", "checkout")) }
                }
                if (state.cart.error != null) {
                    item {
                        Text(
                            text = stringResource(errorText(state.cart.error)),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.error,
                        )
                    }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
        if (confirmingClear) {
            AlertDialog(
                onDismissRequest = { confirmingClear = false },
                title = { Text(stringResource(R.string.clear_cart)) },
                text = { Text(stringResource(R.string.clear_cart_confirm)) },
                confirmButton = {
                    TextButton(onClick = {
                        confirmingClear = false
                        clearing = true
                        scope.launch {
                            state.cart.clear()
                            clearing = false
                        }
                    }) { Text(stringResource(R.string.clear_cart), color = AzmnColors.error) }
                },
                dismissButton = {
                    TextButton(onClick = { confirmingClear = false }) { Text(stringResource(R.string.cancel)) }
                },
            )
        }
    }
}

@Composable
private fun StoreGroupCard(
    group: CartGroupsInner,
    onQuantity: (UUID, Int) -> Unit,
    onMoveToWishlist: (CartGroupsInnerLinesInner) -> Unit,
    moving: Boolean,
) {
    AzmnCard {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            Text(group.store.name, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            group.lines.forEach { line -> CartLine(line, onQuantity, onMoveToWishlist, moving) }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(
                    text = if (group.freeShippingApplied) {
                        stringResource(R.string.free_shipping)
                    } else {
                        stringResource(R.string.shipping_fee) + " " + AzmnMoney.egp(group.shippingFeePiastres)
                    },
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
                Text(AzmnMoney.egp(group.totalPiastres), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            }
        }
    }
}

@Composable
private fun CartLine(
    line: CartGroupsInnerLinesInner,
    onQuantity: (UUID, Int) -> Unit,
    onMoveToWishlist: (CartGroupsInnerLinesInner) -> Unit,
    moving: Boolean,
) {
    var confirmingRemove by remember(line.variantId) { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        RemoteImage(
            url = line.imageUrl,
            contentDescription = line.title,
            modifier = Modifier.size(56.dp).clip(RoundedCornerShape(AzmnRadii.small)),
        )
        Spacer(Modifier.width(AzmnSpacing.sm))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            Text(line.title, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary, maxLines = 2)
            if (line.variantLabel.isNotBlank()) {
                Text(line.variantLabel, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
            Text(AzmnMoney.egp(line.lineTotalPiastres), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            line.issues.firstOrNull()?.let { issue ->
                Text(
                    text = stringResource(issueText(issue.value)),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.error,
                )
            }
            // CART-WISHLIST-02: the line leaves the cart only after the wishlist took it.
            Text(
                text = stringResource(R.string.move_to_wishlist),
                style = AzmnType.caption.toTextStyle().copy(fontWeight = FontWeight.Bold),
                color = AzmnColors.primary,
                modifier = Modifier
                    .clickable(enabled = !moving) { onMoveToWishlist(line) }
                    .padding(vertical = AzmnSpacing.xxs),
            )
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            AzmnQuantityStepper(value = line.quantity) { next -> onQuantity(line.variantId, next) }
            // The stepper stops at 1, so a line leaves the cart only through this button, after a confirmation, as in
            // Flutter (`remove-<variantId>` sends quantity 0).
            IconButton(onClick = { confirmingRemove = true }) {
                Icon(
                    imageVector = Icons.Filled.Delete,
                    contentDescription = stringResource(R.string.remove),
                    tint = AzmnColors.textPrimary,
                )
            }
        }
    }
    if (confirmingRemove) {
        AlertDialog(
            onDismissRequest = { confirmingRemove = false },
            title = { Text(stringResource(R.string.remove)) },
            text = { Text(stringResource(R.string.remove_from_cart_confirm)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmingRemove = false
                    onQuantity(line.variantId, 0)
                }) { Text(stringResource(R.string.remove), color = AzmnColors.error) }
            },
            dismissButton = {
                TextButton(onClick = { confirmingRemove = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
private fun CouponBox(cart: Cart, code: String, onChange: (String) -> Unit, onApply: () -> Unit, onRemove: () -> Unit) {
    val applied = cart.coupon?.code
    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
        AzmnField(
            value = code,
            onValueChange = onChange,
            label = stringResource(R.string.coupon_hint),
            supporting = applied?.let { stringResource(R.string.coupon_applied, it) },
        )
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            AzmnSecondaryButton(label = stringResource(R.string.apply_coupon), modifier = Modifier.weight(1f), onClick = onApply)
            if (applied != null) {
                AzmnSecondaryButton(label = stringResource(R.string.remove_coupon), modifier = Modifier.weight(1f), onClick = onRemove)
            }
        }
    }
}

@Composable
private fun CartTotals(cart: Cart) {
    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
        AzmnSectionHeader(title = stringResource(R.string.shipping_from_stores))
        TotalRow(stringResource(R.string.subtotal), cart.merchandiseTotalPiastres)
        TotalRow(stringResource(R.string.shipping_fee), cart.shippingTotalPiastres)
        if (cart.discountTotalPiastres > 0) TotalRow(stringResource(R.string.coupon_code), -cart.discountTotalPiastres)
        TotalRow(stringResource(R.string.total), cart.grandTotalPiastres, strong = true)
    }
}

@Composable
internal fun TotalRow(label: String, piastres: Int, strong: Boolean = false) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(
            text = label,
            style = if (strong) AzmnType.bodyStrong.toTextStyle() else AzmnType.secondary.toTextStyle(),
            color = AzmnColors.textPrimary,
        )
        Text(
            text = AzmnMoney.egp(piastres),
            style = if (strong) AzmnType.price.toTextStyle() else AzmnType.secondary.toTextStyle(),
            color = AzmnColors.textPrimary,
        )
    }
}

/** A cart line issue is a code from the server; each one has its own sentence. */
internal fun issueText(name: String): Int = when (name) {
    "INSUFFICIENT_STOCK" -> R.string.issue_insufficient_stock
    "PRICE_CHANGED" -> R.string.issue_price_changed
    "SELLER_UNAVAILABLE" -> R.string.issue_seller_unavailable
    else -> R.string.error_unknown
}
