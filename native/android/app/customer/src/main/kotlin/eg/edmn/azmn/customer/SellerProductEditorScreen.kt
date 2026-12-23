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
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.SaveSellerProductDetailsRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerProductVariantsRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerProductVariantsRequestVariantsInner
import eg.edmn.azmn.core.network.api.models.SellerProductEditor
import eg.edmn.azmn.core.network.archiveSellerProduct
import eg.edmn.azmn.core.network.markSellerProductOutOfStock
import eg.edmn.azmn.core.network.saveSellerProductDetails
import eg.edmn.azmn.core.network.saveSellerProductVariants
import eg.edmn.azmn.core.network.sellerProduct
import eg.edmn.azmn.core.network.setSellerProductVisibility
import eg.edmn.azmn.core.network.submitSellerProduct
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * One product as the store may change it: the words the buyer reads, the variants with their stock, and the four
 * lifecycle actions the server offers. Prices stay in piastres end to end; the field shows whole pounds and the screen
 * multiplies by 100 on the way back, exactly as the Flutter editor does.
 *
 * The moderation note and the submission problems are the server's, and they are shown before the actions so a store
 * knows why a product cannot be submitted instead of pressing a button that fails.
 */
@Composable
fun SellerProductEditorScreen(state: AppState, nav: AzmnNavigator, productId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(productId) { runCatching { UUID.fromString(productId) }.getOrNull() }
    var product by remember { mutableStateOf<SellerProductEditor?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    // One key per product action: a retry after a lost response must not send the same action twice.
    val submitIntent = remember { MoneyIntent() }
    val visibilityIntent = remember { MoneyIntent() }
    val stockIntent = remember { MoneyIntent() }
    val archiveIntent = remember { MoneyIntent() }

    suspend fun load() {
        if (id == null) {
            failure = "not_found"
            return
        }
        failure = null
        try {
            product = state.api.sellerProduct(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(productId) { load() }

    // The keyed form is declared first on purpose: a local function is not visible above its own declaration, so a
    // shorthand written above it would call itself instead of this one.
    fun run(intent: MoneyIntent?, block: suspend () -> SellerProductEditor) {
        busy = true
        notice = null
        scope.launch {
            try {
                product = block()
                intent?.onSuccess()
            } catch (refused: AuthFailure) {
                intent?.onFailure(refused.code)
                notice = errorText(refused.code)
            } catch (_: Exception) {
                intent?.onFailure("network")
                notice = R.string.error_network
            } finally {
                busy = false
            }
        }
    }

    // Reads keep no key; the return type is spelled out so the overload does not depend on its own inference.
    fun run(block: suspend () -> SellerProductEditor): Unit = run(null, block)

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.product_title), help = stringResource(R.string.product_title_help))
        }
        val current = product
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
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        current.titleAr,
                        style = AzmnType.cardTitle.toTextStyle(),
                        color = AzmnColors.textPrimary,
                        modifier = Modifier.weight(1f),
                    )
                    AzmnStatusChip(
                        label = productStatusLabel(current.status)?.let { stringResource(it) } ?: current.status,
                        tone = productStatusTone(current.status),
                    )
                }
                current.moderationNote?.let { AzmnNotice(message = it, tone = AzmnTone.Warning) }
                if (current.pendingRevision) {
                    AzmnNotice(message = stringResource(R.string.product_in_review), tone = AzmnTone.Info)
                }
                current.submissionProblems.forEach { problem ->
                    AzmnNotice(message = problem, tone = AzmnTone.Warning)
                }
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }

                DetailsForm(current, busy) { request ->
                    if (id != null) run { state.api.saveSellerProductDetails(id, request) }
                }
                VariantsForm(current, busy) { variants ->
                    if (id != null) run { state.api.saveSellerProductVariants(id, variants) }
                }

                AzmnSectionHeader(stringResource(R.string.product_title))
                AzmnPrimaryButton(
                    label = stringResource(R.string.confirm),
                    modifier = Modifier.fillMaxWidth(),
                    loading = busy,
                    enabled = !busy && current.status == "DRAFT",
                    onClick = {
                        if (id != null) run(submitIntent) { state.api.submitSellerProduct(id, submitIntent.key) }
                    },
                )
                AzmnSecondaryButton(
                    label = if (current.isListed) stringResource(R.string.product_archived) else stringResource(R.string.product_live),
                    modifier = Modifier.fillMaxWidth(),
                    onClick = {
                        if (id != null) {
                            run(visibilityIntent) {
                                state.api.setSellerProductVisibility(
                                    id,
                                    eg.edmn.azmn.core.network.api.models.SetSellerProductVisibilityRequest(!current.isListed),
                                    visibilityIntent.key,
                                )
                            }
                        }
                    },
                )
                AzmnSecondaryButton(
                    label = stringResource(R.string.mark_out_of_stock),
                    modifier = Modifier.fillMaxWidth(),
                    onClick = {
                        if (id != null) run(stockIntent) { state.api.markSellerProductOutOfStock(id, stockIntent.key) }
                    },
                )
                AzmnSecondaryButton(
                    label = stringResource(R.string.product_archived),
                    modifier = Modifier.fillMaxWidth(),
                    onClick = {
                        if (id != null) run(archiveIntent) { state.api.archiveSellerProduct(id, archiveIntent.key) }
                    },
                )
            }
        }
    }
}

@Composable
private fun DetailsForm(
    product: SellerProductEditor,
    busy: Boolean,
    onSave: (SaveSellerProductDetailsRequest) -> Unit,
) {
    var titleAr by remember(product.titleAr) { mutableStateOf(product.titleAr) }
    var titleEn by remember(product.titleEn) { mutableStateOf(product.titleEn.orEmpty()) }
    var description by remember(product.description) { mutableStateOf(product.description.orEmpty()) }
    var features by remember(product.keyFeatures) { mutableStateOf(product.keyFeatures.joinToString("\n")) }
    var conditionNotes by remember(product.conditionNotes) { mutableStateOf(product.conditionNotes.orEmpty()) }
    var defects by remember(product.defects) { mutableStateOf(product.defects.orEmpty()) }
    var accessories by remember(product.includedAccessories) { mutableStateOf(product.includedAccessories.orEmpty()) }
    var warranty by remember(product.warrantyInfo) { mutableStateOf(product.warrantyInfo.orEmpty()) }
    var used by remember(product.condition) { mutableStateOf(product.condition == "USED") }
    var grade by remember(product.usedGrade) {
        mutableStateOf(
            SaveSellerProductDetailsRequest.UsedGrade.entries.firstOrNull { it.value == product.usedGrade }
                ?: SaveSellerProductDetailsRequest.UsedGrade.GOOD,
        )
    }

    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.product_description))
        AzmnField(value = titleAr, onValueChange = { titleAr = it }, label = stringResource(R.string.product_name_hint))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = titleEn, onValueChange = { titleEn = it }, label = stringResource(R.string.product_name_hint))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = description,
            onValueChange = { description = it },
            label = stringResource(R.string.product_description),
            singleLine = false,
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = features,
            onValueChange = { features = it },
            label = stringResource(R.string.dash_attention),
            singleLine = false,
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = conditionNotes, onValueChange = { conditionNotes = it }, label = stringResource(R.string.dash_condition))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = defects, onValueChange = { defects = it }, label = stringResource(R.string.problem_not_received))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = accessories, onValueChange = { accessories = it }, label = stringResource(R.string.included_accessories))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = warranty, onValueChange = { warranty = it }, label = stringResource(R.string.warranty))
        Spacer(Modifier.height(AzmnSpacing.xs))
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            Text(
                stringResource(R.string.dash_condition_new),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = if (!used) AzmnColors.primary else AzmnColors.textSecondary,
                modifier = Modifier
                    .clickable { used = false }
                    .padding(end = AzmnSpacing.sm),
            )
            Text(
                stringResource(R.string.dash_condition_used),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = if (used) AzmnColors.primary else AzmnColors.textSecondary,
                modifier = Modifier
                    .clickable { used = true }
                    .padding(end = AzmnSpacing.sm),
            )
        }
        if (used) {
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                SaveSellerProductDetailsRequest.UsedGrade.entries.forEach { option ->
                    Text(
                        option.value,
                        style = AzmnType.caption.toTextStyle(),
                        color = if (option == grade) AzmnColors.primary else AzmnColors.textSecondary,
                        modifier = Modifier
                            .clickable { grade = option }
                            .padding(end = AzmnSpacing.sm),
                    )
                }
            }
        }
        Spacer(Modifier.height(AzmnSpacing.sm))
        AzmnPrimaryButton(
            label = stringResource(R.string.save),
            modifier = Modifier.fillMaxWidth(),
            loading = busy,
            enabled = !busy && titleAr.trim().length >= 3 && product.categoryId != null,
            onClick = {
                val category = product.categoryId ?: return@AzmnPrimaryButton
                onSave(
                    SaveSellerProductDetailsRequest(
                        titleAr = titleAr.trim(),
                        categoryId = category,
                        condition = if (used) {
                            SaveSellerProductDetailsRequest.Condition.USED
                        } else {
                            SaveSellerProductDetailsRequest.Condition.NEW
                        },
                        titleEn = titleEn.trim(),
                        description = description.trim(),
                        keyFeatures = features.split("\n").map { it.trim() }.filter { it.isNotEmpty() },
                        usedGrade = if (used) grade else null,
                        conditionNotes = conditionNotes.trim(),
                        defects = defects.trim(),
                        includedAccessories = accessories.trim(),
                        warrantyInfo = warranty.trim(),
                        attributes = product.attributes,
                    ),
                )
            },
        )
    }
}

/**
 * The variants. The endpoint replaces the whole list, so every row is sent back with the values the server gave, and
 * only the stock the store typed is new. The price is shown in pounds and sent in piastres.
 */
@Composable
private fun VariantsForm(
    product: SellerProductEditor,
    busy: Boolean,
    onSave: (SaveSellerProductVariantsRequest) -> Unit,
) {
    var stock by remember(product.variants) {
        mutableStateOf(product.variants.associate { it.id to it.stockOnHand.toString() })
    }
    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.dash_low_stock))
        product.variants.forEach { variant ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(
                        variant.sku,
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                    Text(
                        eg.edmn.azmn.core.design.AzmnMoney.egp(variant.pricePiastres),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
                AzmnField(
                    value = stock[variant.id].orEmpty(),
                    onValueChange = { value -> stock = stock + (variant.id to azmnLatinDigits(value).filter { c -> c.isDigit() }) },
                    label = stringResource(R.string.dash_low_stock),
                    keyboardType = KeyboardType.Number,
                    modifier = Modifier.weight(1f),
                    maxLength = 5,
                )
            }
            Spacer(Modifier.height(AzmnSpacing.xs))
        }
        AzmnPrimaryButton(
            label = stringResource(R.string.save),
            modifier = Modifier.fillMaxWidth(),
            loading = busy,
            enabled = !busy && product.variants.isNotEmpty(),
            onClick = {
                onSave(
                    SaveSellerProductVariantsRequest(
                        product.variants.map { variant ->
                            SaveSellerProductVariantsRequestVariantsInner(
                                sku = variant.sku,
                                price = variant.pricePiastres,
                                stockOnHand = stock[variant.id]?.toIntOrNull() ?: variant.stockOnHand,
                                id = variant.id,
                                options = variant.options,
                                compareAtPrice = variant.compareAtPricePiastres,
                                lowStockThreshold = variant.lowStockThreshold,
                                isActive = variant.isActive,
                            )
                        },
                    ),
                )
            },
        )
    }
}
