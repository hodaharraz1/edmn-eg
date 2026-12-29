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
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnIconGlyph
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.azmnCardShadow
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.ProductQuery
import eg.edmn.azmn.core.network.api.apis.CatalogApi
import eg.edmn.azmn.core.network.api.models.Category
import eg.edmn.azmn.core.network.api.models.FlashDealCard
import eg.edmn.azmn.core.network.api.models.ProductCard
import eg.edmn.azmn.core.network.api.models.PublicCoupon
import eg.edmn.azmn.core.network.categories
import eg.edmn.azmn.core.network.flashDeals
import eg.edmn.azmn.core.network.publicCoupons
import eg.edmn.azmn.core.network.recentlyViewedItems
import eg.edmn.azmn.core.network.searchProducts
import java.util.UUID
import kotlinx.coroutines.launch

/** Flutter's `EdmnSearchBar` (`controls.dart:211-289`): one pill with the search icon inside, the hint as the
 * placeholder and a clear button once there is text. `subtle` fill, `field` radius 24. The version this replaces was a
 * bordered field with a separate "search" button next to it, which Flutter never draws. */
@Composable
fun SearchBar(
    initial: String,
    hint: String,
    onSubmit: (String) -> Unit,
    modifier: Modifier = Modifier,
    onChanged: ((String) -> Unit)? = null,
) {
    var text by remember(initial) { mutableStateOf(initial) }
    OutlinedTextField(
        value = text,
        onValueChange = {
            text = it
            onChanged?.invoke(it)
        },
        modifier = modifier.fillMaxWidth().padding(horizontal = AzmnSpacing.screen),
        singleLine = true,
        shape = RoundedCornerShape(AzmnRadii.field),
        placeholder = {
            Text(text = hint, style = AzmnType.body.toTextStyle(), color = AzmnColors.textSecondary, maxLines = 1)
        },
        textStyle = AzmnType.body.toTextStyle().copy(color = AzmnColors.textPrimary),
        leadingIcon = { AzmnIconGlyph(AzmnIcons.SearchRounded, AzmnSizes.icon, AzmnColors.textPrimary) },
        trailingIcon = if (text.isNotEmpty()) {
            {
                Box(Modifier.clickable { text = "" }) {
                    AzmnIconGlyph(AzmnIcons.CloseRounded, AzmnSizes.iconSm, AzmnColors.textSecondary)
                }
            }
        } else {
            null
        },
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { if (text.isNotBlank()) onSubmit(text.trim()) }),
        colors = OutlinedTextFieldDefaults.colors(
            // This Material3 has no single `containerColor` here: the fill is named per state, and Flutter's field is
            // `subtle` in all three.
            focusedContainerColor = AzmnColors.subtle,
            unfocusedContainerColor = AzmnColors.subtle,
            disabledContainerColor = AzmnColors.subtle,
            focusedBorderColor = AzmnColors.primary,
            unfocusedBorderColor = AzmnColors.border,
            cursorColor = AzmnColors.primary,
        ),
    )
}

/** Home: search, categories, then the featured and latest rails and recently viewed, all from the server order. */
@Composable
fun HomeScreen(state: AppState, nav: AzmnNavigator) {
    val installation = state.installationId()
    val (cats, catsRetry) = rememberLoad("cats", cacheKey = "catalog:categories") { state.api.categories(installation).items }
    val (featured, featuredRetry) = rememberLoad("featured", cacheKey = "catalog:featured") {
        state.api.searchProducts(
            ProductQuery(sort = CatalogApi.SortSearchProducts.recommended, pageSize = 10),
            installation,
        ).items
    }
    val (latest, latestRetry) = rememberLoad("latest", cacheKey = "catalog:latest") {
        state.api.searchProducts(
            ProductQuery(sort = CatalogApi.SortSearchProducts.newest, pageSize = 12),
            installation,
        ).items
    }
    val (viewed, _) = rememberLoad(state.session?.accessToken) {
        if (state.session == null) emptyList() else state.api.recentlyViewedItems().items
    }
    val (coupons, _) = rememberLoad<List<PublicCoupon>>("coupons", cacheKey = "catalog:coupons") { state.api.publicCoupons(installation).items }
    val (deals, _) = rememberLoad<List<FlashDealCard>>("deals") { state.api.flashDeals(installation).items }
    val blocked = rememberBlockedStoreSlugs(state)
    val scope = rememberCoroutineScope()
    // Flutter spins the add button on the card that is being added, and only on that one.
    var addingId by remember { mutableStateOf<String?>(null) }
    val onSave = productSaveAction(state, nav, scope)
    val onAdd = productAddAction(state, nav, scope) { addingId = it }

    Column(Modifier.fillMaxSize().background(AzmnColors.warmBackground)) {
        // The header is pinned: it stays put while the content scrolls, as in the Flutter home.
        HomeHeader(state, nav)
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(vertical = AzmnSpacing.md), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md)) {
            item {
                when (val c = cats.value) {
                    // CATEGORIES-TOP-01: the categories left the bottom bar and open the home page as a row of round
                    // photos under a header, with «كل الأقسام» at the end of the row and beside the header.
                    is Load.Ready -> Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        Row(
                            Modifier.fillMaxWidth().padding(horizontal = AzmnSpacing.screen),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = stringResource(R.string.home_categories_title),
                                style = AzmnType.cardTitle.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            // HELP-02: what the categories are for.
                            AzmnHelpButton(stringResource(R.string.home_categories_title_help))
                            Text(
                                text = stringResource(R.string.all_categories),
                                style = AzmnType.secondary.toTextStyle().copy(fontWeight = FontWeight.Bold),
                                color = AzmnColors.primary,
                                modifier = Modifier.clickable { nav.push(Route.Categories) }.padding(AzmnSpacing.xxs),
                            )
                        }
                        LazyRow(
                            contentPadding = PaddingValues(horizontal = AzmnSpacing.screen),
                            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                        ) {
                            items(c.value, key = { it.id.toString() }) { category ->
                                CategoryCircle(category, onClick = { nav.push(Route.Category(category.id.toString(), category.slug, eg.edmn.azmn.core.design.AzmnLocale.pick(category.nameAr, category.nameEn))) })
                            }
                            item(key = "all") { AllCategoriesCircle { nav.push(Route.Categories) } }
                        }
                    }
                    is Load.Failed -> AzmnMessageState(
                        title = stringResource(R.string.state_error_title),
                        body = stringResource(errorText(c.code)),
                        actionLabel = stringResource(R.string.retry),
                        onAction = catsRetry.again,
                    )
                    Load.Loading -> Box(Modifier.fillMaxWidth().padding(AzmnSpacing.md), contentAlignment = Alignment.Center) { AzmnLoading() }
                }
            }
            item {
                // Flutter puts the classifieds strip between the chips and the hero (`:59-60`).
                ClassifiedsStrip(help = stringResource(R.string.classifieds_help)) { nav.push(Route.Feature("classifieds", "root")) }
            }
            item {
                // Flutter draws the hero from the featured list right after the chips (`:60-70`).
                val f = featured.value
                if (f is Load.Ready) {
                    HeroCarousel(
                        items = f.value,
                        onOpen = { slug -> nav.push(Route.Product(slug)) },
                        savedIds = state.wishlist.ids,
                        onSave = { product ->
                            // Flutter's `toggleWishlist`: signed out the heart is a way into sign-in, not a write.
                            if (state.session == null) {
                                nav.push(Route.Login)
                            } else {
                                scope.launch { state.wishlist.toggle(product.id) }
                            }
                        },
                    )
                }
            }
            item {
                HomeDealBanner { nav.push(Route.Feature("deals", "root")) }
            }
            item {
                // Flutter puts the coupon row right after the deal banner and hides it when the list is empty (`:64`).
                val c = coupons.value
                if (c is Load.Ready) CouponsRail(c.value, help = stringResource(R.string.available_coupons_help))
            }
            item {
                // Then «عروض اليوم» (`:65`), also hidden when there is nothing to show.
                val d = deals.value
                if (d is Load.Ready) {
                    FlashDealsRail(d.value, help = stringResource(R.string.todays_deals_help)) { slug -> nav.push(Route.Product(slug)) }
                }
            }
            item {
                when (val f = featured.value) {
                    is Load.Ready -> ProductRail(
                        title = stringResource(R.string.featured_products),
                        help = stringResource(R.string.featured_products_help),
                        savedIds = state.wishlist.ids,
                        onSave = onSave,
                        addLabel = stringResource(R.string.add),
                        addingId = addingId,
                        onAdd = onAdd,
                        // `catalog_home_screen.dart:73` passes `Icons.diamond_outlined`.
                        icon = AzmnIcons.DiamondOutlined,
                        items = f.value.withoutBlockedStores(blocked),
                        onOpen = { nav.push(Route.Product(it.slug)) },
                        // Flutter's header action is `see all` to `/search` with no sort (`:70-76`).
                        onSeeAll = { nav.push(Route.Search("")) },
                    )
                    is Load.Failed -> AzmnMessageState(
                        title = stringResource(R.string.state_error_title),
                        actionLabel = stringResource(R.string.retry),
                        onAction = featuredRetry.again,
                    )
                    Load.Loading -> Unit
                }
            }
            item {
                // Flutter puts recently viewed between the featured rail and the latest header (`:88-89`).
                val v = viewed.value
                if (v is Load.Ready) {
                    ProductRail(
                        title = stringResource(R.string.recently_viewed_title),
                        savedIds = state.wishlist.ids,
                        onSave = onSave,
                        addLabel = stringResource(R.string.add),
                        addingId = addingId,
                        onAdd = onAdd,
                        // `recently_viewed.dart:135` passes `Icons.history_rounded`.
                        icon = AzmnIcons.HistoryRounded,
                        items = v.value.withoutBlockedStores(blocked),
                        onOpen = { nav.push(Route.Product(it.slug)) },
                        onSeeAll = { nav.push(Route.RecentlyViewed) },
                    )
                }
            }
            item {
                when (val l = latest.value) {
                    // Flutter draws the latest products as a grid, not a rail (`catalog_home_screen.dart:104-109`).
                    is Load.Ready -> ProductGridSection(
                        title = stringResource(R.string.latest_products),
                        help = stringResource(R.string.latest_products_help),
                        savedIds = state.wishlist.ids,
                        onSave = onSave,
                        addLabel = stringResource(R.string.add),
                        addingId = addingId,
                        onAdd = onAdd,
                        // `catalog_home_screen.dart:100` passes `Icons.new_releases_outlined`.
                        icon = AzmnIcons.NewReleasesOutlined,
                        items = l.value.withoutBlockedStores(blocked),
                        onOpen = { nav.push(Route.Product(it.slug)) },
                        // Flutter's header action is `see all` to `/search?sort=newest` (`:97-103`).
                        onSeeAll = { nav.push(Route.Search("", CatalogApi.SortSearchProducts.newest)) },
                    )
                    is Load.Failed -> AzmnMessageState(
                        title = stringResource(R.string.state_error_title),
                        actionLabel = stringResource(R.string.retry),
                        onAction = latestRetry.again,
                    )
                    Load.Loading -> Unit
                }
            }
        }
    }
}

/** One category on the home row: a round photo with a white ring, the name under it (CATEGORIES-TOP-01). */
@Composable
fun CategoryCircle(category: Category, onClick: () -> Unit) {
    Column(
        modifier = Modifier.width(72.dp).clip(RoundedCornerShape(AzmnRadii.card)).clickable(onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
    ) {
        CategoryPhoto(
            slug = category.slug,
            modifier = Modifier
                .size(68.dp)
                .azmnCardShadow(radius = 34.dp)
                .clip(CircleShape)
                .border(3.dp, AzmnColors.surface, CircleShape),
        )
        Text(
            text = eg.edmn.azmn.core.design.AzmnLocale.pick(category.nameAr, category.nameEn),
            style = AzmnType.caption.toTextStyle().copy(fontWeight = FontWeight.SemiBold),
            color = AzmnColors.textPrimary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
        )
    }
}

/** The last circle on the home row: every category, the same page as the header's «كل الأقسام». */
@Composable
private fun AllCategoriesCircle(onClick: () -> Unit) {
    Column(
        modifier = Modifier.width(72.dp).clip(RoundedCornerShape(AzmnRadii.card)).clickable(onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
    ) {
        Box(
            Modifier.size(68.dp).clip(CircleShape).background(AzmnColors.primaryLight),
            contentAlignment = Alignment.Center,
        ) {
            AzmnIconGlyph(AzmnIcons.GridViewRounded, AzmnSizes.icon, AzmnColors.primary)
        }
        Text(
            text = stringResource(R.string.all_categories),
            style = AzmnType.caption.toTextStyle().copy(fontWeight = FontWeight.SemiBold),
            color = AzmnColors.textPrimary,
            maxLines = 1,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
fun CategoryChip(category: Category, onClick: () -> Unit) {
    Text(
        text = eg.edmn.azmn.core.design.AzmnLocale.pick(category.nameAr, category.nameEn),
        style = AzmnType.bodyStrong.toTextStyle(),
        color = AzmnColors.textPrimary,
        modifier = Modifier
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(AzmnColors.primaryLight)
            .clickable(onClick = onClick)
            .padding(horizontal = AzmnSpacing.md, vertical = AzmnSpacing.xs),
    )
}

/** The category tab: every top-level category as a tile, three to a row like the Flutter grid. */
@Composable
fun CategoriesScreen(state: AppState, nav: AzmnNavigator) {
    val (cats, retry) = rememberLoad("cats", cacheKey = "catalog:categories") { state.api.categories(state.installationId()).items }
    Column(Modifier.fillMaxSize()) {
        // A pushed page now (CATEGORIES-TOP-01), so it carries its own back button.
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.categories), help = stringResource(R.string.categories_help))
        }
        LoadView(cats.value, retry) { list ->
            LazyVerticalGrid(
                columns = GridCells.Fixed(3),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                items(list, key = { it.id.toString() }) { category ->
                    Box(
                        Modifier
                            .aspectRatio(1f / 0.82f)
                            .clip(RoundedCornerShape(AzmnRadii.tile))
                            .background(AzmnColors.primaryLight)
                            .clickable { nav.push(Route.Category(category.id.toString(), category.slug, eg.edmn.azmn.core.design.AzmnLocale.pick(category.nameAr, category.nameEn))) }
                            .padding(AzmnSpacing.xs),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = eg.edmn.azmn.core.design.AzmnLocale.pick(category.nameAr, category.nameEn),
                            style = AzmnType.bodyStrong.toTextStyle(),
                            color = AzmnColors.textPrimary,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
            }
        }
    }
}

/**
 * Product list for a category, a search or a store. Pages are appended; a failed page keeps the ones already loaded and
 * offers a retry for the next one, which is what the Flutter list does.
 */
@Composable
fun ProductListScreen(
    state: AppState,
    nav: AzmnNavigator,
    title: String,
    // HELP-02: what the order and the filters on this list mean.
    help: String? = null,
    base: ProductQuery,
    searchable: Boolean = false,
    actions: (@Composable () -> Unit)? = null,
    banner: (@Composable () -> Unit)? = null,
) {
    val installation = state.installationId()
    val items = remember(base) { mutableStateListOf<ProductCard>() }
    var page by remember(base) { mutableStateOf(0) }
    var pages by remember(base) { mutableStateOf(1) }
    var failure by remember(base) { mutableStateOf<String?>(null) }
    var loading by remember(base) { mutableStateOf(false) }
    // The route can arrive with a sort already chosen, as Flutter's `/search?sort=newest` does.
    var sort by remember(base) { mutableStateOf(base.sort) }
    var condition by remember(base) { mutableStateOf<CatalogApi.ConditionSearchProducts?>(null) }
    var suggestion by remember(base) { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val blocked = rememberBlockedStoreSlugs(state)
    // The same heart and add button the rails carry, on the result grid.
    var addingId by remember { mutableStateOf<String?>(null) }
    val onSave = productSaveAction(state, nav, scope)
    val onAdd = productAddAction(state, nav, scope) { addingId = it }

    fun loadNext(reset: Boolean) {
        if (loading) return
        if (reset) {
            items.clear()
            page = 0
            pages = 1
        }
        if (page >= pages) return
        loading = true
        failure = null
        scope.launch {
            try {
                val response = state.api.searchProducts(
                    base.copy(page = page + 1, pageSize = 20, sort = sort, condition = condition),
                    installation,
                )
                items.addAll(response.items)
                page = response.page
                pages = response.pages
                suggestion = response.suggestion?.toString()
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                failure = refused.code
            } catch (_: Exception) {
                failure = "network"
            } finally {
                loading = false
            }
        }
    }

    LaunchedEffect(base, sort, condition) { loadNext(reset = true) }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(title, help = help)
            if (actions != null) {
                Spacer(Modifier.weight(1f))
                actions()
            }
        }
        if (banner != null) banner()
        if (searchable) {
            SearchBar(initial = base.q.orEmpty(), hint = stringResource(R.string.search_products_hint), onSubmit = { nav.push(Route.Search(it)) })
        }
        SortRow(
            sort = sort,
            onSort = { sort = it },
            condition = condition,
            onCondition = { condition = it },
        )
        val shown = items.withoutBlockedStores(blocked)
        if (shown.isEmpty() && !loading && failure == null) {
            AzmnMessageState(
                title = stringResource(R.string.no_products_title),
                body = stringResource(R.string.no_products_body),
            )
        } else {
            LazyVerticalGrid(
                columns = GridCells.Fixed(2),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                modifier = Modifier.fillMaxSize(),
            ) {
                items(shown, key = { it.id.toString() }) { card ->
                    val key = card.id.toString()
                    val saved = state.wishlist.ids.contains(key)
                    ProductTile(
                        card = card,
                        width = null,
                        onClick = { nav.push(Route.Product(card.slug)) },
                        saved = saved,
                        saveLabel = stringResource(if (saved) R.string.wishlist_remove else R.string.wishlist_add),
                        onToggleSaved = { onSave(card) },
                        addLabel = stringResource(R.string.add),
                        adding = addingId == key,
                        onAdd = { onAdd(card) },
                    )
                }
                item(span = { GridItemSpan(maxLineSpan) }) {
                    when {
                        loading -> Box(Modifier.fillMaxWidth().padding(AzmnSpacing.md), contentAlignment = Alignment.Center) { AzmnLoading() }
                        failure != null -> AzmnMessageState(
                            title = stringResource(R.string.state_error_title),
                            body = stringResource(errorText(failure)),
                            actionLabel = stringResource(R.string.retry),
                            onAction = { loadNext(reset = false) },
                        )
                        page < pages -> AzmnSecondaryButton(
                            label = stringResource(R.string.load_more),
                            onClick = { loadNext(reset = false) },
                        )
                        else -> Spacer(Modifier.height(AzmnSpacing.xl))
                    }
                }
            }
        }
    }
}

/** Sort and condition chips: the same options the Flutter list offers, sent to the server as they are. */
@Composable
private fun SortRow(
    sort: CatalogApi.SortSearchProducts?,
    onSort: (CatalogApi.SortSearchProducts?) -> Unit,
    condition: CatalogApi.ConditionSearchProducts?,
    onCondition: (CatalogApi.ConditionSearchProducts?) -> Unit,
) {
    val sorts = listOf(
        CatalogApi.SortSearchProducts.newest to R.string.sort_newest,
        CatalogApi.SortSearchProducts.price_asc to R.string.sort_price_asc,
        CatalogApi.SortSearchProducts.price_desc to R.string.sort_price_desc,
        CatalogApi.SortSearchProducts.top_rated to R.string.sort_rating,
    )
    LazyRow(
        contentPadding = PaddingValues(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
    ) {
        items(sorts) { (value, label) ->
            FilterPill(text = stringResource(label), selected = sort == value) { onSort(if (sort == value) null else value) }
        }
        item {
            FilterPill(text = stringResource(R.string.condition_new), selected = condition == CatalogApi.ConditionSearchProducts.NEW) {
                onCondition(if (condition == CatalogApi.ConditionSearchProducts.NEW) null else CatalogApi.ConditionSearchProducts.NEW)
            }
        }
        item {
            FilterPill(text = stringResource(R.string.condition_used), selected = condition == CatalogApi.ConditionSearchProducts.USED) {
                onCondition(if (condition == CatalogApi.ConditionSearchProducts.USED) null else CatalogApi.ConditionSearchProducts.USED)
            }
        }
    }
}

@Composable
private fun FilterPill(text: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        text = text,
        style = AzmnType.secondary.toTextStyle(),
        color = if (selected) AzmnColors.onPrimary else AzmnColors.textPrimary,
        modifier = Modifier
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(if (selected) AzmnColors.primary else AzmnColors.subtle)
            .clickable(onClick = onClick)
            .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xxs),
    )
}

/** Category tab entry: a list scoped to one category. The id is the server's UUID, parsed once here. */
@Composable
fun CategoryScreen(state: AppState, nav: AzmnNavigator, route: Route.Category) {
    val id = remember(route.id) { runCatching { UUID.fromString(route.id) }.getOrNull() }
    ProductListScreen(
        state, nav,
        title = route.name,
        help = stringResource(R.string.search_results_help),
        base = ProductQuery(categoryId = id),
    )
}

@Composable
fun RecentlyViewedScreen(state: AppState, nav: AzmnNavigator) {
    val (viewed, retry) = rememberLoad("viewed") { state.api.recentlyViewedItems().items }
    val blocked = rememberBlockedStoreSlugs(state)
    val scope = rememberCoroutineScope()
    var addingId by remember { mutableStateOf<String?>(null) }
    val onSave = productSaveAction(state, nav, scope)
    val onAdd = productAddAction(state, nav, scope) { addingId = it }
    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.recently_viewed_title), help = stringResource(R.string.recently_viewed_title_help))
        }
        LoadView(viewed.value, retry) { list ->
            val shown = list.withoutBlockedStores(blocked)
            if (shown.isEmpty()) {
                AzmnMessageState(title = stringResource(R.string.empty_recently_viewed))
            } else {
                LazyVerticalGrid(
                    columns = GridCells.Fixed(2),
                    contentPadding = PaddingValues(AzmnSpacing.screen),
                    horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                ) {
                    items(shown, key = { it.id.toString() }) { card ->
                        val key = card.id.toString()
                        val saved = state.wishlist.ids.contains(key)
                        ProductTile(
                            card = card,
                            width = null,
                            onClick = { nav.push(Route.Product(card.slug)) },
                            saved = saved,
                            saveLabel = stringResource(if (saved) R.string.wishlist_remove else R.string.wishlist_add),
                            onToggleSaved = { onSave(card) },
                            addLabel = stringResource(R.string.add),
                            adding = addingId == key,
                            onAdd = { onAdd(card) },
                        )
                    }
                }
            }
        }
    }
}

/** Signed out: a sign-in button. Signed in: the name, which opens the account page (sign-out lives there). */
@Composable
private fun AccountEntry(state: AppState, nav: AzmnNavigator) {
    val name = state.profile?.fullName ?: state.session?.fullName
    Row(Modifier.fillMaxWidth().padding(horizontal = AzmnSpacing.screen), verticalAlignment = Alignment.CenterVertically) {
        if (state.session == null) {
            AzmnSecondaryButton(label = stringResource(R.string.sign_in), onClick = { nav.push(Route.Login) })
        } else {
            Text(
                text = name.orEmpty(),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
                modifier = Modifier.clickable { nav.push(Route.Account) }.padding(vertical = AzmnSpacing.xs),
            )
        }
    }
}
