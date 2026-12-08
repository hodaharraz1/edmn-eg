package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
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
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCheckboxRow
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.DealOfferInput
import eg.edmn.azmn.core.network.api.models.ListGovernorates200ResponseItemsInner
import eg.edmn.azmn.core.network.getDeal
import eg.edmn.azmn.core.network.governorates
import eg.edmn.azmn.core.network.submitDealOffer
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * The seller's offer: price, shipping fee, delivery time, defects and the return policy, and on the first offer the name,
 * the pickup address and the payout account EDMN verifies before it pays anything.
 *
 * The fields, their order and their defaults are the Flutter form's, so both apps ask a seller for the same thing and
 * send the same body. Nothing is computed here: the server decides what the offer means and what the buyer sees.
 */
@Composable
fun DealOfferScreen(state: AppState, nav: AzmnNavigator, dealId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(dealId) { runCatching { UUID.fromString(dealId) }.getOrNull() }
    var loading by remember { mutableStateOf(true) }
    // The first offer also carries who the seller is and where the goods ship from; later offers only re-price.
    var first by remember { mutableStateOf(false) }
    var provinces by remember { mutableStateOf<List<ListGovernorates200ResponseItemsInner>>(emptyList()) }
    var governorateId by remember { mutableStateOf<Int?>(null) }
    var fullName by remember { mutableStateOf("") }
    var city by remember { mutableStateOf("") }
    var street by remember { mutableStateOf("") }
    var building by remember { mutableStateOf("") }
    var holderName by remember { mutableStateOf("") }
    var instapay by remember { mutableStateOf("") }
    var unitPrice by remember { mutableStateOf("") }
    var shippingFee by remember { mutableStateOf("0") }
    var deliveryMethod by remember { mutableStateOf("") }
    var minDays by remember { mutableStateOf("1") }
    var maxDays by remember { mutableStateOf("3") }
    var defects by remember { mutableStateOf("") }
    var acceptsReturns by remember { mutableStateOf(false) }
    var returnDays by remember { mutableStateOf("") }
    var saving by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    // One key for this offer: a retry after a lost response must not send the same terms twice.
    val intent = remember { MoneyIntent() }

    LaunchedEffect(id) {
        loading = true
        if (id == null) {
            failure = "not_found"
            loading = false
            return@LaunchedEffect
        }
        try {
            first = state.api.getDeal(id).status == "SELLER_JOINED"
            if (first) provinces = state.api.governorates(state.installationId()).items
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

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.make_offer))
        }
        if (loading) {
            AzmnLoading()
            return@Column
        }
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            if (first) {
                item { AzmnField(value = fullName, onValueChange = { fullName = it }, label = stringResource(R.string.full_name_hint)) }
                item {
                    AzmnSectionHeader(title = stringResource(R.string.governorate))
                    if (provinces.isEmpty()) {
                        AzmnLoading()
                    } else {
                        provinces.forEach { province ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = AzmnSpacing.xxs)
                                    .clip(RoundedCornerShape(AzmnRadii.small))
                                    .background(if (province.id == governorateId) AzmnColors.primaryLight else AzmnColors.surface)
                                    .clickable { governorateId = province.id }
                                    .padding(AzmnSpacing.sm),
                            ) {
                                Text(province.nameAr, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                            }
                        }
                    }
                }
                item { AzmnField(value = city, onValueChange = { city = it }, label = stringResource(R.string.city_hint)) }
                item { AzmnField(value = street, onValueChange = { street = it }, label = stringResource(R.string.street_hint)) }
                item { AzmnField(value = building, onValueChange = { building = it }, label = stringResource(R.string.building_hint)) }
                item { AzmnField(value = holderName, onValueChange = { holderName = it }, label = stringResource(R.string.holder_name)) }
                item { AzmnField(value = instapay, onValueChange = { instapay = it }, label = stringResource(R.string.dest_instapay_address)) }
            }
            item {
                AzmnField(
                    value = unitPrice,
                    onValueChange = { unitPrice = it },
                    label = stringResource(R.string.deal_unit_price_hint),
                    keyboardType = KeyboardType.Decimal,
                )
            }
            item {
                AzmnField(
                    value = shippingFee,
                    onValueChange = { shippingFee = it },
                    label = stringResource(R.string.shipping_fee),
                    keyboardType = KeyboardType.Decimal,
                )
            }
            item { AzmnField(value = deliveryMethod, onValueChange = { deliveryMethod = it }, label = stringResource(R.string.deal_delivery_hint)) }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    AzmnField(
                        value = minDays,
                        onValueChange = { minDays = it },
                        label = stringResource(R.string.eta_min),
                        modifier = Modifier.weight(1f),
                        keyboardType = KeyboardType.Number,
                    )
                    AzmnField(
                        value = maxDays,
                        onValueChange = { maxDays = it },
                        label = stringResource(R.string.eta_max),
                        modifier = Modifier.weight(1f),
                        keyboardType = KeyboardType.Number,
                    )
                }
            }
            item { AzmnField(value = defects, onValueChange = { defects = it }, label = stringResource(R.string.defects), singleLine = false) }
            item {
                AzmnCheckboxRow(
                    checked = acceptsReturns,
                    onCheckedChange = { acceptsReturns = it },
                    label = stringResource(R.string.accepts_returns),
                )
            }
            if (acceptsReturns) {
                item {
                    AzmnField(
                        value = returnDays,
                        onValueChange = { returnDays = it },
                        label = stringResource(R.string.return_days_hint),
                        keyboardType = KeyboardType.Number,
                    )
                }
            }
            item {
                Text(
                    text = stringResource(R.string.deal_terms_accept),
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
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
            item {
                AzmnPrimaryButton(label = stringResource(R.string.send_offer), loading = saving) {
                    if (saving) return@AzmnPrimaryButton
                    val chosen = id ?: return@AzmnPrimaryButton
                    scope.launch {
                        saving = true
                        failure = null
                        try {
                            state.api.submitDealOffer(
                                chosen,
                                DealOfferInput(
                                    fullName = if (first) fullName.trim() else null,
                                    governorateId = if (first) governorateId ?: 1 else null,
                                    city = if (first) city.trim() else null,
                                    street = if (first) street.trim() else null,
                                    building = if (first) building.trim() else null,
                                    payoutHolderName = if (first) holderName.trim() else null,
                                    payoutInstapayAddress = if (first) instapay.trim() else null,
                                    unitPrice = unitPrice.trim().ifBlank { null },
                                    shippingFee = shippingFee.trim().ifBlank { "0" },
                                    deliveryMethod = deliveryMethod.trim(),
                                    deliveryMinDays = minDays.trim().toIntOrNull() ?: 1,
                                    deliveryMaxDays = maxDays.trim().toIntOrNull() ?: 3,
                                    defects = defects.trim(),
                                    returnWindowDays = if (acceptsReturns) returnDays.trim().toIntOrNull() ?: 7 else null,
                                ),
                                intent.key,
                            )
                            intent.onSuccess()
                            nav.pop()
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (refused: AuthFailure) {
                            intent.onFailure(refused.code)
                            failure = refused.code ?: "network"
                        } catch (_: Exception) {
                            intent.onFailure("network")
                            failure = "network"
                        } finally {
                            saving = false
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(AzmnSpacing.xl)) }
        }
    }
}
