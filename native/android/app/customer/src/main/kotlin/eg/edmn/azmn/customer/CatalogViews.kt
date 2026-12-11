package eg.edmn.azmn.customer

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnPrice
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSaveButton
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

/** A remote image that fills its box. A missing url draws the tile colour, never a broken-image icon. */
@Composable
fun RemoteImage(url: String?, modifier: Modifier = Modifier, contentDescription: String? = null) {
    if (url.isNullOrBlank()) {
        Box(modifier.background(AzmnColors.subtle))
    } else {
        AsyncImage(model = url, contentDescription = contentDescription, modifier = modifier, contentScale = ContentScale.Crop)
    }
}

/** The product tile used by every list and rail: photo, title, price, store and stock. */
@Composable
fun ProductTile(card: ProductCard, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .clickable(onClick = onClick),
    ) {
        RemoteImage(
            url = card.imageUrl,
            contentDescription = card.titleAr,
            modifier = Modifier.fillMaxWidth().aspectRatio(1f),
        )
        Column(Modifier.padding(AzmnSpacing.xs), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            Text(
                text = card.titleAr,
                style = AzmnType.cardTitle.toTextStyle(),
                color = AzmnColors.textPrimary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            AzmnPrice(card.minPricePiastres)
            val compare = card.compareAtPricePiastres
            if (compare != null && compare > (card.minPricePiastres ?: 0)) {
                Text(
                    text = eg.edmn.azmn.core.design.AzmnMoney.egp(compare),
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.textSecondary,
                    textDecoration = androidx.compose.ui.text.style.TextDecoration.LineThrough,
                )
            }
            Text(
                text = card.store.name,
                style = AzmnType.secondary.toTextStyle(),
                color = AzmnColors.textSecondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!card.inStock) {
                Text(
                    text = stringResource(R.string.out_of_stock),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.error,
                )
            }
        }
    }
}

/** A horizontal rail of product tiles with its section header. Nothing is drawn for an empty list. */
@Composable
fun ProductRail(
    title: String,
    items: List<ProductCard>,
    onOpen: (ProductCard) -> Unit,
    onSeeAll: (() -> Unit)? = null,
    icon: Int? = null,
) {
    if (items.isEmpty()) return
    Column {
        eg.edmn.azmn.core.design.AzmnSectionHeader(
            title = title,
            icon = icon,
            modifier = Modifier.padding(horizontal = AzmnSpacing.screen),
            actionLabel = if (onSeeAll != null) stringResource(R.string.see_all) else null,
            onAction = onSeeAll,
        )
        LazyRow(
            contentPadding = PaddingValues(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            items(items, key = { it.id.toString() }) { card ->
                ProductTile(card, onClick = { onOpen(card) }, modifier = Modifier.width(160.dp))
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
fun CouponsRail(coupons: List<PublicCoupon>) {
    if (coupons.isEmpty()) return
    Column {
        AzmnSectionHeader(
            title = stringResource(R.string.available_coupons),
            icon = AzmnIcons.LocalOfferOutlined,
            modifier = Modifier.padding(horizontal = AzmnSpacing.screen),
        )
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
            ),
            textDirection = TextDirection.Ltr,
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
                text = stringResource(R.string.discount_percent_label, percent.toString()),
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
fun FlashDealsRail(deals: List<FlashDealCard>, onOpen: (String) -> Unit) {
    if (deals.isEmpty()) return
    Column {
        AzmnSectionHeader(
            title = stringResource(R.string.todays_deals),
            icon = AzmnIcons.BoltOutlined,
            modifier = Modifier.padding(horizontal = AzmnSpacing.screen),
        )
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
private fun FlashDealCountdown(endsAt: String) {
    var now by remember { mutableStateOf(OffsetDateTime.now()) }
    LaunchedEffect(endsAt) {
        while (true) {
            delay(30_000)
            now = OffsetDateTime.now()
        }
    }
    val end = remember(endsAt) { runCatching { OffsetDateTime.parse(endsAt) }.getOrNull() } ?: return
    val left = Duration.between(now, end)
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
fun ScreenTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        style = MaterialTheme.typography.titleLarge,
        color = AzmnColors.textPrimary,
        modifier = modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
    )
}

@Composable
fun RowSpace(content: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = AzmnSpacing.screen), verticalAlignment = Alignment.CenterVertically) {
        content()
    }
}
