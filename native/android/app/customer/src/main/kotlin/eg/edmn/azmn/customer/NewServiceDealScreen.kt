package eg.edmn.azmn.customer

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
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.RoundedCornerShape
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
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.CreateProviderDealRequest
import eg.edmn.azmn.core.network.createProviderDeal
import eg.edmn.azmn.core.network.governorates
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.time.OffsetDateTime

/**
 * SAFE-DEALS: the provider starts a SERVICE or ADVANCE deal and gets the link to send the other side.
 *
 * The price typed here becomes the offer the other side must accept; nothing is charged on this screen and no fee is
 * computed here — the server prices the deal and returns it. One idempotency key is held for the whole screen, so a retry
 * after a lost response cannot create two deals.
 */
@Composable
fun NewServiceDealScreen(state: AppState, nav: AzmnNavigator, initialType: String = "SERVICE") {
    val scope = rememberCoroutineScope()
    var type by remember { mutableStateOf(if (initialType == "ADVANCE") "ADVANCE" else "SERVICE") }
    var title by remember { mutableStateOf("") }
    var description by remember { mutableStateOf("") }
    var price by remember { mutableStateOf("") }
    var deliveryMethod by remember { mutableStateOf("") }
    var deliverInDays by remember { mutableStateOf("5") }
    var handoverPlace by remember { mutableStateOf("") }
    var fullName by remember { mutableStateOf("") }
    var city by remember { mutableStateOf("") }
    var street by remember { mutableStateOf("") }
    var building by remember { mutableStateOf("") }
    var holderName by remember { mutableStateOf("") }
    var instapay by remember { mutableStateOf("") }
    var accepted by remember { mutableStateOf(false) }
    // SAFE-DEALS: the governorate is a picker fed by the same endpoint every other address screen uses
    // (`GET /api/v1/governorates`), and the deal cannot be created without one: shipping and the market's own reporting
    // are keyed by its id, so a guessed id would be wrong data in every deal.
    // The pair is (id, name) read straight off the endpoint's own items, so this screen names no generated model type.
    var provinces by remember { mutableStateOf<List<Pair<Int, String>>>(emptyList()) }
    var governorateId by remember { mutableStateOf<Int?>(null) }
    var tried by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        provinces = try {
            state.api.governorates(state.installationId()).items.map { it.id to it.nameAr }
        } catch (_: Exception) {
            emptyList()
        }
    }
    var busy by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var link by remember { mutableStateOf<String?>(null) }
    val intent = remember { MoneyIntent() }

    val days = deliverInDays.trim().toIntOrNull()
    val valid = title.trim().length >= 3 &&
        description.trim().length >= 10 &&
        (price.trim().toDoubleOrNull() ?: 0.0) > 0 &&
        deliveryMethod.trim().isNotEmpty() &&
        days != null && days in 1..60 &&
        fullName.trim().length >= 3 &&
        city.trim().length >= 2 &&
        street.trim().length >= 2 &&
        holderName.trim().length >= 3 &&
        governorateId != null &&
        accepted

    fun submit() {
        tried = true
        if (!valid) return
        busy = true
        failure = null
        val deliverBy = OffsetDateTime.now().plusDays((days ?: 5).toLong())
        scope.launch {
            try {
                val created = state.api.createProviderDeal(
                    CreateProviderDealRequest(
                        dealType = if (type == "ADVANCE") CreateProviderDealRequest.DealType.ADVANCE else CreateProviderDealRequest.DealType.SERVICE,
                        title = title.trim(),
                        description = description.trim(),
                        unitPrice = price.trim(),
                        deliveryMethod = deliveryMethod.trim(),
                        deliverBy = deliverBy,
                        handoverPlace = handoverPlace.trim().ifEmpty { null },
                        fullName = fullName.trim(),
                        governorateId = governorateId ?: return@launch,
                        city = city.trim(),
                        street = street.trim(),
                        building = building.trim().ifEmpty { null },
                        payoutType = CreateProviderDealRequest.PayoutType.INSTAPAY,
                        holderName = holderName.trim(),
                        instapayAddress = instapay.trim().ifEmpty { null },
                        acceptTerms = CreateProviderDealRequest.AcceptTerms.`true`,
                    ),
                    intent.key,
                )
                intent.onSuccess()
                link = created.inviteLink
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (refused: AuthFailure) {
                intent.onFailure(refused.code)
                failure = refused.code ?: "network"
            } catch (_: Exception) {
                intent.onFailure("network")
                failure = "network"
            } finally {
                busy = false
            }
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.safe_deals_create_title))
        }
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    FilterPill(stringResource(R.string.safe_deals_type_service), type == "SERVICE", Modifier.weight(1f)) { type = "SERVICE" }
                    FilterPill(stringResource(R.string.safe_deals_type_advance), type == "ADVANCE", Modifier.weight(1f)) { type = "ADVANCE" }
                }
            }
            item { AzmnSectionHeader(stringResource(R.string.safe_deals_step_required)) }
            item {
                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        AzmnField(
                            value = title,
                            onValueChange = { title = it },
                            label = stringResource(R.string.safe_deals_field_title),
                            enabled = !busy,
                            maxLength = 120,
                        )
                        AzmnField(
                            value = description,
                            onValueChange = { description = it },
                            label = stringResource(R.string.safe_deals_field_description),
                            enabled = !busy,
                            maxLength = 2000,
                        )
                        AzmnField(
                            value = deliveryMethod,
                            onValueChange = { deliveryMethod = it },
                            label = stringResource(R.string.safe_deals_field_delivery_method),
                            enabled = !busy,
                            maxLength = 120,
                        )
                    }
                }
            }
            item { AzmnSectionHeader(stringResource(R.string.safe_deals_step_amount)) }
            item {
                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        AzmnField(
                            value = price,
                            onValueChange = { value -> price = value.filter { it.isDigit() || it == '.' } },
                            label = stringResource(R.string.safe_deals_field_price),
                            enabled = !busy,
                            keyboardType = KeyboardType.Decimal,
                        )
                        AzmnNotice(message = stringResource(R.string.deal_fees_note), tone = AzmnTone.Info)
                    }
                }
            }
            item { AzmnSectionHeader(stringResource(R.string.safe_deals_step_timing)) }
            item {
                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        AzmnField(
                            value = deliverInDays,
                            onValueChange = { value -> deliverInDays = value.filter { it.isDigit() } },
                            label = stringResource(R.string.safe_deals_field_deliver_by),
                            enabled = !busy,
                            keyboardType = KeyboardType.Number,
                            maxLength = 2,
                        )
                        if (type == "ADVANCE") {
                            AzmnField(
                                value = handoverPlace,
                                onValueChange = { handoverPlace = it },
                                label = stringResource(R.string.deal_delivery_hint),
                                enabled = !busy,
                                maxLength = 200,
                            )
                        }
                    }
                }
            }
            item { AzmnSectionHeader(stringResource(R.string.deal_step_location)) }
            item {
                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        AzmnField(value = fullName, onValueChange = { fullName = it }, label = stringResource(R.string.safe_deals_field_full_name), enabled = !busy, maxLength = 120)
                        if (provinces.isEmpty()) {
                            AzmnLoading()
                        } else {
                            provinces.forEach { (id, name) ->
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = AzmnSpacing.xxs)
                                        .clip(RoundedCornerShape(AzmnRadii.small))
                                        .background(if (id == governorateId) AzmnColors.primaryLight else AzmnColors.surface)
                                        .clickable { governorateId = id }
                                        .padding(AzmnSpacing.sm),
                                ) {
                                    Text(name, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                                }
                            }
                            if (tried && governorateId == null) {
                                Text(
                                    stringResource(R.string.field_required),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.error,
                                )
                            }
                        }
                        AzmnField(value = city, onValueChange = { city = it }, label = stringResource(R.string.safe_deals_field_city), enabled = !busy, maxLength = 80)
                        AzmnField(value = street, onValueChange = { street = it }, label = stringResource(R.string.safe_deals_field_street), enabled = !busy, maxLength = 120)
                        AzmnField(value = building, onValueChange = { building = it }, label = stringResource(R.string.safe_deals_field_building), enabled = !busy, maxLength = 30)
                        AzmnNotice(message = stringResource(R.string.deal_location_privacy), tone = AzmnTone.Info)
                    }
                }
            }
            item { AzmnSectionHeader(stringResource(R.string.payout_account)) }
            item {
                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        AzmnField(value = holderName, onValueChange = { holderName = it }, label = stringResource(R.string.safe_deals_field_payout_holder), enabled = !busy, maxLength = 120)
                        AzmnField(value = instapay, onValueChange = { instapay = it }, label = stringResource(R.string.safe_deals_field_instapay), enabled = !busy, maxLength = 120)
                    }
                }
            }
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(checked = accepted, onCheckedChange = { accepted = it }, enabled = !busy)
                    Text(
                        stringResource(R.string.safe_deals_terms_accept),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                }
            }
            failure?.let { code ->
                item { AzmnNotice(message = stringResource(errorText(code)), tone = AzmnTone.Danger) }
            }
            item {
                AzmnPrimaryButton(label = stringResource(R.string.safe_deals_submit), loading = busy, enabled = valid) { submit() }
            }
            item { Spacer(Modifier.height(AzmnSpacing.xl)) }
        }
    }

    link?.let { url ->
        AlertDialog(
            onDismissRequest = { link = null },
            title = { Text(stringResource(R.string.safe_deals_link_title)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    Text(url, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.primary)
                    Text(
                        stringResource(R.string.safe_deals_copy_hint),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { link = null; nav.pop() }) { Text(stringResource(R.string.done)) }
            },
        )
    }
}
