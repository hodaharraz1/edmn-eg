package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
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
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.MyBlocksItemsInner
import eg.edmn.azmn.core.network.api.models.ProductCard
import eg.edmn.azmn.core.network.api.models.PublicCoupon
import eg.edmn.azmn.core.network.blocks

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
