package eg.edmn.azmn.customer

import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTestMoneyNotice
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.Address
import eg.edmn.azmn.core.network.api.models.Checkout
import eg.edmn.azmn.core.network.api.models.CheckoutPaymentMethodsInner
import eg.edmn.azmn.core.network.checkout
import eg.edmn.azmn.core.network.placeOrder
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Checkout: the address, the payment method, the totals, then one button that creates the order.
 *
 * The order carries the total the buyer saw (`expectedTotalPiastres`): if the server's price moved between the screen and
 * the tap, it refuses instead of charging a different number, and the screen shows the price-change notice.
 */
@Composable
fun CheckoutScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var checkout by remember { mutableStateOf<Checkout?>(null) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var addressId by remember { mutableStateOf<UUID?>(null) }
    var method by remember { mutableStateOf<CheckoutPaymentMethodsInner.Code?>(null) }
    var placedOrderId by remember { mutableStateOf<UUID?>(null) }
    // One key for this checkout, not one per tap: a retry after a lost response must not become a second order.
    val intent = remember { CheckoutIntent() }

    suspend fun load() {
        loading = true
        failure = null
        try {
            val result = state.api.checkout(addressId)
            checkout = result
            // A form that just created an address hands it over here, so the buyer sees the address they typed selected.
            addressId = CheckoutRules.addressToSelect(addressId, AddressHandoff.createdId, result.selectedAddressId)
            AddressHandoff.createdId = null
            method = CheckoutRules.methodToSelect(method, result.paymentMethods.map { it.code })
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loading = false
        }
    }

    LaunchedEffect(addressId) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.checkout_title))
        }
        val current = checkout
        when {
            loading && current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            failure != null && current == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            placedOrderId != null -> AzmnMessageState(
                title = stringResource(R.string.order_placed_title),
                body = stringResource(R.string.order_placed_body),
                actionLabel = stringResource(R.string.order_details),
                onAction = {
                    val id = placedOrderId
                    nav.pop()
                    if (id != null) nav.push(Route.Feature("orders", "detail", mapOf("orderId" to id.toString())))
                },
            )
            current == null -> AzmnMessageState(title = stringResource(R.string.state_error_title))
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md),
            ) {
                if (CheckoutRules.showsTestMoneyNotice(current.realMoneyEnabled)) {
                    item { AzmnTestMoneyNotice(stringResource(R.string.test_payment_notice)) }
                }
                item {
                    AzmnSectionHeader(title = stringResource(R.string.shipping_address))
                    if (current.addresses.isEmpty()) {
                        Text(
                            text = stringResource(R.string.checkout_location_missing),
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.error,
                        )
                    } else {
                        current.addresses.forEach { address ->
                            AddressRow(address, selected = address.id == addressId) { addressId = address.id }
                        }
                        AzmnSecondaryButton(
                            label = stringResource(R.string.add_address),
                            modifier = Modifier.padding(top = AzmnSpacing.xs),
                            onClick = { nav.push(Route.Feature("cart", "address")) },
                        )
                    }
                }
                item {
                    AzmnSectionHeader(title = stringResource(R.string.payment_method))
                    current.paymentMethods.forEach { option ->
                        MethodRow(option, selected = option.code == method) { method = option.code }
                    }
                }
                item {
                    AzmnCard {
                        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                            if (CheckoutRules.showsCodFee(method, current.codFeePiastres)) {
                                TotalRow(stringResource(R.string.cod_fee), current.codFeePiastres)
                            }
                            Text(
                                text = AzmnMoney.egp(
                                    CheckoutIntent.totalPiastres(
                                        current.cart.grandTotalPiastres,
                                        current.codFeePiastres,
                                        method,
                                    ),
                                ),
                                style = AzmnType.priceLarge.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                            Text(
                                text = stringResource(R.string.payment_window, current.paymentWindowHours),
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                        }
                    }
                }
                item {
                    val chosenAddress = addressId
                    val chosenMethod = method
                    AzmnPrimaryButton(
                        label = stringResource(R.string.place_order),
                        enabled = CheckoutRules.canPlaceOrder(chosenAddress, chosenMethod),
                    ) {
                        if (chosenAddress == null || chosenMethod == null) return@AzmnPrimaryButton
                        scope.launch {
                            try {
                                val placed = state.api.placeOrder(
                                    intent.request(
                                        addressId = chosenAddress,
                                        method = chosenMethod,
                                        totalPiastres = CheckoutIntent.totalPiastres(
                                            current.cart.grandTotalPiastres,
                                            current.codFeePiastres,
                                            chosenMethod,
                                        ),
                                        pricingVersionId = current.cart.pricingVersionId,
                                        couponCode = current.cart.coupon?.code,
                                    ),
                                )
                                state.cart.refresh()
                                placedOrderId = placed.orderId
                            } catch (refused: AuthFailure) {
                                intent.onFailure(refused.code)
                                failure = refused.code ?: "network"
                            } catch (_: Exception) {
                                // A network failure keeps the key: the retry replays the same attempt.
                                failure = "network"
                            }
                        }
                    }
                }
                if (failure != null) {
                    item {
                        Text(
                            text = stringResource(errorText(failure)),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.error,
                        )
                    }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

@Composable
private fun AddressRow(address: Address, selected: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = AzmnSpacing.xxs)
            .clip(RoundedCornerShape(AzmnRadii.small))
            .background(if (selected) AzmnColors.primaryLight else AzmnColors.surface)
            .clickable(onClick = onClick)
            .padding(AzmnSpacing.sm),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(address.recipientName, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            Text(
                text = listOfNotNull(address.label, address.city, address.street).joinToString(" - "),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
            Text(address.phone, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
        }
        if (selected) {
            Box(Modifier.width(4.dp).height(24.dp).background(AzmnColors.primary))
        }
    }
}

@Composable
private fun MethodRow(option: CheckoutPaymentMethodsInner, selected: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = AzmnSpacing.xxs)
            .clip(RoundedCornerShape(AzmnRadii.small))
            .background(if (selected) AzmnColors.primaryLight else AzmnColors.surface)
            .clickable(onClick = onClick)
            .padding(AzmnSpacing.sm),
    ) {
        Column(Modifier.weight(1f)) {
            Text(option.nameAr, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            option.instructionsAr?.takeIf { it.isNotBlank() }?.let {
                Text(it, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
        }
    }
}
