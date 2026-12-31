package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.addresses
import eg.edmn.azmn.core.network.blocks
import eg.edmn.azmn.core.network.cancelDeletion
import eg.edmn.azmn.core.network.deleteAddress
import eg.edmn.azmn.core.network.deletionRequest
import eg.edmn.azmn.core.network.removeBlock
import eg.edmn.azmn.core.network.removeWishlistItem
import eg.edmn.azmn.core.network.requestDeletion
import eg.edmn.azmn.core.network.revokeOtherSessions
import eg.edmn.azmn.core.network.revokeSession
import eg.edmn.azmn.core.network.sessions
import eg.edmn.azmn.core.network.wishlist
import eg.edmn.azmn.core.network.api.apis.SafetyApi
import eg.edmn.azmn.core.network.api.models.Address
import eg.edmn.azmn.core.network.api.models.DeviceSession
import eg.edmn.azmn.core.network.api.models.GetAccountDeletionRequest200ResponseRequest
import eg.edmn.azmn.core.network.api.models.MyBlocksItemsInner
import eg.edmn.azmn.core.network.api.models.ProductCard
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch
import java.util.UUID

/** The saved products. A tap opens the product; the heart removes it and the server answers with the new list. */
@Composable
fun WishlistScreen(state: AppState, nav: AzmnNavigator, embedded: Boolean = false) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<ProductCard>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    // CART-WISHLIST-02: the row whose add is in flight, so one tap adds one product.
    var addingId by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            items = state.api.wishlist().items
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        // Inside the cart (CART-TOP-01) the cart page draws the title and the back button.
        if (!embedded) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                AzmnBackButton(onBack = { nav.pop() })
                ScreenTitle(stringResource(R.string.wishlist_title), help = stringResource(R.string.wishlist_title_help))
            }
        }
        val current = items
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            current.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.wishlist_empty),
                body = stringResource(R.string.wishlist_empty_hint),
            )
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                current.forEach { product ->
                    // One key per product: a retry after a lost response must not remove twice.
                    val removeIntent = remember(product.id) { MoneyIntent() }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(AzmnRadii.card))
                            .background(AzmnColors.surface)
                            .padding(AzmnSpacing.md),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        // CART-WISHLIST-02: the saved product shows what it is, like every other list.
                        RemoteImage(
                            url = product.imageUrl,
                            contentDescription = product.titleAr,
                            modifier = Modifier
                                .size(64.dp)
                                .clip(RoundedCornerShape(AzmnRadii.small))
                                .clickable { nav.push(Route.Product(product.slug)) },
                        )
                        Spacer(Modifier.width(AzmnSpacing.sm))
                        Column(Modifier.weight(1f)) {
                            Text(
                                product.titleAr,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.clickable { nav.push(Route.Product(product.slug)) },
                            )
                            Text(
                                AzmnMoney.egp(product.minPricePiastres),
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                            // CART-WISHLIST-02: one variant in stock goes straight to the cart; anything else opens
                            // the product page, the same rule the product card's add follows.
                            AzmnSecondaryButton(
                                label = stringResource(R.string.add_to_cart_from_wishlist),
                                enabled = addingId == null,
                                onClick = {
                                    when (val target = wishlistAddTarget(
                                        inStock = product.inStock,
                                        defaultVariantId = product.defaultVariantId,
                                        variantCount = product.variantCount,
                                    )) {
                                        is WishlistAdd.Add -> {
                                            addingId = product.id.toString()
                                            scope.launch {
                                                val added = state.cart.add(target.variantId)
                                                notice = if (added) R.string.wishlist_added_to_cart else errorText(state.cart.error ?: "network")
                                                addingId = null
                                            }
                                        }
                                        WishlistAdd.OpenProduct -> nav.push(Route.Product(product.slug))
                                    }
                                },
                            )
                        }
                        AzmnSecondaryButton(
                            label = stringResource(R.string.wishlist_remove),
                            onClick = {
                                scope.launch {
                                    try {
                                        items = state.api.removeWishlistItem(product.id, removeIntent.key).items
                                        removeIntent.onSuccess()
                                        notice = R.string.wishlist_removed
                                    } catch (refused: AuthFailure) {
                                        removeIntent.onFailure(refused.code)
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        removeIntent.onFailure("network")
                                        notice = R.string.error_network
                                    }
                                }
                            },
                        )
                    }
                }
            }
        }
    }
}

/** The address book: every saved address with its default flag, and a delete. Editing reuses the create form's body. */
@Composable
fun AddressBookScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<Address>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }

    suspend fun load() {
        failure = null
        try {
            items = state.api.addresses().items
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.addresses_title), help = stringResource(R.string.addresses_title_help))
        }
        val current = items
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                current.forEach { address ->
                    // One key per address: a retry after a lost response must not send the delete twice.
                    val deleteIntent = remember(address.id) { MoneyIntent() }
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                address.label ?: address.recipientName,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            if (address.isDefault) {
                                AzmnStatusChip(label = stringResource(R.string.default_address), tone = AzmnTone.Success)
                            }
                        }
                        Text(
                            listOfNotNull(
                                address.street,
                                address.building,
                                address.district,
                                address.city,
                            ).joinToString(", "),
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        Text(
                            address.phone,
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        AzmnSecondaryButton(
                            label = stringResource(R.string.delete),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                scope.launch {
                                    try {
                                        state.api.deleteAddress(address.id, deleteIntent.key)
                                        deleteIntent.onSuccess()
                                        items = state.api.addresses().items
                                    } catch (refused: AuthFailure) {
                                        deleteIntent.onFailure(refused.code)
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        deleteIntent.onFailure("network")
                                        notice = R.string.error_network
                                    }
                                }
                            },
                        )
                    }
                }
            }
        }
    }
}

/** The blocked stores and people, each one unblockable. The server's list is the only source. */
@Composable
fun BlocksScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<MyBlocksItemsInner>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }

    suspend fun load() {
        failure = null
        try {
            items = state.api.blocks().items
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.blocked_list_title), help = stringResource(R.string.blocked_list_title_help))
        }
        val current = items
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            current.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.blocked_list_empty),
                body = stringResource(R.string.blocked_list_empty_body),
            )
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                current.forEach { block ->
                    // One key per block: a retry after a lost response must not send the unblock twice.
                    val unblockIntent = remember(block.targetId) { MoneyIntent() }
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    block.name,
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                Text(
                                    stringResource(
                                        if (block.type == MyBlocksItemsInner.Type.SELLER) {
                                            R.string.blocked_kind_store
                                        } else {
                                            R.string.blocked_kind_user
                                        },
                                    ),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                            AzmnSecondaryButton(
                                label = stringResource(R.string.cancel),
                                onClick = {
                                    scope.launch {
                                        try {
                                            val target = if (block.type == MyBlocksItemsInner.Type.SELLER) {
                                                SafetyApi.TargetTypeRemoveBlock.SELLER
                                            } else {
                                                SafetyApi.TargetTypeRemoveBlock.USER
                                            }
                                            items = state.api.removeBlock(target, block.targetId, unblockIntent.key).items
                                            unblockIntent.onSuccess()
                                        } catch (refused: AuthFailure) {
                                            unblockIntent.onFailure(refused.code)
                                            notice = errorText(refused.code)
                                        } catch (_: Exception) {
                                            unblockIntent.onFailure("network")
                                            notice = R.string.error_network
                                        }
                                    }
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

/** The devices signed in to this account, with a sign-out for each and one for all the others. */
@Composable
fun SessionsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<DeviceSession>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    // One key for "sign out everywhere": a retry after a lost response must not send it twice.
    val signOutAllIntent = remember { MoneyIntent() }

    suspend fun load() {
        failure = null
        try {
            items = state.api.sessions().items
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.devices), help = stringResource(R.string.devices_help))
        }
        val current = items
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                current.forEach { session ->
                    // One key per device: a retry after a lost response must not sign it out twice.
                    val signOutIntent = remember(session.id) { MoneyIntent() }
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                session.device?.name ?: session.device?.platform ?: session.userAgent ?: session.id,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            if (session.current) {
                                AzmnStatusChip(label = stringResource(R.string.seller_active), tone = AzmnTone.Success)
                            }
                        }
                        Text(
                            AzmnDate.dateTime(session.lastSeenAt.toString()),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        if (!session.current) {
                            AzmnSecondaryButton(
                                label = stringResource(R.string.sign_out),
                                modifier = Modifier.fillMaxWidth(),
                                onClick = {
                                    scope.launch {
                                        try {
                                            state.api.revokeSession(session.id, signOutIntent.key)
                                            signOutIntent.onSuccess()
                                            items = state.api.sessions().items
                                        } catch (refused: AuthFailure) {
                                            signOutIntent.onFailure(refused.code)
                                            notice = errorText(refused.code)
                                        } catch (_: Exception) {
                                            signOutIntent.onFailure("network")
                                            notice = R.string.error_network
                                        }
                                    }
                                },
                            )
                        }
                    }
                }
                AzmnPrimaryButton(
                    label = stringResource(R.string.sign_out),
                    modifier = Modifier.fillMaxWidth(),
                    onClick = {
                        scope.launch {
                            try {
                                state.api.revokeOtherSessions(signOutAllIntent.key)
                                signOutAllIntent.onSuccess()
                                items = state.api.sessions().items
                            } catch (refused: AuthFailure) {
                                signOutAllIntent.onFailure(refused.code)
                                notice = errorText(refused.code)
                            } catch (_: Exception) {
                                signOutAllIntent.onFailure("network")
                                notice = R.string.error_network
                            }
                        }
                    },
                )
            }
        }
    }
}

/**
 * The deletion request: the state the server has, the blockers that stop it, and the two actions. Nothing is deleted
 * from the app - the request is recorded and a person finishes it.
 */
@Composable
fun AccountDeletionScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var request by remember { mutableStateOf<GetAccountDeletionRequest200ResponseRequest?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var reason by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    // One key per deletion intent, and one for cancelling it: a retry must not send either twice.
    val requestDeletionIntent = remember { MoneyIntent() }
    val cancelDeletionIntent = remember { MoneyIntent() }

    suspend fun load() {
        failure = null
        try {
            request = state.api.deletionRequest().request
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loaded = true
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.account_deletion), help = stringResource(R.string.account_deletion_help))
        }
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            !loaded -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                AzmnNotice(message = stringResource(R.string.account_deletion_body), tone = AzmnTone.Info)
                val current = request
                if (current == null) {
                    AzmnField(
                        value = reason,
                        onValueChange = { reason = it },
                        label = stringResource(R.string.account_deletion_reason_hint),
                    )
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    AzmnPrimaryButton(
                        label = stringResource(R.string.account_deletion_submit),
                        modifier = Modifier.fillMaxWidth(),
                        loading = busy,
                        enabled = !busy,
                        onClick = {
                            busy = true
                            notice = null
                            scope.launch {
                                try {
                                    state.api.requestDeletion(
                                        reason.trim().ifBlank { null },
                                        requestDeletionIntent.key,
                                    )
                                    requestDeletionIntent.onSuccess()
                                    notice = R.string.account_deletion_sent
                                    load()
                                } catch (refused: AuthFailure) {
                                    requestDeletionIntent.onFailure(refused.code)
                                    notice = errorText(refused.code)
                                } catch (_: Exception) {
                                    requestDeletionIntent.onFailure("network")
                                    notice = R.string.error_network
                                } finally {
                                    busy = false
                                }
                            }
                        },
                    )
                } else {
                    AzmnCard {
                        AzmnKeyValue(stringResource(R.string.account_deletion_pending), current.status.value)
                        current.createdAt?.let {
                            AzmnKeyValue(stringResource(R.string.account_deletion_requested_at), AzmnDate.date(it.toString()))
                        }
                        if (current.blockers.isNotEmpty()) {
                            AzmnSectionHeader(stringResource(R.string.account_deletion_blocked_title))
                            Text(
                                stringResource(R.string.account_deletion_blocked_body),
                                style = AzmnType.body.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                            current.blockers.forEach { blocker ->
                                Text(
                                    blocker.label,
                                    style = AzmnType.secondary.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                        }
                    }
                    AzmnSecondaryButton(
                        label = stringResource(R.string.account_deletion_cancel),
                        modifier = Modifier.fillMaxWidth(),
                        onClick = {
                            busy = true
                            scope.launch {
                                try {
                                    state.api.cancelDeletion(cancelDeletionIntent.key)
                                    cancelDeletionIntent.onSuccess()
                                    notice = R.string.account_deletion_cancelled
                                    load()
                                } catch (refused: AuthFailure) {
                                    cancelDeletionIntent.onFailure(refused.code)
                                    notice = errorText(refused.code)
                                } catch (_: Exception) {
                                    cancelDeletionIntent.onFailure("network")
                                    notice = R.string.error_network
                                } finally {
                                    busy = false
                                }
                            }
                        },
                    )
                }
            }
        }
    }
}
