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
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.text.input.KeyboardType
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.AzmnAmountSummary
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnIconGlyph
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStepper
import eg.edmn.azmn.core.design.AzmnTestMoneyNotice
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.Address
import eg.edmn.azmn.core.network.api.models.Checkout
import eg.edmn.azmn.core.network.api.models.CheckoutPaymentMethodsInner
import eg.edmn.azmn.core.network.api.models.CreateAddressRequest
import eg.edmn.azmn.core.network.checkout
import eg.edmn.azmn.core.network.createAddress
import eg.edmn.azmn.core.network.placeOrder
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Checkout in Flutter's three steps (`checkout_screen.dart:29-451`): where it goes, how it is paid, then one screen that
 * confirms both and places the order. One button sits under the steps: it moves to the next step, and on the last step it
 * places the order.
 *
 * The order carries the total the buyer saw (`expectedTotalPiastres`): if the server's price moved between the screen and
 * the tap, it refuses instead of charging a different number, and the screen shows the price-change notice.
 *
 * A buyer with no saved address types the delivery details at the last step, and those details become the order's address
 * (`_ensureAddress`, `checkout_screen.dart:395-424`). If that address cannot be created, the order is not placed and the
 * screen says so: a half-placed order is worse than a clear failure.
 */
@Composable
fun CheckoutScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var checkout by remember { mutableStateOf<Checkout?>(null) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var addressId by remember { mutableStateOf<UUID?>(null) }
    var method by remember { mutableStateOf<CheckoutPaymentMethodsInner.Code?>(null) }
    var placedOrderId by remember { mutableStateOf<UUID?>(null) }
    var step by remember { mutableStateOf(0) }
    var placing by remember { mutableStateOf(false) }
    var placeError by remember { mutableStateOf<String?>(null) }
    // One key for this checkout, not one per tap: a retry after a lost response must not become a second order.
    val intent = remember { CheckoutIntent() }
    // One key for the address this checkout creates, for the same reason.
    val addressIntent = remember { CheckoutIntent() }

    // The recipient details Flutter collects at the last step (`checkout_screen.dart:308-390`).
    var recipient by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var street by remember { mutableStateOf("") }
    var city by remember { mutableStateOf("") }
    var building by remember { mutableStateOf("") }
    var floor by remember { mutableStateOf("") }
    var apartment by remember { mutableStateOf("") }
    var landmark by remember { mutableStateOf("") }
    var moreOpen by remember { mutableStateOf(false) }
    var formErrors by remember { mutableStateOf(emptySet<String>()) }
    var prefilled by remember { mutableStateOf(false) }

    // The governorate the order is priced on, the one the buyer already picked on the home header.
    val quick = remember { QuickGovernorate.read(context) }

    suspend fun load() {
        loading = true
        failure = null
        try {
            // The quote is keyed by where the order goes, as Flutter's is: a saved address, or a governorate alone, so
            // the shipping is priced before the buyer types a name and a phone (`checkout_screen.dart:22-24`).
            val result = state.api.checkout(addressId, if (addressId == null) quick?.id else null)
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

    LaunchedEffect(addressId, quick) { load() }

    // Name, phone and city come from the profile and the picked governorate so the normal case is two fields, and they
    // stay editable because the recipient is not the account (`_prefill`, `checkout_screen.dart:66-74`).
    LaunchedEffect(state.profile) {
        val profile = state.profile
        if (!prefilled && profile != null) {
            prefilled = true
            recipient = profile.fullName
            phone = profile.phone.orEmpty()
            if (quick != null) city = quick.name
        }
    }

    fun validate(): Boolean {
        val errors = mutableSetOf<String>()
        if (recipient.trim().length < 3) errors += "recipient"
        if (!PHONE_PATTERN.matches(phone.trim())) errors += "phone"
        if (street.trim().length < 3) errors += "street"
        if (city.trim().length < 2) errors += "city"
        formErrors = errors
        return errors.isEmpty()
    }

    /**
     * The address this order delivers to when the buyer has none saved: an address already on file for the same
     * governorate, street and phone is reused instead of saving a duplicate, otherwise one is created here.
     * Returns null when it could not be produced, and the caller then refuses to place the order.
     */
    suspend fun ensureAddress(current: Checkout): UUID? {
        val governorate = quick ?: return null
        val typedPhone = phone.trim()
        val typedStreet = street.trim()
        current.addresses.firstOrNull {
            it.governorateId == governorate.id && it.street.trim() == typedStreet && CheckoutRules.samePhone(it.phone, typedPhone)
        }?.let { return it.id }
        try {
            state.api.createAddress(
                CreateAddressRequest(
                    recipientName = recipient.trim(),
                    phone = typedPhone,
                    governorateId = governorate.id,
                    city = city.trim().ifEmpty { governorate.name },
                    street = typedStreet,
                    building = building.trim(),
                    floor = floor.trim().ifEmpty { null },
                    apartment = apartment.trim().ifEmpty { null },
                    landmark = landmark.trim().ifEmpty { null },
                    isDefault = current.addresses.isEmpty(),
                ),
                idempotencyKey = addressIntent.key,
            )
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            return null
        }
        // The create call answers with no id, so the address is read back from the quote it belongs to.
        val fresh = try {
            state.api.checkout(null, governorate.id)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            return null
        }
        checkout = fresh
        return fresh.addresses.firstOrNull {
            it.governorateId == governorate.id && it.street.trim() == typedStreet && CheckoutRules.samePhone(it.phone, typedPhone)
        }?.id
    }

    suspend fun place(current: Checkout) {
        placing = true
        placeError = null
        try {
            val target = addressId ?: ensureAddress(current)
            if (target == null) {
                // Nothing was ordered: say why, and leave the buyer on the form with the key untouched.
                placeError = "checkout_location_missing"
                return
            }
            val placed = state.api.placeOrder(
                intent.request(
                    addressId = target,
                    method = method ?: return,
                    totalPiastres = CheckoutIntent.totalPiastres(
                        current.cart.grandTotalPiastres,
                        current.codFeePiastres,
                        method,
                    ),
                    pricingVersionId = current.cart.pricingVersionId,
                    couponCode = current.cart.coupon?.code,
                ),
            )
            state.cart.refresh()
            placedOrderId = placed.orderId
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            intent.onFailure(refused.code)
            placeError = refused.code ?: "network"
            if (refused.code == "conflict" || refused.code == "invalid_state") {
                // The quote moved: show the new one before the buyer tries again.
                load()
            }
        } catch (_: Exception) {
            // A network failure keeps the key: the retry replays the same attempt.
            placeError = "network"
        } finally {
            placing = false
        }
    }

    val current = checkout
    val hasPlace = addressId != null || quick != null

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { if (step > 0) step -= 1 else nav.pop() })
            ScreenTitle(stringResource(R.string.checkout_title), help = stringResource(R.string.checkout_title_help))
        }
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
            else -> {
                LazyColumn(
                    Modifier.weight(1f),
                    contentPadding = PaddingValues(AzmnSpacing.screen),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md),
                ) {
                    item {
                        AzmnStepper(
                            labels = listOf(
                                stringResource(R.string.step_delivery),
                                stringResource(R.string.step_payment),
                                stringResource(R.string.step_confirm),
                            ),
                            current = step,
                        )
                    }
                    if (CheckoutRules.showsTestMoneyNotice(current.realMoneyEnabled)) {
                        item { AzmnTestMoneyNotice(stringResource(R.string.test_payment_notice)) }
                    }
                    when (step) {
                        0 -> {
                            addressStep(
                                current = current,
                                addressId = addressId,
                                hasPlace = hasPlace,
                                onSelect = { addressId = it },
                                onAddAddress = { nav.push(Route.Feature("cart", "address")) },
                            )
                            deliveryStep(current)
                        }
                        1 -> paymentStep(current, method) { method = it }
                        else -> confirmStep(
                            current = current,
                            addressId = addressId,
                            method = method,
                            quick = quick,
                            values = CheckoutForm(
                                recipient = recipient,
                                phone = phone,
                                street = street,
                                city = city,
                                building = building,
                                floor = floor,
                                apartment = apartment,
                                landmark = landmark,
                            ),
                            errors = formErrors,
                            moreOpen = moreOpen,
                            onMore = { moreOpen = !moreOpen },
                            onChange = { field, value ->
                                when (field) {
                                    "recipient" -> recipient = value
                                    "phone" -> phone = value
                                    "street" -> street = value
                                    "city" -> city = value
                                    "building" -> building = value
                                    "floor" -> floor = value
                                    "apartment" -> apartment = value
                                    else -> landmark = value
                                }
                            },
                        )
                    }
                    if (hasPlace) {
                        item { summary(state, current, method) }
                    }
                    if (placeError != null) {
                        item {
                            val code = placeError
                            AzmnNotice(
                                // No address, no order: the address step is where the buyer has to fix it. The wording
                                // is the app's own location message because the ARB has no "we could not save your
                                // address" key, and this build adds no copy of its own.
                                message = if (code == "checkout_location_missing") {
                                    stringResource(R.string.checkout_location_missing)
                                } else {
                                    stringResource(errorText(code))
                                },
                                tone = AzmnTone.Danger,
                            )
                            // The order is refused until the National ID is approved; the way there is one tap away.
                            if (code == "identity_required") {
                                Spacer(Modifier.height(AzmnSpacing.sm))
                                AzmnSecondaryButton(
                                    label = stringResource(R.string.identity_title),
                                    onClick = {
                                        nav.pop()
                                        nav.push(Route.Feature("account", "identity"))
                                    },
                                )
                            }
                        }
                    }
                }
                val canContinue = when (step) {
                    0 -> hasPlace && current.cart.shippingResolved && !current.cart.hasIssues
                    1 -> method != null
                    else -> current.cart.canCheckout && method != null && hasPlace
                }
                Column(Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.sm)) {
                    AzmnPrimaryButton(
                        label = stringResource(if (step < 2) R.string.continue_label else R.string.place_order),
                        icon = if (step < 2) null else AzmnIcons.CheckRounded,
                        loading = placing,
                        enabled = canContinue,
                    ) {
                        if (step < 2) {
                            step += 1
                        } else if (addressId != null) {
                            scope.launch { place(current) }
                        } else if (validate()) {
                            scope.launch { place(current) }
                        }
                    }
                }
            }
        }
    }
}

/** The recipient details the confirm step collects. */
private data class CheckoutForm(
    val recipient: String,
    val phone: String,
    val street: String,
    val city: String,
    val building: String,
    val floor: String,
    val apartment: String,
    val landmark: String,
)

/** Flutter's phone rule (`checkout_screen.dart:335`): an Egyptian mobile, with or without the country code. */
private val PHONE_PATTERN = Regex("^(?:\\+?20|0)?1[0125]\\d{8}$")

/** Step one, first half: the address the order goes to, or the way to add one (`_locationStep`, `checkout_screen.dart:155-213`). */
private fun LazyListScope.addressStep(
    current: Checkout,
    addressId: UUID?,
    hasPlace: Boolean,
    onSelect: (UUID) -> Unit,
    onAddAddress: () -> Unit,
) {
    item {
        AzmnSectionHeader(title = stringResource(R.string.shipping_address))
        if (!hasPlace) {
            AzmnNotice(message = stringResource(R.string.checkout_location_missing), tone = AzmnTone.Warning)
        }
    }
    items(current.addresses.size) { index ->
        val address = current.addresses[index]
        AddressRow(address, selected = address.id == addressId) { onSelect(address.id) }
    }
    item {
        AzmnSecondaryButton(
            label = stringResource(R.string.add_address),
            modifier = Modifier.padding(top = AzmnSpacing.xs),
        ) { onAddAddress() }
    }
}

/** Step one: where the parcels come from, with each store's shipping (`_deliveryStep`, `checkout_screen.dart:231-263`). */
private fun LazyListScope.deliveryStep(current: Checkout) {
    item { AzmnSectionHeader(title = stringResource(R.string.shipping_from_stores)) }
    items(current.cart.groups.size) { index ->
        val group = current.cart.groups[index]
        AzmnCard(modifier = Modifier.padding(bottom = AzmnSpacing.sm)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                AzmnIconGlyph(AzmnIcons.LocalShippingOutlined, AzmnSizes.icon, AzmnColors.primary)
                Spacer(Modifier.width(AzmnSpacing.sm))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = group.store.name,
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                    val eta = if (group.etaMinDays != null && group.etaMaxDays != null) {
                        stringResource(R.string.delivery_eta, group.etaMinDays!!, group.etaMaxDays!!)
                    } else {
                        ""
                    }
                    Text(
                        text = if (group.shippingFeePiastres == null) stringResource(R.string.no_shipping_to_area) else eta,
                        style = AzmnType.secondary.toTextStyle(),
                        color = if (group.shippingFeePiastres == null) AzmnColors.error else AzmnColors.textSecondary,
                    )
                }
                if (group.shippingFeePiastres == 0) {
                    Text(
                        text = stringResource(R.string.free_shipping),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.success,
                    )
                } else {
                    Text(
                        text = AzmnMoney.egp(group.shippingFeePiastres),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                }
            }
        }
    }
    if (current.cart.hasIssues) {
        item { AzmnNotice(message = stringResource(R.string.price_changed_review), tone = AzmnTone.Warning) }
    }
}

/** Step two: only the methods the server enables, each with its own mark (`_paymentStep`, `checkout_screen.dart:265-301`). */
private fun LazyListScope.paymentStep(
    current: Checkout,
    method: CheckoutPaymentMethodsInner.Code?,
    onSelect: (CheckoutPaymentMethodsInner.Code) -> Unit,
) {
    item { AzmnSectionHeader(title = stringResource(R.string.payment_method)) }
    items(current.paymentMethods.size) { index ->
        val option = current.paymentMethods[index]
        MethodRow(option, selected = option.code == method) { onSelect(option.code) }
    }
    item {
        if (method == CheckoutPaymentMethodsInner.Code.COD) {
            AzmnNotice(
                message = stringResource(R.string.cod_fee) + ": " +
                    AzmnMoney.egp(current.codFeePiastres),
                tone = AzmnTone.Info,
                icon = AzmnIcons.PaymentsOutlined,
            )
        } else {
            AzmnNotice(
                message = stringResource(R.string.payment_window, current.paymentWindowHours),
                tone = AzmnTone.Info,
                icon = AzmnIcons.ScheduleRounded,
            )
        }
    }
}

/** Step three: the address and the method, or the recipient form that becomes the address (`_confirmStep`, `:303-393`). */
private fun LazyListScope.confirmStep(
    current: Checkout,
    addressId: UUID?,
    method: CheckoutPaymentMethodsInner.Code?,
    quick: QuickGovernorate?,
    values: CheckoutForm,
    errors: Set<String>,
    moreOpen: Boolean,
    onMore: () -> Unit,
    onChange: (String, String) -> Unit,
) {
    val saved = current.addresses.firstOrNull { it.id == addressId }
    val chosen = current.paymentMethods.firstOrNull { it.code == method }
    val english = eg.edmn.azmn.core.design.AzmnLocale.languageCode == "en"
    item {
        if (saved != null) {
            AzmnCard {
                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                    Text(
                        text = stringResource(R.string.shipping_address),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                    Text(
                        text = saved.recipientName + " - " + saved.street + ", " + saved.city,
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                    Text(
                        text = stringResource(R.string.payment_method),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                    Text(
                        text = chosen?.let { if (english) it.nameEn else it.nameAr }.orEmpty(),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                }
            }
        } else {
            AzmnSectionHeader(title = stringResource(R.string.recipient_details_title))
            AzmnNotice(
                message = stringResource(R.string.recipient_details_hint),
                tone = AzmnTone.Info,
                icon = AzmnIcons.BadgeOutlined,
            )
            Spacer(Modifier.height(AzmnSpacing.sm))
            AzmnField(
                value = values.recipient,
                onValueChange = { onChange("recipient", it) },
                label = stringResource(R.string.recipient_hint),
                isError = "recipient" in errors,
                supporting = if ("recipient" in errors) stringResource(R.string.name_too_short) else null,
            )
            Spacer(Modifier.height(AzmnSpacing.sm))
            AzmnField(
                value = values.phone,
                onValueChange = { onChange("phone", azmnLatinDigits(it)) },
                label = stringResource(R.string.phone_only_hint),
                isError = "phone" in errors,
                supporting = if ("phone" in errors) stringResource(R.string.invalid_phone) else null,
                keyboardType = KeyboardType.Phone,
            )
            Spacer(Modifier.height(AzmnSpacing.sm))
            AzmnField(
                value = values.street,
                onValueChange = { onChange("street", it) },
                label = stringResource(R.string.street_hint),
                isError = "street" in errors,
                supporting = if ("street" in errors) stringResource(R.string.field_required) else null,
            )
            Spacer(Modifier.height(AzmnSpacing.sm))
            AzmnField(
                value = values.city,
                onValueChange = { onChange("city", it) },
                label = stringResource(R.string.city_hint),
                isError = "city" in errors,
                supporting = if ("city" in errors) stringResource(R.string.field_required) else null,
            )
            TextButton(onClick = onMore) {
                Text(
                    text = stringResource(if (moreOpen) R.string.checkout_hide_extra else R.string.checkout_extra_details),
                    style = AzmnType.secondary.toTextStyle().copy(fontWeight = FontWeight.W700),
                    color = AzmnColors.primary,
                )
            }
            if (moreOpen) {
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    Box(Modifier.weight(1f)) {
                        AzmnField(
                            value = values.building,
                            onValueChange = { onChange("building", it) },
                            label = stringResource(R.string.building_hint),
                        )
                    }
                    Box(Modifier.weight(1f)) {
                        AzmnField(
                            value = values.floor,
                            onValueChange = { onChange("floor", it) },
                            label = stringResource(R.string.floor_hint),
                        )
                    }
                    Box(Modifier.weight(1f)) {
                        AzmnField(
                            value = values.apartment,
                            onValueChange = { onChange("apartment", it) },
                            label = stringResource(R.string.apartment_hint),
                        )
                    }
                }
                Spacer(Modifier.height(AzmnSpacing.sm))
                AzmnField(
                    value = values.landmark,
                    onValueChange = { onChange("landmark", it) },
                    label = stringResource(R.string.landmark_hint),
                )
            }
            if (quick == null) {
                Spacer(Modifier.height(AzmnSpacing.sm))
                AzmnNotice(message = stringResource(R.string.checkout_location_missing), tone = AzmnTone.Warning)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            AzmnCard {
                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                    Text(
                        text = stringResource(R.string.payment_method),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                    Text(
                        text = chosen?.let { if (english) it.nameEn else it.nameAr }.orEmpty(),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                }
            }
        }
        Spacer(Modifier.height(AzmnSpacing.sm))
        AzmnNotice(message = current.mandatoryRightsNoticeAr, tone = AzmnTone.Info, icon = AzmnIcons.GavelRounded)
    }
}

/** Flutter's order summary (`checkout_screen.dart:129-146`): the server's figures, then the total the order carries. */
@Composable
private fun summary(state: AppState, current: Checkout, method: CheckoutPaymentMethodsInner.Code?) {
    val cod = method == CheckoutPaymentMethodsInner.Code.COD
    Text(
        text = stringResource(R.string.order_summary),
        style = AzmnType.cardTitle.toTextStyle().copy(fontWeight = FontWeight.W800),
        color = AzmnColors.primaryDark,
    )
    Spacer(Modifier.height(AzmnSpacing.xs))
    AzmnAmountSummary(
        rows = buildList {
            add(stringResource(R.string.items_total) to current.cart.merchandiseTotalPiastres)
            add(
                stringResource(R.string.shipping_fee) to
                    if (current.cart.shippingResolved) current.cart.shippingTotalPiastres else null,
            )
            if (current.cart.buyerFeeTotalPiastres > 0) {
                add(stringResource(R.string.buyer_fee) to current.cart.buyerFeeTotalPiastres)
            }
            if (current.cart.discountTotalPiastres > 0) {
                add(stringResource(R.string.discount) to -current.cart.discountTotalPiastres)
            }
            if (cod && current.codFeePiastres > 0) {
                add(stringResource(R.string.cod_fee) to current.codFeePiastres)
            }
        },
        totalLabel = stringResource(R.string.total),
        totalPiastres = CheckoutIntent.totalPiastres(
            current.cart.grandTotalPiastres,
            current.codFeePiastres,
            method,
        ),
    )
    InstallmentLine(state = state, amountPiastres = current.cart.grandTotalPiastres)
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
        // Flutter's mark per method (`checkout_screen.dart:271-278`).
        AzmnIconGlyph(paymentMethodIcon(option.code), AzmnSizes.icon, AzmnColors.primary)
        Spacer(Modifier.width(AzmnSpacing.sm))
        Column(Modifier.weight(1f)) {
            Text(
                text = if (eg.edmn.azmn.core.design.AzmnLocale.languageCode == "en") option.nameEn else option.nameAr,
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
            )
            option.instructionsAr?.takeIf { it.isNotBlank() }?.let {
                Text(it, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
        }
    }
}

/** Flutter's icon per payment method (`checkout_screen.dart:271-278`), read from the bundled face. */
private fun paymentMethodIcon(code: CheckoutPaymentMethodsInner.Code): Int = when (code) {
    CheckoutPaymentMethodsInner.Code.INSTAPAY -> AzmnIcons.BoltRounded
    CheckoutPaymentMethodsInner.Code.VODAFONE_CASH,
    CheckoutPaymentMethodsInner.Code.ORANGE_CASH,
    CheckoutPaymentMethodsInner.Code.ETISALAT_CASH,
    CheckoutPaymentMethodsInner.Code.WE_PAY,
    CheckoutPaymentMethodsInner.Code.BM_WALLET -> AzmnIcons.PhoneIphoneRounded
    CheckoutPaymentMethodsInner.Code.COD -> AzmnIcons.PaymentsOutlined
    else -> AzmnIcons.AccountBalanceOutlined
}
