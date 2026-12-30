package eg.edmn.azmn.customer

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PageSize
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIconGlyph
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnPrice
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSaveButton
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnStatusChipSmall
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.azmnCardShadow
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.FlashDealCard
import eg.edmn.azmn.core.network.api.models.MyBlocksItemsInner
import eg.edmn.azmn.core.network.api.models.ProductCard
import eg.edmn.azmn.core.network.api.models.PublicCoupon
import eg.edmn.azmn.core.network.blocks
import kotlinx.coroutines.delay
import java.time.Duration
import kotlin.math.roundToInt
import java.time.OffsetDateTime

/**
 * The stores this customer blocked, as public slugs.
 *
 * A blocked store never shows in a product list: the Flutter grid applies the same rule from `myBlocks`, and the card
 * carries the store slug for exactly this. Signed out, or a failed call, gives an empty set so lists keep working.
 */
@Composable
fun rememberBlockedStoreSlugs(state: AppState): Set<String> {
    var slugs by remember { mutableStateOf<Set<String>>(emptySet()) }
    val signedIn = state.session != null
    LaunchedEffect(signedIn) {
        slugs = if (!signedIn) {
            emptySet()
        } else {
            runCatching { state.api.blocks() }.getOrNull()
                ?.items
                ?.filter { it.type == MyBlocksItemsInner.Type.SELLER && it.storeSlug != null }
                ?.mapNotNull { it.storeSlug }
                ?.toSet()
                ?: emptySet()
        }
    }
    return slugs
}

/** The list without the blocked stores' products; an empty set returns it untouched. */
fun List<ProductCard>.withoutBlockedStores(blocked: Set<String>): List<ProductCard> =
    if (blocked.isEmpty()) this else filterNot { it.store.slug in blocked }

/** Every load a screen shows goes through here: spinner, the failure with a retry, or the content. */
@Composable
fun <T> LoadView(load: Load<T>, retry: Retry, content: @Composable (T) -> Unit) {
    when (load) {
        Load.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
        is Load.Failed -> AzmnMessageState(
            title = stringResource(R.string.state_error_title),
            body = stringResource(errorText(load.code)),
            actionLabel = stringResource(R.string.retry),
            onAction = retry.again,
        )
        is Load.Ready -> content(load.value)
    }
}

/**
 * Flutter's `categoryImage(slug)` (`apps/customer_mobile/lib/src/common/category_images.dart`): the photo bundled for a
 * category slug, or the tile colour when none is bundled, which is Flutter's own fallback.
 *
 * The photos are generated into `res/drawable-nodpi` by `scripts/native/copy-category-photos.sh`; until that has run for a
 * slug the tile colour is drawn, so the screen is correct either way.
 */
@Composable
fun CategoryPhoto(slug: String?, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val id = remember(slug) {
        if (slug.isNullOrBlank()) {
            0
        } else {
            context.resources.getIdentifier("cat_" + slug.replace('-', '_'), "drawable", context.packageName)
        }
    }
    if (id != 0) {
        Image(
            painter = painterResource(id),
            contentDescription = null,
            modifier = modifier,
            contentScale = ContentScale.Crop,
        )
    } else {
        Box(modifier.background(AzmnColors.subtle))
    }
}

/**
 * Flutter's `_ClassifiedsStrip` (`catalog_home_screen.dart:868-905`): one card under the category chips that opens the
 * classifieds, a 56 photo on `small` corners, the title and tagline beside it, and the arrow on the far side.
 */
@Composable
fun ClassifiedsStrip(help: String? = null, onOpen: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = AzmnSpacing.screen).padding(top = AzmnSpacing.sm),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ClassifiedsCard(Modifier.weight(1f), onOpen)
        // HELP-02: beside the card, outside its tap, so a tap on «؟» explains instead of opening the classifieds.
        if (help != null) AzmnHelpButton(help)
    }
}

@Composable
private fun ClassifiedsCard(modifier: Modifier, onOpen: () -> Unit) {
    Row(
        modifier = modifier
            .azmnCardShadow(radius = AzmnRadii.card)
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .border(1.dp, AzmnColors.border, RoundedCornerShape(AzmnRadii.card))
            .clickable(onClick = onOpen)
            .padding(AzmnSpacing.sm),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CategoryPhoto(
            slug = "vehicles",
            modifier = Modifier
                .size(56.dp)
                .clip(RoundedCornerShape(AzmnRadii.small)),
        )
        Spacer(Modifier.width(AzmnSpacing.sm))
        Column(Modifier.weight(1f)) {
            Text(
                text = stringResource(R.string.classifieds),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
            )
            Spacer(Modifier.height(AzmnSpacing.xxs))
            Text(
                text = stringResource(R.string.classifieds_tagline),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textPrimary,
            )
        }
        AzmnIconGlyph(codepoint = AzmnIcons.ChevronLeft, size = 24.dp, color = AzmnColors.textSecondary)
    }
}

/**
 * HELP-02: a section header with its «؟» on the trailing edge. The help sits beside the header rather than inside it so a
 * tap on «؟» explains instead of following «عرض الكل».
 */
@Composable
private fun SectionHeaderRow(help: String?, header: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    // The header lambda is a RowScope one (its callers size the title with `weight`), so it always runs inside the Row;
    // without help the Row holds the header alone.
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        header()
        if (help != null) AzmnHelpButton(help, modifier = Modifier.padding(end = AzmnSpacing.xs))
    }
}

/** A remote image that fills its box. A missing url draws the tile colour, never a broken-image icon. */
@Composable
fun RemoteImage(
    url: String?,
    modifier: Modifier = Modifier,
    contentDescription: String? = null,
    contentScale: ContentScale = ContentScale.Crop,
) {
    if (url.isNullOrBlank()) {
        Box(modifier.background(AzmnColors.subtle))
    } else {
        // The tile colour shows until the photo arrives (or if it never does), as the missing-url case above, instead
        // of an empty white box. A debug build logs why a photo failed (logcat tag AzmnImage; the Android tour keeps it).
        AsyncImage(
            model = url,
            contentDescription = contentDescription,
            modifier = modifier.background(AzmnColors.subtle),
            contentScale = contentScale,
            onLoading = { if (BuildConfig.DEBUG) android.util.Log.i("AzmnImage", "loading $url") },
            onSuccess = { if (BuildConfig.DEBUG) android.util.Log.i("AzmnImage", "loaded $url") },
            onError = { failed ->
                if (BuildConfig.DEBUG) android.util.Log.w("AzmnImage", "failed $url: ${failed.result.throwable}")
            },
        )
    }
}

/**
 * Flutter's `EdmnProductCard` (`cards.dart:46-190`): the card every rail, grid and list draws. The photo keeps its own
 * aspect (`contain`, never cropped) and takes the space the text leaves; the condition chip sits top-leading and the
 * heart top-trailing; the foot is either the out-of-stock box or the add button.
 *
 * [height] is the height Flutter gives the card inside a grid or a rail (300); without it the photo is a square.
 * [saved] null means no heart, which is Flutter's own rule (`saved != null`).
 */
@Composable
fun AzmnProductCard(
    title: String,
    imageUrl: String?,
    pricePiastres: Int?,
    onTap: () -> Unit,
    modifier: Modifier = Modifier,
    compareAtPiastres: Int? = null,
    badge: String? = null,
    unavailableLabel: String? = null,
    addLabel: String? = null,
    adding: Boolean = false,
    saved: Boolean? = null,
    saveLabel: String = "",
    onToggleSaved: (() -> Unit)? = null,
    onAdd: (() -> Unit)? = null,
    width: Dp? = 156.dp,
    height: Dp? = null,
) {
    Column(
        modifier = modifier
            .then(if (width != null) Modifier.width(width) else Modifier.fillMaxWidth())
            .then(if (height != null) Modifier.height(height) else Modifier)
            .azmnCardShadow(radius = AzmnRadii.card)
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .border(1.dp, AzmnColors.border, RoundedCornerShape(AzmnRadii.card))
            .clickable(onClick = onTap)
            // The instrumented purchase tour opens the first product by this tag (src/androidTest).
            .testTag("product.card")
            .padding(AzmnSpacing.xs),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .then(if (height != null) Modifier.weight(1f) else Modifier.aspectRatio(1f)),
        ) {
            RemoteImage(
                url = imageUrl,
                contentDescription = title,
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .fillMaxSize()
                    .clip(RoundedCornerShape(AzmnRadii.small)),
            )
            if (badge != null) {
                AzmnStatusChipSmall(label = badge, modifier = Modifier.align(Alignment.TopStart))
            }
            if (saved != null) {
                AzmnSaveButton(
                    saved = saved,
                    label = saveLabel,
                    onToggle = { onToggleSaved?.invoke() },
                    modifier = Modifier.align(Alignment.TopEnd),
                )
            }
        }
        Spacer(Modifier.height(AzmnSpacing.xs))
        Text(
            text = title,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            style = AzmnType.secondary.toTextStyle().copy(
                color = AzmnColors.textPrimary,
                fontWeight = FontWeight.W600,
            ),
        )
        Spacer(Modifier.height(AzmnSpacing.xxs))
        Row(
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = AzmnMoney.egp(pricePiastres),
                style = AzmnType.bodyStrong.toTextStyle().copy(
                    color = AzmnColors.textPrimary,
                    fontWeight = FontWeight.W700,
                ),
            )
            if (compareAtPiastres != null && pricePiastres != null && compareAtPiastres > pricePiastres) {
                Text(
                    text = AzmnMoney.egp(compareAtPiastres),
                    style = AzmnType.caption.toTextStyle().copy(
                        color = AzmnColors.textSecondary,
                        textDecoration = TextDecoration.LineThrough,
                    ),
                )
            }
        }
        Spacer(Modifier.height(AzmnSpacing.xs))
        if (unavailableLabel != null) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(36.dp)
                    .clip(RoundedCornerShape(AzmnRadii.chip))
                    .background(AzmnColors.subtle),
                contentAlignment = Alignment.Center,
            ) {
                Text(text = unavailableLabel, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
        } else if (addLabel != null) {
            AzmnSecondaryButton(
                label = addLabel,
                modifier = Modifier.fillMaxWidth(),
                loading = adding,
                compact = true,
                icon = AzmnIcons.AddShoppingCartRounded,
                onClick = { onAdd?.invoke() },
            )
        }
    }
}

/**
 * Flutter's `toggleWishlist` (`wishlist_screens.dart:48-61`): signed out the heart is a way into sign-in, not a write.
 * One copy for every screen that draws a heart.
 */
fun productSaveAction(state: AppState, nav: AzmnNavigator, scope: CoroutineScope): (ProductCard) -> Unit = { card ->
    if (state.session == null) {
        nav.push(Route.Login)
    } else {
        scope.launch { state.wishlist.toggle(card.id) }
    }
}

/**
 * Flutter's `ProductCardTile.onAdd` (`catalog_home_screen.dart:652-660`): a product with one variant is added straight to
 * the cart, anything else opens the product page so the buyer picks; [adding] carries the card whose add is in flight.
 */
fun productAddAction(
    state: AppState,
    nav: AzmnNavigator,
    scope: CoroutineScope,
    adding: (String?) -> Unit,
): (ProductCard) -> Unit = { card ->
    val variant = card.defaultVariantId
    if (card.inStock && variant != null && card.variantCount <= 1) {
        if (state.session == null) {
            nav.push(Route.Login)
        } else {
            scope.launch {
                adding(card.id.toString())
                state.cart.add(variant)
                adding(null)
            }
        }
    } else {
        nav.push(Route.Product(card.slug))
    }
}

/**
 * The product tile Flutter draws everywhere (`ProductCardTile`, `catalog_home_screen.dart:620-663`): the card chrome,
 * the `USED` chip, the heart, and the foot that is either the out-of-stock box or the add button.
 *
 * The heart appears only when [saved] is not null and the add button only when [addLabel] is not null, which is
 * Flutter's own rule: a caller that has no wishlist or cart to wire leaves them off.
 */
@Composable
fun ProductTile(
    card: ProductCard,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    width: Dp? = 160.dp,
    height: Dp? = null,
    saved: Boolean? = null,
    saveLabel: String = "",
    onToggleSaved: (() -> Unit)? = null,
    addLabel: String? = null,
    adding: Boolean = false,
    onAdd: (() -> Unit)? = null,
) {
    AzmnProductCard(
        title = card.titleAr,
        imageUrl = card.imageUrl,
        pricePiastres = card.minPricePiastres,
        compareAtPiastres = card.compareAtPricePiastres,
        // `catalog_home_screen.dart:644`: the condition chip is the used label, and only for a used product.
        badge = if (card.condition == ProductCard.Condition.USED) stringResource(R.string.condition_used) else null,
        unavailableLabel = if (card.inStock) null else stringResource(R.string.unavailable),
        addLabel = addLabel,
        adding = adding,
        saved = saved,
        saveLabel = saveLabel,
        onToggleSaved = onToggleSaved,
        onAdd = onAdd,
        onTap = onClick,
        width = width,
        height = height,
        modifier = modifier,
    )
}

/**
 * A horizontal rail of product tiles with its section header. Nothing is drawn for an empty list.
 *
 * The heart and the add button are drawn only when the caller wires them ([onSave], [onAdd]), which is the same rule
 * Flutter's `EdmnProductCard` follows with its nullable `saved` and `addLabel`.
 */
@Composable
fun ProductRail(
    title: String,
    items: List<ProductCard>,
    // HELP-02: the section's «؟», when it has one.
    help: String? = null,
    onOpen: (ProductCard) -> Unit,
    onSeeAll: (() -> Unit)? = null,
    icon: Int? = null,
    savedIds: Set<String> = emptySet(),
    onSave: ((ProductCard) -> Unit)? = null,
    addLabel: String? = null,
    addingId: String? = null,
    onAdd: ((ProductCard) -> Unit)? = null,
) {
    if (items.isEmpty()) return
    Column {
        SectionHeaderRow(help = help) {
            eg.edmn.azmn.core.design.AzmnSectionHeader(
                title = title,
                icon = icon,
                modifier = Modifier.weight(1f).padding(start = AzmnSpacing.screen),
                actionLabel = if (onSeeAll != null) stringResource(R.string.see_all) else null,
                onAction = onSeeAll,
            )
        }
        LazyRow(
            contentPadding = PaddingValues(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            items(items, key = { it.id.toString() }) { card ->
                val key = card.id.toString()
                val saved = if (onSave != null) savedIds.contains(key) else null
                ProductTile(
                    card = card,
                    onClick = { onOpen(card) },
                    modifier = Modifier.width(160.dp),
                    saved = saved,
                    saveLabel = stringResource(if (saved == true) R.string.wishlist_remove else R.string.wishlist_add),
                    onToggleSaved = { onSave?.invoke(card) },
                    addLabel = addLabel,
                    adding = addingId == key,
                    onAdd = { onAdd?.invoke(card) },
                )
            }
        }
    }
}

/**
 * Flutter's `ProductGrid` under its section header (`catalog_home_screen.dart:665-698` and `:97-110`): two columns, three
 * from 600dp up, `sm` gaps both ways, `screen` side padding with `xs` above and below, and a 300-high cell.
 *
 * It is a column of rows, not a nested scrolling grid: the home screen already scrolls, and a second scroll would fight
 * it. An empty list draws Flutter's empty state instead of nothing.
 */
@Composable
fun ProductGridSection(
    title: String,
    items: List<ProductCard>,
    // HELP-02: the section's «؟», when it has one.
    help: String? = null,
    onOpen: (ProductCard) -> Unit,
    onSeeAll: (() -> Unit)? = null,
    icon: Int? = null,
    savedIds: Set<String> = emptySet(),
    onSave: ((ProductCard) -> Unit)? = null,
    addLabel: String? = null,
    addingId: String? = null,
    onAdd: ((ProductCard) -> Unit)? = null,
) {
    Column {
        SectionHeaderRow(help = help) {
            AzmnSectionHeader(
                title = title,
                icon = icon,
                modifier = Modifier.weight(1f).padding(start = AzmnSpacing.screen),
                actionLabel = if (onSeeAll != null) stringResource(R.string.see_all) else null,
                onAction = onSeeAll,
            )
        }
        if (items.isEmpty()) {
            AzmnMessageState(
                title = stringResource(R.string.no_products_title),
                body = stringResource(R.string.no_products_body),
            )
            return@Column
        }
        BoxWithConstraints(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
        ) {
            val columns = if (maxWidth >= 600.dp) 3 else 2
            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                items.chunked(columns).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                        row.forEach { card ->
                            val key = card.id.toString()
                            val saved = if (onSave != null) savedIds.contains(key) else null
                            ProductTile(
                                card = card,
                                onClick = { onOpen(card) },
                                modifier = Modifier.weight(1f),
                                width = null,
                                height = 300.dp,
                                saved = saved,
                                saveLabel = stringResource(
                                    if (saved == true) R.string.wishlist_remove else R.string.wishlist_add,
                                ),
                                onToggleSaved = { onSave?.invoke(card) },
                                addLabel = addLabel,
                                adding = addingId == key,
                                onAdd = { onAdd?.invoke(card) },
                            )
                        }
                        // The last row keeps its column width instead of stretching its tiles.
                        repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        }
    }
}

/**
 * «كوبونات ليك» (`catalog_home_screen.dart:697-747`): a 84-high row of 220-wide coupon tiles, hidden entirely when the
 * list is empty. The tile is `surface` with a 1pt `primary` border at 40%, `card` corners and `sm` padding; the code is
 * `bodyStrong` at w800 in `primaryDark` with 1pt of letter spacing and an LTR direction, and the headline under it is
 * `secondary` in `textSecondary`.
 */
@Composable
fun CouponsRail(coupons: List<PublicCoupon>, help: String? = null) {
    if (coupons.isEmpty()) return
    Column {
        SectionHeaderRow(help = help) {
            AzmnSectionHeader(
                title = stringResource(R.string.available_coupons),
                icon = AzmnIcons.LocalOfferOutlined,
                modifier = Modifier.weight(1f).padding(start = AzmnSpacing.screen),
            )
        }
        LazyRow(
            modifier = Modifier.height(84.dp),
            contentPadding = PaddingValues(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            items(coupons, key = { it.code }) { coupon -> CouponTile(coupon) }
        }
    }
}

@Composable
private fun CouponTile(coupon: PublicCoupon) {
    val shape = RoundedCornerShape(AzmnRadii.card)
    Column(
        modifier = Modifier
            .width(220.dp)
            .fillMaxHeight()
            .clip(shape)
            .background(AzmnColors.surface)
            .border(1.dp, AzmnColors.primary.copy(alpha = 0.4f), shape)
            .padding(AzmnSpacing.sm),
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = coupon.code,
            style = AzmnType.bodyStrong.toTextStyle().copy(
                color = AzmnColors.primaryDark,
                fontWeight = FontWeight.W800,
                letterSpacing = 1.sp,
                // Flutter's `textDirection: TextDirection.ltr` on the coupon code: a code stays left to right inside
                // Arabic text. `Text` has no such parameter, so the style carries it.
                textDirection = TextDirection.Ltr,
            ),
        )
        Spacer(Modifier.height(AzmnSpacing.xxs))
        Text(
            text = couponHeadline(coupon),
            style = AzmnType.secondary.toTextStyle(),
            color = AzmnColors.textSecondary,
        )
    }
}

/** Flutter builds this line as `discount` plus a percent or a money amount (`:708-712`). The percent is a double in
 * Flutter, so 1500 bps renders as `15.0%` there and is kept as it is here. */
@Composable
private fun couponHeadline(coupon: PublicCoupon): String = when (coupon.type.value) {
    "PERCENT" -> stringResource(R.string.discount) + " " + ((coupon.percentBps ?: 0) / 100.0).toString() + "%"
    "FIXED" -> stringResource(R.string.discount) + " " + AzmnMoney.egp(coupon.fixedPiastres ?: 0)
    else -> stringResource(R.string.free_shipping)
}

/**
 * Flutter's `_HeroCarousel` (`catalog_home_screen.dart:427-465`): a 380-high pager at `viewportFraction: 0.82`, the
 * first eight products, each page padded `screen` on the leading side and `xs` on the other three, then the dots.
 */
@Composable
fun HeroCarousel(
    items: List<ProductCard>,
    onOpen: (String) -> Unit,
    savedIds: Set<String>,
    onSave: (ProductCard) -> Unit,
) {
    val shown = items.take(8)
    if (shown.isEmpty()) return
    val state = rememberPagerState(pageCount = { shown.size })
    Column {
        BoxWithConstraints {
            HorizontalPager(
                state = state,
                modifier = Modifier.height(380.dp),
                pageSize = PageSize.Fixed(maxWidth * 0.82f),
            ) { page ->
                HeroCard(
                    product = shown[page],
                    onOpen = onOpen,
                    saved = savedIds.contains(shown[page].id.toString()),
                    onSave = { onSave(shown[page]) },
                    modifier = Modifier.padding(
                        start = AzmnSpacing.screen,
                        end = AzmnSpacing.xs,
                        top = AzmnSpacing.xs,
                        bottom = AzmnSpacing.xs,
                    ),
                )
            }
        }
        Spacer(Modifier.height(AzmnSpacing.xs))
        HeroDots(count = shown.size, index = state.currentPage)
    }
}

/** Flutter's `_HeroCard` (`:489-560`): the photo under a scrim from 45% down, the discount badge top-leading in
 * `promoRed`, and the title over the price at the bottom, all on `onPrimary` because they sit on the scrim. */
@Composable
private fun HeroCard(
    product: ProductCard,
    onOpen: (String) -> Unit,
    saved: Boolean,
    onSave: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val price = product.minPricePiastres
    val compareAt = product.compareAtPricePiastres
    val percent = if (price != null && compareAt != null && compareAt > price) {
        ((compareAt - price).toDouble() / compareAt * 100).roundToInt()
    } else {
        null
    }
    Box(
        modifier = modifier
            .fillMaxSize()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.subtle)
            .clickable { onOpen(product.slug) },
    ) {
        AsyncImage(
            model = product.imageUrl,
            contentDescription = null,
            modifier = Modifier.fillMaxSize(),
            contentScale = ContentScale.Crop,
        )
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(
                    colorStops = arrayOf(0.45f to AzmnColors.imageScrimTop, 1f to AzmnColors.imageScrimBottom),
                ),
            ),
        )
        if (percent != null) {
            Text(
                // `discount_percent_label` is `%1$d` (`scripts/native/generate-native-l10n.ts:148`, from the `int` placeholder in
                // `app_ar.arb:1672-1678`), so it takes the Int itself, not `percent.toString()`.
                text = stringResource(R.string.discount_percent_label, percent),
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .padding(AzmnSpacing.sm)
                    .clip(RoundedCornerShape(AzmnRadii.small))
                    .background(AzmnColors.promoRed)
                    .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xxs),
                style = AzmnType.bodyStrong.toTextStyle().copy(
                    color = AzmnColors.onPrimary,
                    fontWeight = FontWeight.W800,
                ),
            )
        }
        // Flutter puts the heart top-trailing at `sm` (`:534-543`), over the scrim and clear of the badge.
        AzmnSaveButton(
            saved = saved,
            label = stringResource(if (saved) R.string.wishlist_remove else R.string.wishlist_add),
            onToggle = onSave,
            modifier = Modifier.align(Alignment.TopEnd).padding(AzmnSpacing.sm),
        )
        Column(Modifier.align(Alignment.BottomStart).padding(AzmnSpacing.md)) {
            Text(
                text = product.titleAr,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                style = AzmnType.cardTitle.toTextStyle().copy(
                    color = AzmnColors.onPrimary,
                    fontWeight = FontWeight.W800,
                ),
            )
            Spacer(Modifier.height(AzmnSpacing.xxs))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                Text(
                    text = AzmnMoney.egp(price),
                    style = AzmnType.price.toTextStyle().copy(
                        color = AzmnColors.onPrimary,
                        fontWeight = FontWeight.W800,
                    ),
                )
                if (percent != null) {
                    Text(
                        text = AzmnMoney.egp(compareAt),
                        style = AzmnType.secondary.toTextStyle().copy(
                            color = AzmnColors.onPrimary.copy(alpha = 0.75f),
                            textDecoration = TextDecoration.LineThrough,
                        ),
                    )
                }
            }
        }
    }
}

/** Flutter's `_Dots` (`:467-487`): 6 high, the current one 18 wide, `sunburstText` against `disabled`, `fast` motion. */
@Composable
private fun HeroDots(count: Int, index: Int) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        repeat(count) { i ->
            val active = i == index
            val width by animateDpAsState(
                targetValue = if (active) 18.dp else 6.dp,
                animationSpec = tween(durationMillis = 150),
                label = "heroDot",
            )
            Box(
                Modifier
                    .padding(horizontal = 2.dp)
                    .height(6.dp)
                    .width(width)
                    .clip(RoundedCornerShape(3.dp))
                    .background(if (active) AzmnColors.sunburstText else AzmnColors.disabled),
            )
        }
    }
}

/**
 * «عروض اليوم» (`catalog_home_screen.dart:749-771`): a 240-high row of 160-wide deal cards, hidden entirely when the
 * list is empty. The card is Flutter's `_FlashDealCard` (`:772-835`): `card` corners, `EdmnShadows.card`, a 1.35 cover
 * image, the title in `bodyStrong` at w700, the deal price in `price`/`error` over the struck original, a 5-high
 * `accent` bar on `warmBackground`, then the sold count and the countdown.
 */
@Composable
fun FlashDealsRail(deals: List<FlashDealCard>, help: String? = null, onOpen: (String) -> Unit) {
    if (deals.isEmpty()) return
    Column {
        SectionHeaderRow(help = help) {
            AzmnSectionHeader(
                title = stringResource(R.string.todays_deals),
                icon = AzmnIcons.BoltOutlined,
                modifier = Modifier.weight(1f).padding(start = AzmnSpacing.screen),
            )
        }
        LazyRow(
            modifier = Modifier.height(240.dp),
            contentPadding = PaddingValues(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            items(deals, key = { it.dealId.toString() }) { deal -> FlashDealTile(deal, onOpen) }
        }
    }
}

@Composable
private fun FlashDealTile(deal: FlashDealCard, onOpen: (String) -> Unit) {
    val shape = RoundedCornerShape(AzmnRadii.card)
    Column(
        modifier = Modifier
            .width(160.dp)
            .fillMaxHeight()
            .azmnCardShadow(radius = AzmnRadii.card)
            .clip(shape)
            .background(AzmnColors.surface)
            .clickable { onOpen(deal.productSlug) },
    ) {
        AsyncImage(
            model = deal.imageUrl,
            contentDescription = null,
            modifier = Modifier.fillMaxWidth().aspectRatio(1.35f),
            contentScale = ContentScale.Crop,
        )
        Column(Modifier.padding(AzmnSpacing.xs)) {
            Text(
                text = deal.titleAr,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = AzmnType.bodyStrong.toTextStyle().copy(color = AzmnColors.textPrimary, fontWeight = FontWeight.W700),
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                AzmnPrice(deal.dealPricePiastres, color = AzmnColors.error)
                if (deal.originalPricePiastres > deal.dealPricePiastres) {
                    Spacer(Modifier.width(AzmnSpacing.xxs))
                    Text(
                        text = AzmnMoney.egp(deal.originalPricePiastres),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        style = AzmnType.secondary.toTextStyle().copy(
                            color = AzmnColors.textSecondary,
                            textDecoration = TextDecoration.LineThrough,
                        ),
                    )
                }
            }
            Spacer(Modifier.height(AzmnSpacing.xxs))
            val progress = if (deal.quantityTotal > 0) {
                (deal.quantitySold.toFloat() / deal.quantityTotal).coerceIn(0f, 1f)
            } else {
                0f
            }
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(5.dp)
                    .clip(RoundedCornerShape(AzmnRadii.small))
                    .background(AzmnColors.warmBackground),
            ) {
                Box(Modifier.fillMaxWidth(progress).fillMaxHeight().background(AzmnColors.accent))
            }
            Spacer(Modifier.height(AzmnSpacing.xxs))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(
                    text = stringResource(
                        R.string.flash_sold_of,
                        deal.quantitySold.toString(),
                        deal.quantityTotal.toString(),
                    ),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
                FlashDealCountdown(deal.endsAt)
            }
        }
    }
}

/** Flutter's `_Countdown` (`:836-864`): ticks every 30 seconds, shows days past 24 hours, hours past one, otherwise
 * minutes plus one, and draws nothing once the deal has ended. */
@Composable
private fun FlashDealCountdown(endsAt: OffsetDateTime) {
    var now by remember { mutableStateOf(OffsetDateTime.now()) }
    LaunchedEffect(endsAt) {
        while (true) {
            delay(30_000)
            now = OffsetDateTime.now()
        }
    }
    val left = Duration.between(now, endsAt)
    if (left.isNegative) return
    val amount = when {
        left.toHours() >= 24 -> left.toDays().toString() + " " + stringResource(R.string.days_short)
        left.toHours() >= 1 -> left.toHours().toString() + " " + stringResource(R.string.hours_short)
        else -> (left.toMinutes() + 1).toString() + " " + stringResource(R.string.minutes_short)
    }
    Text(
        text = stringResource(R.string.flash_ends_in, amount),
        style = AzmnType.caption.toTextStyle().copy(fontWeight = FontWeight.W700),
        color = AzmnColors.error,
    )
}

@Composable
fun SmallGap() = Spacer(Modifier.height(AzmnSpacing.sm))

@Composable
fun ScreenTitle(text: String, modifier: Modifier = Modifier, help: String? = null) {
    if (help == null) {
        Text(
            text = text,
            style = MaterialTheme.typography.titleLarge,
            color = AzmnColors.textPrimary,
            modifier = modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
        )
    } else {
        // HELP-01: the title and its «؟», which explains the screen in plain words.
        Row(
            // Not full width: the title often shares a row with a back button or actions, and must leave them room.
            modifier = modifier.padding(start = AzmnSpacing.screen, end = AzmnSpacing.xs),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = text,
                style = MaterialTheme.typography.titleLarge,
                color = AzmnColors.textPrimary,
                modifier = Modifier.weight(1f, fill = false).padding(vertical = AzmnSpacing.xs),
            )
            AzmnHelpButton(help)
        }
    }
}

@Composable
fun RowSpace(content: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = AzmnSpacing.screen), verticalAlignment = Alignment.CenterVertically) {
        content()
    }
}
