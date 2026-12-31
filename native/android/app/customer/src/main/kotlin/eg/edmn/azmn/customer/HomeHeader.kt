package eg.edmn.azmn.customer

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.azmnCardShadow
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.addresses
import eg.edmn.azmn.core.network.governorates
import kotlinx.coroutines.delay
import kotlin.math.cos
import kotlin.math.sin

/**
 * `EdmnSunburstBackground` (`packages/edmn_design/lib/src/components/sunburst.dart`): a radial gradient whose centre
 * sits above the top edge, plus nine white wedges fanning out of a point higher still. Every number is Flutter's:
 * `Alignment(0, -1.6)` puts the centre at y = -0.3 of the box, `radius: 1.8` is 1.8 of the shorter side, the stops are
 * 0 / 0.55 / 1, and each wedge runs from `(w/2, -0.6h)` at `pi*(i/18)*1.15 - pi*0.075` to
 * `pi*((i+0.7)/18)*1.15 - pi*0.075`, three heights long.
 */
@Composable
fun AzmnSunburstBackground(modifier: Modifier = Modifier) {
    val stops = arrayOf(
        0f to AzmnColors.sunburstCore,
        0.55f to AzmnColors.sunburst,
        1f to AzmnColors.sunburstDeep,
    )
    Box(
        modifier.drawBehind {
            drawRect(
                Brush.radialGradient(
                    *stops,
                    center = Offset(size.width / 2f, -0.3f * size.height),
                    radius = 1.8f * minOf(size.width, size.height),
                    tileMode = TileMode.Clamp,
                )
            )
        }
    ) {
        Canvas(Modifier.matchParentSize()) {
            val origin = Offset(size.width / 2f, -0.6f * size.height)
            val reach = size.height * 3f
            val rays = 18
            var index = 0
            while (index < rays) {
                val first = Math.PI * (index.toDouble() / rays) * 1.15 - Math.PI * 0.075
                val second = Math.PI * ((index + 0.7) / rays) * 1.15 - Math.PI * 0.075
                val wedge = Path().apply {
                    moveTo(origin.x, origin.y)
                    lineTo(origin.x + (cos(first) * reach).toFloat(), origin.y + (sin(first) * reach).toFloat())
                    lineTo(origin.x + (cos(second) * reach).toFloat(), origin.y + (sin(second) * reach).toFloat())
                    close()
                }
                drawPath(wedge, AzmnColors.rayOverlay)
                index += 2
            }
        }
    }
}

/**
 * The guest's governorate, kept on the device the way Flutter's `quickLocationProvider` keeps it. It is not a secret, so
 * it sits in `SharedPreferences` beside the app's other preferences (`AppLanguage` stores its language the same way).
 */
data class QuickGovernorate(val id: Int, val name: String) {
    companion object {
        private const val PREFS = "azmn.quicklocation"
        private const val ID_KEY = "edmn.customer.pref.quickGovernorate.id"
        private const val NAME_KEY = "edmn.customer.pref.quickGovernorate.name"

        fun read(context: android.content.Context): QuickGovernorate? {
            val base = context.applicationContext
            val prefs = base.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
            val id = prefs.getInt(ID_KEY, -1)
            if (id < 0) return null
            return QuickGovernorate(id, prefs.getString(NAME_KEY, "") ?: "")
        }

        fun save(context: android.content.Context, governorate: QuickGovernorate) {
            val base = context.applicationContext
            base.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE).edit()
                .putInt(ID_KEY, governorate.id)
                .putString(NAME_KEY, governorate.name)
                .apply()
        }
    }
}

/**
 * The pinned home header: Flutter's `_SunburstHeader`. The sunburst runs under the status bar and the column inside it
 * holds the delivery pill, the account button, the wishlist button and the search pill, in that order.
 */
@Composable
fun HomeHeader(state: AppState, nav: AzmnNavigator) {
    val context = LocalContext.current
    val signedIn = state.session != null
    // Flutter shows `label ?? homeLabel` for an address saved without one.
    val homeLabel = stringResource(R.string.home_label)
    var defaultTitle by remember(signedIn) { mutableStateOf<String?>(null) }
    var quick by remember { mutableStateOf(QuickGovernorate.read(context)) }
    var picking by remember { mutableStateOf(false) }
    // The governorates are fetched with the header, not when the sheet opens: the sheet then opens with its list
    // already drawn. Loaded inside the sheet, the list sometimes never replaced the loading rows on the CI emulator
    // although the server had answered (runs 52302149064, 52311610600, 52503749794). The sheet still loads it, with
    // its retry, if this one has not come back.
    var governorates by remember { mutableStateOf<List<Pair<Int, String>>?>(null) }
    LaunchedEffect(Unit) {
        governorates = loadGovernorates(state)
    }

    LaunchedEffect(signedIn) {
        defaultTitle = if (!signedIn) {
            null
        } else {
            runCatching {
                val items = state.api.addresses().items
                val current = items.firstOrNull { it.isDefault } ?: items.firstOrNull()
                current?.let { "${it.label ?: homeLabel} - ${it.street}" }
            }.getOrNull()
        }
    }

    Box(Modifier.fillMaxWidth()) {
        AzmnSunburstBackground(Modifier.matchParentSize())
        Column(
            Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(
                    start = AzmnSpacing.screen,
                    end = AzmnSpacing.screen,
                    top = AzmnSpacing.xs,
                    bottom = AzmnSpacing.md,
                ),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LocationPill(
                    title = defaultTitle ?: quick?.name?.takeIf { it.isNotEmpty() }
                        ?: stringResource(R.string.select_governorate),
                    modifier = Modifier.weight(1f),
                    onTap = {
                        if (signedIn) nav.push(Route.Feature("account", "addresses")) else picking = true
                    },
                )
                // The account button had no label, so TalkBack read it as an unnamed button.
                CircleIcon(AzmnIcons.PersonOutlineRounded, AzmnColors.primary, label = stringResource(R.string.account)) {
                    nav.push(Route.Account)
                }
                // CART-TOP-01: the cart left the bottom bar and sits beside the account button, with its count.
                CircleIcon(
                    AzmnIcons.CartRounded,
                    AzmnColors.primary,
                    badge = state.cart.cart?.itemCount ?: 0,
                    label = stringResource(R.string.cart_title),
                ) {
                    if (signedIn) nav.push(Route.Feature("cart", "root")) else nav.push(Route.Login)
                }
                // CART-TOP-01: the wishlist lives inside the cart now, as its second tab.
            }
            HomeSearchPill { nav.push(Route.Search("")) }
        }
    }

    if (picking) {
        GovernorateSheet(
            state = state,
            preloaded = governorates,
            onPick = { chosen ->
                QuickGovernorate.save(context, chosen)
                quick = chosen
                picking = false
            },
            onDismiss = { picking = false },
        )
    }
}

/** The governorates as (id, name in the app's language), or null when they could not be loaded. */
private suspend fun loadGovernorates(state: AppState): List<Pair<Int, String>>? =
    try {
        state.api.governorates(state.installationId()).items
            .map { it.id to eg.edmn.azmn.core.design.AzmnLocale.pick(it.nameAr, it.nameEn) }
    } catch (cancelled: kotlinx.coroutines.CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        null
    }

@Composable
private fun LocationPill(title: String, modifier: Modifier = Modifier, onTap: () -> Unit) {
    Row(
        modifier
            .height(44.dp)
            .azmnCardShadow()
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(AzmnColors.surface)
            .clickable { onTap() }
            .padding(horizontal = AzmnSpacing.sm),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
    ) {
        Glyph(AzmnIcons.HomeRounded, AzmnSizes.icon, AzmnColors.sunburstText)
        Text(
            text = title,
            // The brand face, not the icon font: in the icon font English came out as its first letter only ("C" for
            // "Choose governorate") and Arabic fell back to the system face.
            style = TextStyle(fontFamily = eg.edmn.azmn.core.design.AzmnCairo, fontSize = 12.sp, fontWeight = FontWeight.W700),
            color = AzmnColors.sunburstText,
            maxLines = 1,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
        )
        Glyph(AzmnIcons.KeyboardArrowDownRounded, AzmnSizes.iconSm, AzmnColors.sunburstText)
    }
}

@Composable
private fun CircleIcon(
    codepoint: Int,
    tint: androidx.compose.ui.graphics.Color,
    badge: Int = 0,
    label: String? = null,
    onTap: () -> Unit,
) {
    Box(contentAlignment = Alignment.TopEnd) {
        Box(
            Modifier
                .size(48.dp)
                .azmnCardShadow()
                .clip(CircleShape)
                .background(AzmnColors.surface)
                .clickable { onTap() }
                .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier),
            contentAlignment = Alignment.Center,
        ) {
            Glyph(codepoint, AzmnSizes.icon, tint)
        }
        if (badge > 0) {
            Box(
                Modifier
                    .size(20.dp)
                    .clip(CircleShape)
                    .background(AzmnColors.brandRed),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = if (badge > 99) "99+" else badge.toString(),
                    style = TextStyle(color = androidx.compose.ui.graphics.Color.White, fontSize = 10.sp),
                )
            }
        }
    }
}

@Composable
private fun Glyph(codepoint: Int, size: androidx.compose.ui.unit.Dp, color: androidx.compose.ui.graphics.Color) {
    Text(
        text = AzmnIcons.glyph(codepoint),
        style = TextStyle(
            fontFamily = AzmnIcons.fontFamily,
            fontSize = with(androidx.compose.ui.platform.LocalDensity.current) { size.toSp() },
            color = color,
        ),
    )
}

/**
 * The white search pill: a search icon and a hint that cycles through four example searches every 2.8 seconds, as
 * Flutter's `_SearchPill` does with its `Timer.periodic`.
 */
@Composable
private fun HomeSearchPill(onTap: () -> Unit) {
    val hints = listOf(
        R.string.search_hint_phones,
        R.string.search_hint_watches,
        R.string.search_hint_consoles,
        R.string.search_hint_appliances,
    )
    var index by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(2_800)
            index += 1
        }
    }
    Row(
        Modifier
            .fillMaxWidth()
            .height(48.dp)
            .azmnCardShadow()
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(AzmnColors.surface)
            .clickable { onTap() }
            .padding(horizontal = AzmnSpacing.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Glyph(AzmnIcons.SearchRounded, AzmnSizes.icon, AzmnColors.textSecondary)
        Spacer(Modifier.width(AzmnSpacing.xs))
        Text(
            text = stringResource(hints[index % hints.size]),
            style = AzmnType.body.toTextStyle(),
            color = AzmnColors.textSecondary,
            maxLines = 1,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
        )
    }
}

/**
 * Flutter's `_DealBanner`: a brand message, not data, on the header gradient with the emblem at 70 on the trailing side.
 */
@Composable
fun HomeDealBanner(modifier: Modifier = Modifier, onTap: () -> Unit) {
    val rightToLeft = androidx.compose.ui.platform.LocalLayoutDirection.current ==
        androidx.compose.ui.unit.LayoutDirection.Rtl
    Box(
        modifier
            .fillMaxWidth()
            .padding(horizontal = AzmnSpacing.screen)
            .heightIn(min = 150.dp)
            .azmnCardShadow(radius = AzmnRadii.card)
            .clip(RoundedCornerShape(AzmnRadii.card))
            .drawBehind {
                drawRect(
                    Brush.linearGradient(
                        colors = listOf(AzmnColors.primaryDeep, AzmnColors.primaryDark, AzmnColors.primary),
                        start = if (rightToLeft) Offset(size.width, 0f) else Offset.Zero,
                        end = if (rightToLeft) Offset(0f, size.height) else Offset(size.width, size.height),
                    )
                )
            }
            .clickable { onTap() }
            .padding(AzmnSpacing.md),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(
                Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                Text(
                    text = stringResource(R.string.protected_deal_banner_title),
                    style = AzmnType.section.toTextStyle().copy(fontWeight = FontWeight.W800),
                    color = AzmnColors.onAccent,
                    modifier = Modifier
                        .clip(RoundedCornerShape(AzmnRadii.small))
                        .background(AzmnColors.accent)
                        .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xxs),
                )
                Text(
                    text = stringResource(R.string.protected_deal_banner_body),
                    style = AzmnType.bodyStrong.toTextStyle(),
                    color = AzmnColors.onPrimary,
                )
                Row(
                    Modifier
                        .clip(RoundedCornerShape(AzmnRadii.chip))
                        .background(AzmnColors.surface)
                        .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xxs),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = stringResource(R.string.shop_now),
                        style = AzmnType.secondary.toTextStyle().copy(fontWeight = FontWeight.W800),
                        color = AzmnColors.primaryDark,
                    )
                    // `chevron_right` declares matchTextDirection, so Flutter mirrors it in Arabic.
                    Box(
                        Modifier
                            .size(AzmnSizes.iconSm)
                            .graphicsLayer { scaleX = if (rightToLeft) -1f else 1f }
                    ) {
                        Glyph(AzmnIcons.ChevronRightRounded, AzmnSizes.iconSm, AzmnColors.primaryDark)
                    }
                }
            }
            AzmnLogo(variant = AzmnLogoVariant.Emblem, height = 70.dp)
        }
    }
}

/** The governorate list the guest picks from: the same 27 names the address form and the shipping price use. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun GovernorateSheet(
    state: AppState,
    preloaded: List<Pair<Int, String>>?,
    onPick: (QuickGovernorate) -> Unit,
    onDismiss: () -> Unit,
) {
    var fetched by remember { mutableStateOf<List<Pair<Int, String>>?>(null) }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableStateOf(0) }
    val rows = fetched ?: preloaded

    // A failed load used to leave an empty sheet with no way to try again; it now says so and offers the retry.
    LaunchedEffect(attempt) {
        if (attempt == 0 && preloaded != null) return@LaunchedEffect
        failed = false
        val loaded = loadGovernorates(state)
        if (loaded == null) failed = rows == null else fetched = loaded
    }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Text(
            text = stringResource(R.string.select_governorate),
            style = AzmnType.headerTitle.toTextStyle(),
            color = AzmnColors.primaryDark,
            modifier = Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.sm),
        )
        val list = rows
        if (failed) {
            eg.edmn.azmn.core.design.AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(R.string.error_network),
                actionLabel = stringResource(R.string.retry),
                onAction = { attempt += 1 },
            )
        } else if (list == null) {
            Box(Modifier.fillMaxWidth().padding(AzmnSpacing.md), contentAlignment = Alignment.Center) {
                eg.edmn.azmn.core.design.AzmnLoading()
            }
        } else {
            LazyColumn(Modifier.fillMaxWidth(), contentPadding = PaddingValues(bottom = AzmnSpacing.md)) {
                items(list.size) { position ->
                    val (id, name) = list[position]
                    Text(
                        text = name,
                        style = AzmnType.body.toTextStyle(),
                        color = AzmnColors.textPrimary,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onPick(QuickGovernorate(id, name)) }
                            .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.sm),
                    )
                }
            }
        }
    }
}
