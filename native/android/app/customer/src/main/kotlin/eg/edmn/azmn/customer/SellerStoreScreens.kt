package eg.edmn.azmn.customer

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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.AzmnNumberProblem
import eg.edmn.azmn.core.design.AzmnShippingNumbers
import eg.edmn.azmn.core.design.azmnAmountProblem
import eg.edmn.azmn.core.design.azmnDaysRangeProblem
import eg.edmn.azmn.core.design.azmnShippingProblem
import eg.edmn.azmn.core.design.azmnWholeNumberProblem
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnCheckboxRow
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.GetSellerShippingRates200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.ListGovernorates200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.SaveSellerShippingRatesRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerShippingRatesRequestItemsInner
import eg.edmn.azmn.core.network.api.models.SaveSellerStoreSettingsRequest
import eg.edmn.azmn.core.network.api.models.SellerStoreSettings
import eg.edmn.azmn.core.network.governorates
import eg.edmn.azmn.core.network.saveShippingRates
import eg.edmn.azmn.core.network.saveStoreSettings
import eg.edmn.azmn.core.network.shippingRates
import eg.edmn.azmn.core.network.storeSettings
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * The store's own settings: what the buyer reads, how long the store takes to hand an order over, and the return policy.
 * The values start from the server's answer and are written back whole, because the endpoint replaces the settings.
 */
@Composable
fun StoreSettingsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var settings by remember { mutableStateOf<SellerStoreSettings?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }

    suspend fun load() {
        failure = null
        try {
            settings = state.api.storeSettings()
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
            ScreenTitle(stringResource(R.string.store_settings), help = stringResource(R.string.store_settings_help))
        }
        val current = settings
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> StoreSettingsForm(
                settings = current,
                busy = busy,
                notice = notice,
                onSave = { request ->
                    busy = true
                    notice = null
                    scope.launch {
                        try {
                            settings = state.api.saveStoreSettings(request)
                            notice = R.string.store_media_saved
                        } catch (refused: AuthFailure) {
                            notice = errorText(refused.code)
                        } catch (_: Exception) {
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

@Composable
private fun StoreSettingsForm(
    settings: SellerStoreSettings,
    busy: Boolean,
    notice: Int?,
    onSave: (SaveSellerStoreSettingsRequest) -> Unit,
) {
    var name by remember(settings.name) { mutableStateOf(settings.name) }
    var address by remember(settings.returnAddress) { mutableStateOf(settings.returnAddress.orEmpty()) }
    var description by remember(settings.description) { mutableStateOf(settings.description.orEmpty()) }
    var phone by remember(settings.supportPhone) { mutableStateOf(settings.supportPhone.orEmpty()) }
    var days by remember(settings.defaultProcessingDays) { mutableStateOf(settings.defaultProcessingDays?.toString().orEmpty()) }
    var voluntary by remember(settings.acceptsVoluntaryReturns) { mutableStateOf(settings.acceptsVoluntaryReturns) }
    var voluntaryDays by remember(settings.voluntaryReturnDays) {
        mutableStateOf(settings.voluntaryReturnDays?.toString().orEmpty())
    }
    var threshold by remember(settings.freeShippingThresholdPiastres) {
        mutableStateOf(settings.freeShippingThresholdPiastres?.let { (it / 100).toString() }.orEmpty())
    }
    var payer by remember(settings.returnShippingPayer) {
        mutableStateOf(
            SaveSellerStoreSettingsRequest.ReturnShippingPayer.entries
                .firstOrNull { it.value == settings.returnShippingPayer }
                ?: SaveSellerStoreSettingsRequest.ReturnShippingPayer.BY_REASON,
        )
    }

    // NUMBER-FIELDS-01: a number that is not usable shows under its field and keeps the save button off. The threshold may be
    // left blank (no free shipping); the processing days may not.
    // Required by the server (0 to 30), so an empty box is a problem, not "not set"; 0 means it ships the same day.
    val daysProblem = azmnWholeNumberProblem(days, minimum = 0)
    val thresholdProblem = if (threshold.isBlank()) null else azmnAmountProblem(threshold)
    val voluntaryDaysProblem = if (voluntary) azmnWholeNumberProblem(voluntaryDays) else null
    val numbersBlocked = daysProblem != null || thresholdProblem != null || voluntaryDaysProblem != null

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
        AzmnCard {
            AzmnSectionHeader(stringResource(R.string.store_details))
            AzmnField(value = name, onValueChange = { name = it }, label = stringResource(R.string.store_name))
            Spacer(Modifier.height(AzmnSpacing.xs))
            AzmnField(value = description, onValueChange = { description = it }, label = stringResource(R.string.store_description))
            Spacer(Modifier.height(AzmnSpacing.xs))
            AzmnField(
                value = phone,
                onValueChange = { phone = azmnLatinDigits(it) },
                label = stringResource(R.string.phone_only_hint),
                keyboardType = KeyboardType.Phone,
            )
            Spacer(Modifier.height(AzmnSpacing.xs))
            AzmnField(value = address, onValueChange = { address = it }, label = stringResource(R.string.shipping_address))
        }

        AzmnCard {
            AzmnSectionHeader(stringResource(R.string.shipping_rates))
            AzmnField(
                value = days,
                onValueChange = { days = azmnLatinDigits(it).filter { c -> c.isDigit() } },
                label = stringResource(R.string.processing_days_hint),
                keyboardType = KeyboardType.Number,
                maxLength = 2,
                isError = daysProblem != null,
                supporting = daysProblem?.let { stringResource(numberProblemLabel(it)) },
            )
            Spacer(Modifier.height(AzmnSpacing.xs))
            AzmnField(
                value = threshold,
                onValueChange = { threshold = azmnLatinDigits(it).filter { c -> c.isDigit() } },
                label = stringResource(R.string.free_shipping),
                keyboardType = KeyboardType.Number,
                isError = thresholdProblem != null,
                supporting = thresholdProblem?.let { stringResource(numberProblemLabel(it)) },
            )
        }

        AzmnCard {
            AzmnSectionHeader(stringResource(R.string.store_returns, settings.voluntaryReturnDays ?: 0))
            AzmnCheckboxRow(
                checked = voluntary,
                onCheckedChange = { voluntary = it },
                label = stringResource(R.string.product_return_store_default),
            )
            if (voluntary) {
                AzmnField(
                    value = voluntaryDays,
                    onValueChange = { voluntaryDays = azmnLatinDigits(it).filter { c -> c.isDigit() } },
                    label = stringResource(R.string.return_days_hint),
                    keyboardType = KeyboardType.Number,
                    maxLength = 2,
                    isError = voluntaryDaysProblem != null,
                    supporting = voluntaryDaysProblem?.let { stringResource(numberProblemLabel(it)) },
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                SaveSellerStoreSettingsRequest.ReturnShippingPayer.entries.forEach { option ->
                    Text(
                        option.value,
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = if (option == payer) AzmnColors.primary else AzmnColors.textSecondary,
                        modifier = Modifier
                            .clickable { payer = option }
                            .padding(end = AzmnSpacing.sm),
                    )
                }
            }
        }

        AzmnPrimaryButton(
            label = stringResource(R.string.save),
            modifier = Modifier.fillMaxWidth(),
            loading = busy,
            enabled = !busy && name.trim().length >= 3 && address.trim().length >= 5 && !numbersBlocked,
            onClick = {
                val processingDays = azmnLatinDigits(days).trim().toIntOrNull() ?: return@AzmnPrimaryButton
                onSave(
                    SaveSellerStoreSettingsRequest(
                        name = name.trim(),
                        returnAddress = address.trim(),
                        acceptsVoluntaryReturns = voluntary,
                        voluntaryReturnDays = voluntaryDays.toIntOrNull(),
                        defaultProcessingDays = processingDays,
                        freeShippingThreshold = threshold.toIntOrNull()?.times(100),
                        description = description.trim(),
                        supportPhone = phone.trim(),
                        returnShippingPayer = payer,
                        // The form does not edit these. The server defaults a missing field to empty, so leaving them
                        // out wiped the return conditions and the shipping policy the store set on the web.
                        returnConditions = settings.returnConditions ?: "",
                        returnConditionKeys = SaveSellerStoreSettingsRequest.ReturnConditionKeys.entries
                            .filter { it.value in settings.returnConditionKeys },
                        shippingPolicy = settings.shippingPolicy ?: "",
                    ),
                )
            },
        )
    }
}

/**
 * The governorates the store ships to. Every row is the server's: switch it on, put the fee in whole pounds and the
 * delivery window in days, then save the whole table at once.
 */
/** What a row's three fields hold while they are being typed. The row itself only takes a value that parses. */
private data class ShippingDraft(val fee: String, val minDays: String, val maxDays: String)

@Composable
fun ShippingRatesScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var provinces by remember { mutableStateOf<List<ListGovernorates200ResponseItemsInner>>(emptyList()) }
    var rows by remember { mutableStateOf<List<GetSellerShippingRates200ResponseItemsInner>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    // NUMBER-FIELDS-01: the box keeps what the seller typed even when it is not a number yet. Before this, clearing a
    // field wrote 0 into the row and redrew it as "0", so the seller could not empty it and was never told why.
    var drafts by remember { mutableStateOf<Map<Int, ShippingDraft>>(emptyMap()) }

    suspend fun load() {
        failure = null
        try {
            rows = state.api.shippingRates().items
            provinces = state.api.governorates(state.installationId()).items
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
            ScreenTitle(stringResource(R.string.shipping_rates), help = stringResource(R.string.shipping_rates_help))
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
                AzmnNotice(message = stringResource(R.string.shipping_rates_note), tone = AzmnTone.Info)
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                val byId = provinces.associateBy { it.id }
                fun draftOf(row: GetSellerShippingRates200ResponseItemsInner): ShippingDraft =
                    drafts[row.governorateId] ?: ShippingDraft(
                        fee = (row.feePiastres / 100).toString(),
                        minDays = row.etaMinDays.toString(),
                        maxDays = row.etaMaxDays.toString(),
                    )
                val shippingProblem = azmnShippingProblem(
                    rows.map { row ->
                        val draft = draftOf(row)
                        AzmnShippingNumbers(row.enabled, draft.fee, draft.minDays, draft.maxDays)
                    },
                )
                rows.forEachIndexed { index, row ->
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                byId[row.governorateId]?.let { eg.edmn.azmn.core.design.AzmnLocale.pick(it.nameAr, it.nameEn) } ?: row.governorateId.toString(),
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            AzmnCheckboxRow(
                                checked = row.enabled,
                                onCheckedChange = { on ->
                                    rows = rows.toMutableList().also { it[index] = row.copy(enabled = on) }
                                },
                                label = "",
                            )
                        }
                        if (row.enabled) {
                            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                                val draft = draftOf(row)
                                val feeProblem = azmnAmountProblem(draft.fee)
                                AzmnField(
                                    value = draft.fee,
                                    onValueChange = { value ->
                                        val text = azmnLatinDigits(value).filter { c -> c.isDigit() }
                                        drafts = drafts + (row.governorateId to draft.copy(fee = text))
                                        val pounds = text.toIntOrNull()
                                        if (pounds != null && azmnAmountProblem(text) == null) {
                                            rows = rows.toMutableList().also { it[index] = row.copy(feePiastres = pounds * 100) }
                                        }
                                    },
                                    label = stringResource(R.string.shipping_fee),
                                    keyboardType = KeyboardType.Number,
                                    modifier = Modifier.weight(1f),
                                    isError = feeProblem != null,
                                    supporting = feeProblem?.let { stringResource(numberProblemLabel(it)) },
                                )
                                val daysProblem = azmnDaysRangeProblem(draft.minDays, draft.maxDays)
                                AzmnField(
                                    value = draft.minDays,
                                    onValueChange = { value ->
                                        val text = azmnLatinDigits(value).filter { c -> c.isDigit() }
                                        drafts = drafts + (row.governorateId to draft.copy(minDays = text))
                                        val days = text.toIntOrNull()
                                        if (days != null && azmnWholeNumberProblem(text) == null) {
                                            rows = rows.toMutableList().also { it[index] = row.copy(etaMinDays = days) }
                                        }
                                    },
                                    label = stringResource(R.string.eta_min),
                                    keyboardType = KeyboardType.Number,
                                    modifier = Modifier.weight(1f),
                                    isError = daysProblem != null,
                                    supporting = daysProblem?.let { stringResource(numberProblemLabel(it)) },
                                )
                                AzmnField(
                                    value = draft.maxDays,
                                    onValueChange = { value ->
                                        val text = azmnLatinDigits(value).filter { c -> c.isDigit() }
                                        drafts = drafts + (row.governorateId to draft.copy(maxDays = text))
                                        val days = text.toIntOrNull()
                                        if (days != null && azmnWholeNumberProblem(text) == null) {
                                            rows = rows.toMutableList().also { it[index] = row.copy(etaMaxDays = days) }
                                        }
                                    },
                                    label = stringResource(R.string.eta_max),
                                    keyboardType = KeyboardType.Number,
                                    modifier = Modifier.weight(1f),
                                    isError = daysProblem != null,
                                    supporting = daysProblem?.let { stringResource(numberProblemLabel(it)) },
                                )
                            }
                        }
                    }
                }
                AzmnPrimaryButton(
                    label = stringResource(R.string.save),
                    modifier = Modifier.fillMaxWidth(),
                    loading = busy,
                    enabled = !busy && rows.isNotEmpty() && shippingProblem == null,
                    onClick = {
                        busy = true
                        notice = null
                        scope.launch {
                            try {
                                rows = state.api.saveShippingRates(
                                    SaveSellerShippingRatesRequest(
                                        rows.map { row ->
                                            SaveSellerShippingRatesRequestItemsInner(
                                                governorateId = row.governorateId,
                                                enabled = row.enabled,
                                                feePiastres = row.feePiastres,
                                                etaMinDays = row.etaMinDays,
                                                etaMaxDays = row.etaMaxDays,
                                            )
                                        },
                                    ),
                                ).items
                                notice = R.string.saved
                            } catch (refused: AuthFailure) {
                                notice = errorText(refused.code)
                            } catch (_: Exception) {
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
