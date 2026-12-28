package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnBody
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnChevronRow
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnIconGlyph
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnQuantityStepper
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTextStyle
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.ProductQuery
import eg.edmn.azmn.core.network.addBlock
import eg.edmn.azmn.core.network.createReport
import eg.edmn.azmn.core.network.installmentQuote
import eg.edmn.azmn.core.network.api.apis.PriceAlertsApi
import eg.edmn.azmn.core.network.api.models.AddBlockRequest
import eg.edmn.azmn.core.network.api.models.CreateReportRequest
import eg.edmn.azmn.core.network.api.models.ListReportReasons200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.ProductDetail
import eg.edmn.azmn.core.network.cancelPriceAlert
import eg.edmn.azmn.core.network.pingProductView
import eg.edmn.azmn.core.network.priceAlerts
import eg.edmn.azmn.core.network.product
import eg.edmn.azmn.core.network.productQuestions
import eg.edmn.azmn.core.network.reportReasons
import eg.edmn.azmn.core.network.productReviews
import eg.edmn.azmn.core.network.recordRecentlyViewed
import eg.edmn.azmn.core.network.setPriceAlert
import eg.edmn.azmn.core.network.store
import eg.edmn.azmn.core.session.AuthFailure
import java.util.UUID
import kotlinx.coroutines.launch

/**
 * The product page: photos, title, the chosen variant's price, the variants, the facts the seller gave, the specs, the
 * reviews and the questions. Buying belongs to the cart package; nothing here draws a dead button for it.
 */
@Composable
fun ProductScreen(state: AppState, nav: AzmnNavigator, slug: String, focusQA: Boolean = false) {
    val installation = state.installationId()
    val (detail, retry) = rememberLoad(slug, cacheKey = "product:$slug") { state.api.product(slug, installation) }
    val (reviews, _) = rememberLoad("reviews:$slug") { state.api.productReviews(slug, 5, installation).items }

    val loaded = (detail.value as? Load.Ready)?.value
    var reporting by remember(slug) { mutableStateOf(false) }
    var reported by remember(slug) { mutableStateOf(false) }
    // One key per product view: a retry after a lost response must not record the same view twice.
    val recentlyViewedIntent = remember(loaded?.id) { MoneyIntent() }
    LaunchedEffect(loaded?.id) {
        val id = loaded?.id ?: return@LaunchedEffect
        runCatching { state.api.pingProductView(id, installation) }
        if (state.session != null) {
            runCatching { state.api.recordRecentlyViewed(id, recentlyViewedIntent.key) }
                .onSuccess { recentlyViewedIntent.onSuccess() }
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.product_title), help = stringResource(R.string.product_title_help))
            Spacer(Modifier.weight(1f))
            // The safety menu acts on the store behind this listing, so it waits for the listing to load. Signed out
            // there is nothing to block.
            val storeSlug = loaded?.store?.slug
            if (state.session != null && storeSlug != null) {
                SafetyMenu(
                    state = state,
                    storeSlug = storeSlug,
                    reportLabel = R.string.report_listing,
                    onReport = { reporting = true },
                    onBlocked = { nav.pop() },
                )
            }
        }
        if (reported) {
            AzmnNotice(
                message = stringResource(R.string.report_sent),
                tone = AzmnTone.Success,
                modifier = Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
            )
        }
        LoadView(detail.value, retry) { product ->
            ProductBody(product, reviews.value, state, nav, focusQA)
        }
        if (reporting && loaded != null) {
            ReportTargetDialog(
                state = state,
                title = stringResource(R.string.report_listing),
                targetType = CreateReportRequest.TargetType.PRODUCT,
                targetId = loaded.id,
                onClose = { reporting = false },
                onSent = {
                    reporting = false
                    reported = true
                },
            )
        }
    }
}

@Composable
private fun ProductBody(
    product: ProductDetail,
    reviews: Load<List<eg.edmn.azmn.core.network.api.models.Review>>,
    state: AppState,
    nav: AzmnNavigator,
    focusQA: Boolean = false,
) {
    // LINK-QA-01: the questions section is the last item of the list, so a link that names it scrolls there once the
    // list has laid out. One scroll after the first layout; the section itself is static, only its contents load.
    val listState = rememberLazyListState()
    // Read through derivedStateOf: layoutInfo is a new object after every layout, so reading it here directly made every
    // layout schedule another recomposition, and the product page recomposed without end (the Android purchase tour's
    // ComposeNotIdleException, run 52278963226). Now composition reruns only when the count itself changes.
    val itemCount by remember(listState) { derivedStateOf { listState.layoutInfo.totalItemsCount } }
    // Once, not on every layout: the count changes as the reviews and the questions load, and a scroll per change dragged
    // the page back to the bottom while the buyer was reading.
    var scrolledToQuestions by rememberSaveable(focusQA) { mutableStateOf(false) }
    LaunchedEffect(focusQA, itemCount) {
        if (focusQA && !scrolledToQuestions && itemCount > 0) {
            listState.animateScrollToItem(itemCount - 1)
            scrolledToQuestions = true
        }
    }
    val scope = rememberCoroutineScope()
    var variantIndex by remember(product.id) { mutableStateOf(product.variants.indexOfFirst { it.available }.coerceAtLeast(0)) }
    var added by remember(product.id) { mutableStateOf(false) }
    var adding by remember(product.id) { mutableStateOf(false) }
    var buying by remember(product.id) { mutableStateOf(false) }
    var quantity by remember(product.id) { mutableStateOf(1) }
    val variant = product.variants.getOrNull(variantIndex)
    val context = LocalContext.current
    // Flutter picks the English title when the app speaks English and the seller wrote one (`browse_screens.dart:432`).
    val english = AppLanguage.stored(context) == AppLanguage.ENGLISH
    val title = if (english) (product.titleEn ?: product.titleAr) else product.titleAr

    Column(Modifier.fillMaxSize()) {
    LazyColumn(
        Modifier.weight(1f),
        state = listState,
        contentPadding = PaddingValues(bottom = AzmnSpacing.xxl),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md),
    ) {
        item {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs), contentPadding = PaddingValues(horizontal = AzmnSpacing.screen)) {
                items(product.images, key = { it.url }) { image ->
                    RemoteImage(
                        url = image.url,
                        contentDescription = image.alt ?: product.titleAr,
                        modifier = Modifier.width(280.dp).aspectRatio(1f).clip(RoundedCornerShape(AzmnRadii.card)),
                    )
                }
            }
        }
        item {
            Column(Modifier.padding(horizontal = AzmnSpacing.screen), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                Row(verticalAlignment = Alignment.Top) {
                    Text(
                        text = title,
                        modifier = Modifier.weight(1f),
                        style = AzmnTextStyle(20f, 27f, FontWeight.W800).toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                    // Flutter puts the share button beside the title, in the header row (`browse_screens.dart:435-441`).
                    val sharePrice = variant?.pricePiastres
                        ?: product.variants.firstOrNull()?.pricePiastres
                        ?: 0
                    IconButton(onClick = { shareProduct(context, title, sharePrice, product.slug) }) {
                        AzmnIconGlyph(codepoint = AzmnIcons.ShareRounded, size = AzmnSizes.icon, color = AzmnColors.primary)
                    }
                }
                val brand = product.brand
                if (brand != null) {
                    // Flutter's brand pick (`browse_screens.dart:443`): the plain name in English, the Arabic one in
                    // Arabic when the seller wrote it.
                    val brandName = if (english) brand.name else (brand.nameAr ?: brand.name)
                    Text(stringResource(R.string.brand_label, brandName), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                }
                if (product.ratingCount > 0) {
                    val filled = Math.round(product.ratingAvg).toInt()
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        for (star in 1..5) {
                            AzmnIconGlyph(
                                codepoint = if (star <= filled) AzmnIcons.StarRounded else AzmnIcons.StarBorderRounded,
                                size = AzmnSizes.icon,
                                color = AzmnColors.warning,
                            )
                        }
                        Text(
                            text = "(" + product.ratingCount.toString() + ")",
                            modifier = Modifier.padding(start = AzmnSpacing.xxs),
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                }
                if (variant != null) {
                    val flash = variant.flash
                    val compare = variant.compareAtPricePiastres
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                    ) {
                        Text(
                            text = eg.edmn.azmn.core.design.AzmnMoney.egp(flash?.dealPricePiastres ?: variant.pricePiastres),
                            style = AzmnType.priceLarge.toTextStyle(),
                            color = if (flash != null) AzmnColors.error else AzmnColors.textPrimary,
                        )
                        if (flash != null) {
                            Text(
                                text = eg.edmn.azmn.core.design.AzmnMoney.egp(variant.pricePiastres),
                                style = AzmnType.body.toTextStyle(),
                                color = AzmnColors.textSecondary,
                                textDecoration = androidx.compose.ui.text.style.TextDecoration.LineThrough,
                            )
                        } else if (compare != null && compare > variant.pricePiastres) {
                            Text(
                                text = eg.edmn.azmn.core.design.AzmnMoney.egp(compare),
                                style = AzmnType.body.toTextStyle(),
                                color = AzmnColors.textSecondary,
                                textDecoration = androidx.compose.ui.text.style.TextDecoration.LineThrough,
                            )
                        }
                        if (flash != null) {
                            Text(
                                text = stringResource(R.string.flash_deal),
                                modifier = Modifier
                                    .clip(RoundedCornerShape(AzmnRadii.small))
                                    .background(AzmnColors.error)
                                    .padding(horizontal = AzmnSpacing.xs, vertical = AzmnSpacing.xxs),
                                style = AzmnType.caption.copy(weight = FontWeight.W800).toTextStyle(),
                                color = AzmnColors.onPrimary,
                            )
                        }
                        Spacer(Modifier.weight(1f))
                        AzmnStatusChip(
                            label = stringResource(if (variant.available) R.string.available else R.string.unavailable),
                            tone = if (variant.available) AzmnTone.Success else AzmnTone.Danger,
                        )
                    }
                }
                if (variant != null) {
                    InstallmentLine(
                        state = state,
                        amountPiastres = variant.flash?.dealPricePiastres ?: variant.pricePiastres,
                    )
                }
                PriceAlertRow(state = state, nav = nav, productId = product.id, inStock = variant?.available == true)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    AzmnStatusChip(
                        label = stringResource(if (product.condition == ProductDetail.Condition.NEW) R.string.condition_new else R.string.condition_used),
                        tone = AzmnTone.Info,
                    )
                    Spacer(Modifier.weight(1f))
                    AzmnQuantityStepper(
                        value = quantity,
                        enabled = variant?.available == true,
                    ) { next -> quantity = next }
                }
            }
        }
        if (product.variants.size > 1) {
            item {
                Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                    AzmnSectionHeader(stringResource(R.string.choose_variant))
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        items(product.variants.size) { index ->
                            val v = product.variants[index]
                            val selected = index == variantIndex
                            Text(
                                text = v.label,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = if (selected) AzmnColors.onPrimary else if (v.available) AzmnColors.textPrimary else AzmnColors.disabled,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(AzmnRadii.chip))
                                    .background(if (selected) AzmnColors.primary else AzmnColors.subtle)
                                    .clickable { variantIndex = index }
                                    .padding(horizontal = AzmnSpacing.md, vertical = AzmnSpacing.xs),
                            )
                        }
                    }
                }
            }
        }
        item {
            if (added) {
                Text(
                    text = stringResource(R.string.added_to_cart),
                    modifier = Modifier.padding(horizontal = AzmnSpacing.screen),
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.success,
                )
            }
        }
        item {
            AzmnCard(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    AzmnChevronRow(
                        label = product.store.name,
                        supporting = if (product.store.verified) stringResource(R.string.verified_seller) else null,
                        onClick = { nav.push(Route.Store(product.store.slug)) },
                    )
                }
            }
        }
        val description = product.description
        if (!description.isNullOrBlank()) {
            item {
                Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                    AzmnSectionHeader(stringResource(R.string.product_description))
                    AzmnBody(description)
                }
            }
        }
        val notes = product.conditionNotes
        if (!notes.isNullOrBlank()) {
            item {
                Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                    AzmnSectionHeader(stringResource(R.string.condition_notes))
                    AzmnBody(notes)
                }
            }
        }
        val defects = product.defects
        if (!defects.isNullOrBlank()) {
            item {
                Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                    AzmnSectionHeader(stringResource(R.string.defects))
                    AzmnBody(defects)
                }
            }
        }
        val accessories = product.includedAccessories
        if (!accessories.isNullOrBlank()) {
            item {
                Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                    AzmnSectionHeader(stringResource(R.string.included_accessories))
                    AzmnBody(accessories)
                }
            }
        }
        val warranty = product.warrantyInfo
        if (!warranty.isNullOrBlank()) {
            item {
                Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                    AzmnSectionHeader(stringResource(R.string.warranty))
                    AzmnBody(warranty)
                }
            }
        }
        val processingDays = product.processingDays
        if (processingDays != null) {
            item {
                AzmnNotice(
                    message = stringResource(R.string.processing_days, processingDays),
                    tone = AzmnTone.Info,
                    modifier = Modifier.padding(horizontal = AzmnSpacing.screen),
                    icon = AzmnIcons.LocalShippingOutlined,
                )
            }
        }
        // APP-06: the chosen variant's value wins over the product's for the same spec name. Listing both showed every
        // spec twice, and two conflicting values once the variants differ (colour, storage).
        val variantSpecs = variant?.specs.orEmpty()
        val variantNames = variantSpecs.map { it.name }.toSet()
        val specs = variantSpecs + product.specs.filterNot { it.name in variantNames }
        if (specs.isNotEmpty()) {
            item {
                Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                    AzmnSectionHeader(stringResource(R.string.specifications))
                    specs.forEach { AzmnKeyValue(it.name, it.value) }
                }
            }
        }
        item {
            Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
                AzmnSectionHeader(stringResource(R.string.reviews))
                when (reviews) {
                    is Load.Ready -> if (reviews.value.isEmpty()) {
                        AzmnBody(stringResource(R.string.no_reviews))
                    } else {
                        reviews.value.forEach { review ->
                            Column(
                                modifier = Modifier.padding(vertical = AzmnSpacing.xs),
                                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    for (star in 1..5) {
                                        AzmnIconGlyph(
                                            codepoint = if (star <= review.rating) AzmnIcons.StarRounded else AzmnIcons.StarBorderRounded,
                                            size = AzmnSizes.iconSm,
                                            color = AzmnColors.warning,
                                        )
                                    }
                                    Text(
                                        text = review.author,
                                        modifier = Modifier.padding(start = AzmnSpacing.xs),
                                        style = AzmnType.secondary.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                                review.title?.takeIf { it.isNotBlank() }?.let {
                                    Text(text = it, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                                }
                                review.body?.takeIf { it.isNotBlank() }?.let {
                                    Text(text = it, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                                }
                                review.sellerResponse?.takeIf { it.isNotBlank() }?.let {
                                    Text(
                                        text = "\u21B3 " + it,
                                        style = AzmnType.secondary.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                            }
                        }
                    }
                    else -> Unit
                }
            }
        }
        item {
            QuestionsPreview(state, nav, product)
        }
    }
    // Flutter's product page pins buying to a bottom bar (`browse_screens.dart:383-419`): a secondary "add to cart" and
    // a primary "buy now" in the Acid Lime accent with the flash icon, each half the width with an `sm` gap, and one
    // disabled primary carrying the cart icon when the chosen variant is unavailable. The list above keeps its original
    // indentation so this patch shows only what changed.
    if (variant != null) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(AzmnColors.background)
                .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.sm),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            val chosen = variant
            val blocked = adding || buying
            if (chosen.available) {
                AzmnSecondaryButton(
                    label = stringResource(R.string.add_to_cart),
                    modifier = Modifier.weight(1f),
                    enabled = !blocked,
                    loading = adding,
                    icon = AzmnIcons.AddShoppingCartRounded,
                ) {
                    if (state.session == null) {
                        // Buying needs an account: the same redirect the account tabs use, and the product page stays put.
                        nav.push(Route.Login)
                    } else {
                        scope.launch {
                            adding = true
                            added = state.cart.add(chosen.id, quantity)
                            adding = false
                        }
                    }
                }
                AzmnPrimaryButton(
                    label = stringResource(R.string.buy_now),
                    modifier = Modifier.weight(1f),
                    enabled = !blocked,
                    loading = buying,
                    color = AzmnColors.accent,
                    contentColor = AzmnColors.onAccent,
                    icon = AzmnIcons.FlashOnRounded,
                ) {
                    if (state.session == null) {
                        nav.push(Route.Login)
                    } else {
                        scope.launch {
                            buying = true
                            val ok = state.cart.add(chosen.id, quantity)
                            buying = false
                            if (ok) nav.push(Route.Feature("cart", "root"))
                        }
                    }
                }
            } else {
                AzmnPrimaryButton(
                    label = stringResource(R.string.unavailable),
                    modifier = Modifier.weight(1f),
                    enabled = false,
                    icon = AzmnIcons.AddShoppingCartRounded,
                ) {}
            }
        }
    }
    }
}

/**
 * Flutter's price alerts (`engage_widgets.dart:17-67`): the "notify me if the price drops" chip always and the
 * "notify me when it is back" chip only while the chosen variant is out of stock, each chip saying it is on, and a
 * signed-out tap opening sign-in.
 *
 * Flutter lays the chips out in a `Wrap`; with the "on" label they do not fit one line in Arabic, so they are stacked.
 * Flutter shows its answer in a snackbar and this draws the same sentence in the app's notice box, the way the wishlist
 * button on this page already answers.
 */
/**
 * Flutter's installment line (`engage_widgets.dart:71-102`): an info notice whose title is the plan and the monthly
 * figure, with the provider's name and the trial-price note under it. Nothing is drawn until the quote arrives, and a
 * failure leaves the line out rather than showing an error.
 */
private data class InstallmentLineData(val title: String, val message: String)

@Composable
internal fun InstallmentLine(state: AppState, amountPiastres: Int) {
    // Lint's `LocalContextGetResourceValueCall`: read through `LocalResources` so the line follows a configuration change.
    val resources = LocalResources.current
    var data by remember(amountPiastres) { mutableStateOf<InstallmentLineData?>(null) }
    LaunchedEffect(amountPiastres) {
        data = null
        // Flutter asks only for a signed-in shopper and a positive amount (`engage_widgets.dart:71-78`).
        if (state.session == null || amountPiastres <= 0) return@LaunchedEffect
        data = runCatching {
            val quote = state.api.installmentQuote(amountPiastres)
            val plan = quote.plans.lastOrNull()
            if (!quote.enabled || plan == null) {
                null
            } else {
                InstallmentLineData(
                    title = resources.getString(
                        R.string.installment_line,
                        plan.months,
                        eg.edmn.azmn.core.design.AzmnMoney.egp(plan.monthlyPiastres),
                    ),
                    message = (quote.providerNameAr ?: "") + " \u00B7 " + resources.getString(R.string.installment_mock_note),
                )
            }
        }.getOrNull()
    }
    val line = data ?: return
    AzmnNotice(
        message = line.message,
        tone = AzmnTone.Info,
        modifier = Modifier.padding(top = AzmnSpacing.xs),
        title = line.title,
    )
}

/**
 * Flutter's share action (`browse_screens.dart:436-441`): the product name, its price and the public link, handed to
 * whatever the phone offers to send it with. `share_plus` opens the chooser with no title, so none is passed here.
 */
private fun shareProduct(context: android.content.Context, name: String, pricePiastres: Int, slug: String) {
    val text = context.getString(
        R.string.share_product_text,
        name,
        eg.edmn.azmn.core.design.AzmnMoney.egp(pricePiastres),
        "https://" + DeepLinks.SHARE_HOST + "/product/" + slug,
    )
    val send = android.content.Intent(android.content.Intent.ACTION_SEND)
        .setType("text/plain")
        .putExtra(android.content.Intent.EXTRA_TEXT, text)
    context.startActivity(android.content.Intent.createChooser(send, null))
}

@Composable
private fun PriceAlertRow(state: AppState, nav: AzmnNavigator, productId: UUID, inStock: Boolean) {
    val scope = rememberCoroutineScope()
    var active by remember(productId) { mutableStateOf(emptySet<String>()) }
    var notice by remember(productId) { mutableStateOf<Int?>(null) }
    var inFlight by remember(productId) { mutableStateOf(false) }
    val priceIntent = remember(productId) { MoneyIntent() }
    val stockIntent = remember(productId) { MoneyIntent() }

    LaunchedEffect(productId, state.session) {
        if (state.session == null) {
            active = emptySet()
            return@LaunchedEffect
        }
        runCatching { state.api.priceAlerts(productId) }.onSuccess { answer ->
            active = answer.items.map { it.kind.value }.toSet()
        }
    }

    fun toggle(kind: String, intent: MoneyIntent) {
        if (state.session == null) {
            nav.push(Route.Login)
            return
        }
        if (inFlight) return
        val on = active.contains(kind)
        scope.launch {
            inFlight = true
            try {
                val answer = if (on) {
                    state.api.cancelPriceAlert(productId, PriceAlertsApi.KindCancelPriceAlert.valueOf(kind), intent.key)
                } else {
                    state.api.setPriceAlert(productId, PriceAlertsApi.KindSetPriceAlert.valueOf(kind), intent.key)
                }
                intent.onSuccess()
                active = answer.items.map { it.kind.value }.toSet()
                notice = if (on) R.string.alert_cancelled_done else R.string.alert_set_done
            } catch (refused: AuthFailure) {
                intent.onFailure(refused.code)
                notice = null
            } catch (_: Exception) {
                intent.onFailure(null)
                notice = null
            }
            inFlight = false
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
        PriceAlertChip(R.string.alert_price_drop, active.contains("PRICE_DROP")) {
            toggle("PRICE_DROP", priceIntent)
        }
        if (!inStock) {
            PriceAlertChip(R.string.alert_back_in_stock, active.contains("BACK_IN_STOCK")) {
                toggle("BACK_IN_STOCK", stockIntent)
            }
        }
        notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
    }
}

/** One alert chip: the plain label, or the "on" form Flutter builds from `alertOn` and the label. */
@Composable
private fun PriceAlertChip(labelRes: Int, on: Boolean, onToggle: () -> Unit) {
    val name = stringResource(labelRes)
    AzmnSecondaryButton(
        label = if (on) stringResource(R.string.alert_on) + ": " + name else name,
        compact = true,
        icon = if (on) AzmnIcons.NotificationsActiveRounded else AzmnIcons.NotificationsNoneRounded,
        onClick = onToggle,
    )
}

@Composable
private fun QuestionsPreview(state: AppState, nav: AzmnNavigator, product: ProductDetail) {
    val (page, _) = rememberLoad("qa:${product.id}") { state.api.productQuestions(product.id, 1) }
    val loaded = (page.value as? Load.Ready)?.value ?: return
    Column(Modifier.padding(horizontal = AzmnSpacing.screen)) {
        AzmnSectionHeader(stringResource(R.string.qa_title))
        if (loaded.total == 0) {
            AzmnBody(stringResource(R.string.qa_empty))
        } else {
            AzmnChevronRow(
                label = stringResource(R.string.qa_see_all, loaded.total.toString()),
                onClick = { nav.push(Route.Questions(product.id.toString(), product.titleAr)) },
            )
        }
    }
}

/** The read-only list of questions and answers. Asking and answering arrive with the Q&A package. */
@Composable
fun QuestionsScreen(state: AppState, nav: AzmnNavigator, route: Route.Questions) {
    val id = remember(route.productId) { java.util.UUID.fromString(route.productId) }
    val (page, retry) = rememberLoad(route.productId) { state.api.productQuestions(id, 1) }
    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.qa_title), help = stringResource(R.string.qa_title_help))
        }
        LoadView(page.value, retry) { loaded ->
            if (loaded.questions.isEmpty()) {
                AzmnMessageState(title = stringResource(R.string.qa_empty))
            } else {
                LazyColumn(contentPadding = PaddingValues(AzmnSpacing.screen), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                    items(loaded.questions, key = { it.id.toString() }) { q ->
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                Text(q.questionText, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                                q.answers.forEach { a ->
                                    AzmnBody(a.answerText, color = AzmnColors.textSecondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * A store page: name, rating, description and the store's own product list underneath, with the store's safety menu
 * in the header.
 */
@Composable
fun StoreScreen(state: AppState, nav: AzmnNavigator, slug: String) {
    val (store, _) = rememberLoad("store:$slug", cacheKey = "store:$slug") { state.api.store(slug, state.installationId()) }
    val name = (store.value as? Load.Ready)?.value?.name.orEmpty()
    var reporting by remember(slug) { mutableStateOf(false) }
    var reported by remember(slug) { mutableStateOf(false) }
    // A report belongs to the account that files it, so the menu is not drawn signed out: it could only fail.
    val actions: (@Composable () -> Unit)? = if (state.session != null) {
        {
            SafetyMenu(
                state = state,
                storeSlug = slug,
                reportLabel = R.string.report_store,
                onReport = { reporting = true },
                onBlocked = { nav.pop() },
            )
        }
    } else {
        null
    }
    val banner: (@Composable () -> Unit)? = if (reported) {
        {
            AzmnNotice(
                message = stringResource(R.string.report_sent),
                tone = AzmnTone.Success,
                modifier = Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
            )
        }
    } else {
        null
    }
    ProductListScreen(
        state = state,
        nav = nav,
        title = name,
        base = ProductQuery(storeSlug = slug),
        actions = actions,
        banner = banner,
    )
    if (reporting) {
        ReportTargetDialog(
            state = state,
            title = stringResource(R.string.report_store),
            targetType = CreateReportRequest.TargetType.SELLER,
            storeSlug = slug,
            onClose = { reporting = false },
            onSent = {
                reporting = false
                reported = true
            },
        )
    }
}

@Composable
fun Gap(height: Int = 8) = Spacer(Modifier.height(height.dp).fillMaxWidth())

/**
 * The overflow menu for the safety actions on a product or a store: report the target, or block the store behind it.
 *
 * A block hides the store's listings from this customer and stops messages in both directions; it never touches an
 * order, a deal or money already in flight. The store is named by its public slug, so the page does not need the
 * seller id. After a block the page pops: what it showed is gone from every list by then.
 *
 * Flutter draws one menu for the same three targets (`SafetyTarget` in safety_screens.dart), with the report label
 * chosen by the target kind; this is that menu for the two the customer app can reach.
 */
@Composable
private fun SafetyMenu(
    state: AppState,
    storeSlug: String,
    reportLabel: Int,
    onReport: () -> Unit,
    onBlocked: () -> Unit,
) {
    var open by remember(storeSlug) { mutableStateOf(false) }
    var confirming by remember(storeSlug) { mutableStateOf(false) }

    Box {
        IconButton(onClick = { open = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.safety_menu),
                tint = AzmnColors.textSecondary,
            )
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(reportLabel)) },
                onClick = {
                    open = false
                    onReport()
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.block_store)) },
                onClick = {
                    open = false
                    confirming = true
                },
            )
        }
    }

    if (confirming) {
        BlockStoreDialog(
            state = state,
            storeSlug = storeSlug,
            onDismiss = { confirming = false },
            onBlocked = onBlocked,
        )
    }
}

/**
 * Block the store named by its public slug, after the customer confirms.
 *
 * The dialog holds its own busy and failure state, so a refused block shows the server's reason in place and the
 * customer can retry or close without losing the page underneath.
 */
@Composable
private fun BlockStoreDialog(
    state: AppState,
    storeSlug: String,
    onDismiss: () -> Unit,
    onBlocked: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val intent = remember(storeSlug) { MoneyIntent() }
    var busy by remember(storeSlug) { mutableStateOf(false) }
    var failure by remember(storeSlug) { mutableStateOf<String?>(null) }

    AlertDialog(
        onDismissRequest = { if (!busy) onDismiss() },
        title = { Text(stringResource(R.string.block_store)) },
        text = {
            Text(
                if (failure == null) stringResource(R.string.block_confirm_body)
                else stringResource(errorText(failure)),
            )
        },
        confirmButton = {
            TextButton(
                enabled = !busy,
                onClick = {
                    busy = true
                    scope.launch {
                        try {
                            state.api.addBlock(
                                AddBlockRequest(AddBlockRequest.TargetType.SELLER, storeSlug = storeSlug),
                                intent.key,
                            )
                            intent.onSuccess()
                            onBlocked()
                        } catch (refused: AuthFailure) {
                            failure = refused.code ?: "network"
                            intent.onFailure(refused.code)
                        } catch (_: Exception) {
                            failure = "network"
                        } finally {
                            busy = false
                        }
                    }
                },
            ) { Text(stringResource(R.string.block_store)) }
        },
        dismissButton = {
            TextButton(enabled = !busy, onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        },
    )
}

/**
 * Report a product or a store.
 *
 * The target is a product id or a store's public slug, which is what the safety API accepts when the app does not
 * hold the seller id. The reasons come from the server, so the list is exactly what the code accepts: the chosen code
 * travels, never the label the screen shows. The note is optional and capped at 500 characters, like the Flutter
 * form. After a send the page stays open and shows the confirmation.
 */
@Composable
private fun ReportTargetDialog(
    state: AppState,
    title: String,
    targetType: CreateReportRequest.TargetType,
    targetId: UUID? = null,
    storeSlug: String? = null,
    onClose: () -> Unit,
    onSent: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    // One dialog state per target: a second target must not inherit the first one's reason, note or key.
    val targetKey = targetId?.toString() ?: storeSlug.orEmpty()
    val intent = remember(targetKey) { MoneyIntent() }
    var options by remember(targetKey) {
        mutableStateOf<List<Pair<ListReportReasons200ResponseItemsInner, CreateReportRequest.Reason>>?>(null)
    }
    var reasonsFailed by remember(targetKey) { mutableStateOf(false) }
    var attempt by remember(targetKey) { mutableStateOf(0) }
    var selected by remember(targetKey) { mutableStateOf<CreateReportRequest.Reason?>(null) }
    var note by remember(targetKey) { mutableStateOf("") }
    var busy by remember(targetKey) { mutableStateOf(false) }
    var failure by remember(targetKey) { mutableStateOf<String?>(null) }

    LaunchedEffect(targetKey, attempt) {
        reasonsFailed = false
        options = null
        try {
            val loaded = state.api.reportReasons().items.mapNotNull { reason ->
                runCatching { CreateReportRequest.Reason.valueOf(reason.code.name) }.getOrNull()
                    ?.let { reason to it }
            }
            options = loaded
            if (selected == null) selected = loaded.firstOrNull()?.second
        } catch (_: Exception) {
            reasonsFailed = true
        }
    }

    AlertDialog(
        onDismissRequest = { if (!busy) onClose() },
        title = { Text(title) },
        text = {
            Column(
                Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                val loaded = options
                when {
                    reasonsFailed -> {
                        Text(
                            stringResource(R.string.report_reason_load_failed),
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        AzmnSecondaryButton(label = stringResource(R.string.retry), onClick = { attempt++ })
                    }
                    loaded == null -> Box(
                        Modifier.fillMaxWidth().padding(AzmnSpacing.md),
                        contentAlignment = Alignment.Center,
                    ) { AzmnLoading() }
                    else -> {
                        Text(
                            stringResource(R.string.report_content_body),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        loaded.forEach { (reason, code) ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                RadioButton(selected = selected == code, onClick = { selected = code })
                                Text(
                                    reason.label,
                                    style = AzmnType.body.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                            }
                        }
                        AzmnField(
                            value = note,
                            onValueChange = { note = it },
                            label = stringResource(R.string.report_note_hint),
                            singleLine = false,
                            maxLength = 500,
                        )
                        if (failure != null) {
                            Text(
                                stringResource(errorText(failure)),
                                style = AzmnType.secondary.toTextStyle(),
                                color = AzmnColors.error,
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = selected != null && !busy,
                onClick = {
                    val reason = selected ?: return@TextButton
                    busy = true
                    failure = null
                    scope.launch {
                        try {
                            state.api.createReport(
                                CreateReportRequest(
                                    targetType,
                                    reason,
                                    targetId = targetId,
                                    storeSlug = storeSlug,
                                    note = note.trim().ifEmpty { null },
                                ),
                                intent.key,
                            )
                            intent.onSuccess()
                            onSent()
                        } catch (refused: AuthFailure) {
                            failure = refused.code ?: "network"
                            intent.onFailure(refused.code)
                        } catch (_: Exception) {
                            failure = "network"
                        } finally {
                            busy = false
                        }
                    }
                },
            ) { Text(stringResource(R.string.send_report)) }
        },
        dismissButton = {
            TextButton(enabled = !busy, onClick = onClose) { Text(stringResource(R.string.cancel)) }
        },
    )
}
