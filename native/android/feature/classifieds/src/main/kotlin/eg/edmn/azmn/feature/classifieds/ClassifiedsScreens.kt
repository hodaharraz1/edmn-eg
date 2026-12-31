package eg.edmn.azmn.feature.classifieds

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.*
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.api.models.GetClassifiedTaxonomy200Response
import eg.edmn.azmn.core.network.api.models.MyClassifiedFavorites200ResponseItemsInner
import eg.edmn.azmn.core.network.browseClassifieds
import eg.edmn.azmn.core.network.classifiedTaxonomy
import eg.edmn.azmn.core.strings.R
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * Where the classifieds screens can go. The app owns the navigation graph, so it implements this and the module never
 * imports a route: a feature module that knows the app's route names would break the day one is renamed.
 */
interface ClassifiedsNav {
    fun back()
    fun section(slug: String)
    fun listing(id: String)
    fun mine()
    fun favorites()
    fun phoneRequests()
    fun newAd()
    fun conversation(id: String)
}

/** What the screens need from the app: the client, the installation header, the image loader and the photo picker. */
class ClassifiedsEnv(
    val api: AzmnApi,
    val installationId: String,
    val nav: ClassifiedsNav,
    val image: @Composable (url: String?, modifier: Modifier) -> Unit,
    val requestPhoto: (onPicked: (bytes: ByteArray, name: String) -> Unit) -> Unit,
    val photoFile: (bytes: ByteArray, name: String) -> java.io.File,
    /** A string resource by id. Screens need copy inside callbacks, where a composable read is not allowed. */
    val text: (Int) -> String,
)

/** The day of a listing, in the device's zone, without a time: a listing date is a day, not a moment. */
private val dayFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("d MMM yyyy", java.util.Locale("ar", "EG"))

internal fun dayOf(value: java.time.OffsetDateTime?): String? =
    value?.atZoneSameInstant(ZoneId.systemDefault())?.toLocalDate()?.format(dayFormat)

/** A short-lived inline notice. The shell owns the Scaffold, so a snackbar would need a host it does not have. */
@Composable
fun TransientNotice(message: String?, tone: AzmnTone, onClear: () -> Unit) {
    if (message == null) return
    LaunchedEffect(message) {
        kotlinx.coroutines.delay(4000)
        onClear()
    }
    AzmnNotice(message = message, tone = tone, modifier = Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs))
}

/* ---------------------------------------------------------------- hub ---------------------------------------------------------------- */

/** The hub: the two sections with their sub-categories, my ads, my saved ads, a new ad, and the fixed safety warning. */
@Composable
fun ClassifiedsHub(env: ClassifiedsEnv) {
    val (state, retry) = rememberLoad(Unit) { env.api.classifiedTaxonomy(env.installationId) }
    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        ClassifiedsHeader(title = stringResource(R.string.classifieds), onBack = null)
        when (val loaded = state.value) {
            Load.Loading -> AzmnLoading()
            is Load.Failed -> LoadFailure(loaded.code, retry)
            is Load.Ready -> HubBody(env, loaded.value)
        }
    }
}

@Composable
private fun HubBody(env: ClassifiedsEnv, taxonomy: GetClassifiedTaxonomy200Response) {
    LazyColumn(
        contentPadding = PaddingValues(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.md),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        item {
            Text(stringResource(R.string.classifieds_tagline), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
        }
        items(taxonomy.sections) { section ->
            AzmnCard(modifier = Modifier.clickable { env.nav.section(section.slug.value) }, padding = AzmnSpacing.md) {
                Column {
                    Text(section.label, style = AzmnType.section.toTextStyle(), color = AzmnColors.primaryDark)
                    Spacer(Modifier.height(AzmnSpacing.xxs))
                    Text(
                        text = section.categories.joinToString(" - ") { it.label },
                        style = AzmnType.caption.toTextStyle(),
                        color = AzmnColors.textSecondary,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                Box(Modifier.weight(1f)) {
                    AzmnSecondaryButton(label = stringResource(R.string.classifieds_my_ads), onClick = env.nav::mine)
                }
                Box(Modifier.weight(1f)) {
                    AzmnSecondaryButton(label = stringResource(R.string.classifieds_favorites), onClick = env.nav::favorites)
                }
            }
        }
        item {
            AzmnPrimaryButton(label = stringResource(R.string.classifieds_new_ad), onClick = env.nav::newAd)
        }
        item {
            AzmnNotice(
                message = taxonomy.safetyWarning,
                tone = AzmnTone.Warning,
                title = stringResource(R.string.classifieds_safety_title),
            )
        }
    }
}

/* --------------------------------------------------------------- browse -------------------------------------------------------------- */

/** One section: category pills, the three sorts, the filter sheet, the list and its pager. */
@Composable
fun ClassifiedsBrowse(env: ClassifiedsEnv, sectionSlug: String) {
    val section = ClassifiedSection.of(sectionSlug) ?: ClassifiedSection.Vehicles
    val taxonomy = rememberLoad(Unit) { env.api.classifiedTaxonomy(env.installationId) }
    var filters by remember(sectionSlug) { mutableStateOf(ClassifiedFilters()) }
    var items by remember(sectionSlug) { mutableStateOf<List<MyClassifiedFavorites200ResponseItemsInner>>(emptyList()) }
    var total by remember(sectionSlug) { mutableIntStateOf(0) }
    var page by remember(sectionSlug) { mutableIntStateOf(1) }
    var loading by remember(sectionSlug) { mutableStateOf(true) }
    var failure by remember(sectionSlug) { mutableStateOf<String?>(null) }
    var showFilters by remember(sectionSlug) { mutableStateOf(false) }
    var resetTick by remember(sectionSlug) { mutableIntStateOf(0) }
    var morePage by remember(sectionSlug) { mutableIntStateOf(0) }

    suspend fun load(append: Boolean) {
        loading = true
        failure = null
        val target = if (append) page + 1 else 1
        try {
            val answer = env.api.browseClassifieds(filters.query(section, target), env.installationId)
            items = if (append) items + answer.items else answer.items
            total = answer.total
            page = answer.page
        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
            failure = refused.code
        } catch (_: Exception) {
            failure = "network"
        }
        loading = false
    }

    LaunchedEffect(sectionSlug, filters, resetTick) { load(append = false) }
    LaunchedEffect(morePage) { if (morePage > 0) load(append = true) }

    val categories = (taxonomy.first.value as? Load.Ready)?.value?.sections
        ?.firstOrNull { it.slug.value == section.slug }?.categories.orEmpty()
    val title = (taxonomy.first.value as? Load.Ready)?.value?.sections
        ?.firstOrNull { it.slug.value == section.slug }?.label ?: stringResource(R.string.classifieds)

    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        ClassifiedsHeader(
            title = title,
            onBack = env.nav::back,
            // material-icons-core has no Tune glyph; Settings is the closest core icon for the filter sheet.
            actions = listOf(Icons.Filled.Settings to { showFilters = true }),
        )
        if (categories.isNotEmpty()) {
            LazyRow(
                contentPadding = PaddingValues(horizontal = AzmnSpacing.screen),
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                item {
                    Pill(stringResource(R.string.classifieds_browse_all), filters.category == null) {
                        filters = filters.copy(category = null)
                    }
                }
                items(categories) { category ->
                    Pill(category.label, filters.category == category.slug) {
                        filters = filters.copy(category = category.slug)
                    }
                }
            }
        }
        LazyRow(
            contentPadding = PaddingValues(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
        ) {
            items(ClassifiedOptions.sorts) { sort ->
                Pill(sortLabel(sort), filters.sort == sort) { filters = filters.copy(sort = sort) }
            }
        }
        if (filters.activeCount > 0) {
            Text(
                text = stringResource(R.string.classifieds_filters) + " (" + filters.activeCount + ")",
                modifier = Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xxs),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
        if (total > 0) {
            Text(
                text = stringResource(R.string.classifieds_results_count, total),
                modifier = Modifier.padding(horizontal = AzmnSpacing.screen),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
        when {
            failure != null && items.isEmpty() -> LoadFailure(failure!!) { resetTick += 1 }
            items.isEmpty() && !loading -> AzmnMessageState(
                title = stringResource(R.string.classifieds_empty_title),
                body = stringResource(R.string.classifieds_empty_message),
                actionLabel = stringResource(R.string.classifieds_new_ad),
                onAction = env.nav::newAd,
            )
            else -> LazyColumn(
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                items(items, key = { it.id.toString() }) { item ->
                    ListingCard(
                        title = item.title,
                        pricePiasters = item.pricePiasters,
                        negotiable = item.negotiable,
                        specLine = item.specLine,
                        place = listOf(item.area, item.governorateName).filter { it.isNotEmpty() }.joinToString(" - "),
                        publishedAt = dayOf(item.publishedAt),
                        status = null,
                        onClick = { env.nav.listing(item.id.toString()) },
                    ) { modifier -> env.image(item.imageUrl, modifier) }
                }
                item {
                    PagerFooter(
                        loading = loading,
                        hasMore = items.size < total,
                        failure = failure.takeIf { items.isNotEmpty() },
                        onMore = { morePage += 1 },
                    )
                }
            }
        }
    }
    if (showFilters) {
        FilterSheet(
            section = section,
            filters = filters,
            onDismiss = { showFilters = false },
            onApply = { next ->
                filters = next
                showFilters = false
            },
        )
    }
}

@Composable
private fun Pill(label: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        text = label,
        modifier = Modifier
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(if (selected) AzmnColors.primary else AzmnColors.surface)
            .clickable(onClick = onClick)
            .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
        style = AzmnType.secondary.toTextStyle(),
        color = if (selected) AzmnColors.onPrimary else AzmnColors.textPrimary,
        maxLines = 1,
    )
}

@Composable
private fun sortLabel(sort: String): String = when (sort) {
    "cheapest" -> stringResource(R.string.classifieds_sort_cheapest)
    "priciest" -> stringResource(R.string.classifieds_sort_priciest)
    else -> stringResource(R.string.classifieds_sort_newest)
}

/* ------------------------------------------------------------ filter sheet ----------------------------------------------------------- */

/**
 * The filter sheet. It edits a local copy and only hands it back on "apply", so closing it without applying changes
 * nothing. "Clear" resets every filter and applies immediately, as in the Flutter sheet.
 */
@Composable
private fun FilterSheet(
    section: ClassifiedSection,
    filters: ClassifiedFilters,
    onDismiss: () -> Unit,
    onApply: (ClassifiedFilters) -> Unit,
) {
    var draft by remember { mutableStateOf(filters) }
    var governorate by remember { mutableStateOf(filters.governorateId?.toString() ?: "") }
    var area by remember { mutableStateOf(filters.area ?: "") }
    var priceFrom by remember { mutableStateOf(filters.priceMin?.let { (it / 100).toString() } ?: "") }
    var priceTo by remember { mutableStateOf(filters.priceMax?.let { (it / 100).toString() } ?: "") }
    var brand by remember { mutableStateOf(filters.brand) }
    var model by remember { mutableStateOf(filters.model ?: "") }
    var yearFrom by remember { mutableStateOf(filters.yearFrom?.toString() ?: "") }
    var yearTo by remember { mutableStateOf(filters.yearTo?.toString() ?: "") }
    var mileage by remember { mutableStateOf(filters.mileageMax?.toString() ?: "") }
    var transmission by remember { mutableStateOf(filters.transmission) }
    var fuel by remember { mutableStateOf(filters.fuel) }
    var listingKind by remember { mutableStateOf(filters.listingKind) }
    var propertyType by remember { mutableStateOf(filters.propertyType) }
    var areaSqmMin by remember { mutableStateOf(filters.areaSqmMin?.toString() ?: "") }
    var areaSqmMax by remember { mutableStateOf(filters.areaSqmMax?.toString() ?: "") }
    var rooms by remember { mutableStateOf(filters.roomsMin?.toString() ?: "") }
    var finishing by remember { mutableStateOf(filters.finishing) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.classifieds_filters), style = AzmnType.section.toTextStyle()) },
        text = {
            Column(Modifier.heightIn(max = 480.dp).verticalScroll(rememberScrollState())) {
                AzmnField(
                    value = governorate,
                    onValueChange = { governorate = it.filter(Char::isDigit) },
                    label = stringResource(R.string.classifieds_governorate),
                    keyboardType = androidx.compose.ui.text.input.KeyboardType.Number,
                )
                Spacer(Modifier.height(AzmnSpacing.xs))
                AzmnField(value = area, onValueChange = { area = it }, label = stringResource(R.string.classifieds_area))
                Spacer(Modifier.height(AzmnSpacing.xs))
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                    Box(Modifier.weight(1f)) {
                        AzmnField(
                            value = priceFrom,
                            onValueChange = { priceFrom = it.filter { c -> c.isDigit() || c == '.' } },
                            label = stringResource(R.string.classifieds_price_from),
                            keyboardType = androidx.compose.ui.text.input.KeyboardType.Number,
                        )
                    }
                    Box(Modifier.weight(1f)) {
                        AzmnField(
                            value = priceTo,
                            onValueChange = { priceTo = it.filter { c -> c.isDigit() || c == '.' } },
                            label = stringResource(R.string.classifieds_price_to),
                            keyboardType = androidx.compose.ui.text.input.KeyboardType.Number,
                        )
                    }
                }
                Spacer(Modifier.height(AzmnSpacing.sm))
                if (section.isVehicles) {
                    ChoiceField(
                        label = stringResource(R.string.classifieds_brand),
                        value = brand,
                        options = ClassifiedOptions.brands.map { it to brandLabel(it) },
                        onPick = { brand = it },
                    )
                    AzmnField(value = model, onValueChange = { model = it }, label = stringResource(R.string.classifieds_model))
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                        Box(Modifier.weight(1f)) {
                            AzmnField(value = yearFrom, onValueChange = { yearFrom = it.filter(Char::isDigit) }, label = stringResource(R.string.classifieds_year_from))
                        }
                        Box(Modifier.weight(1f)) {
                            AzmnField(value = yearTo, onValueChange = { yearTo = it.filter(Char::isDigit) }, label = stringResource(R.string.classifieds_year_to))
                        }
                    }
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    AzmnField(value = mileage, onValueChange = { mileage = it.filter(Char::isDigit) }, label = stringResource(R.string.classifieds_mileage_max))
                    Spacer(Modifier.height(AzmnSpacing.sm))
                    ChoiceField(
                        label = stringResource(R.string.classifieds_transmission),
                        value = transmission,
                        options = ClassifiedOptions.transmissions.map { it to transmissionLabel(it) },
                        onPick = { transmission = it },
                    )
                    ChoiceField(
                        label = stringResource(R.string.classifieds_fuel),
                        value = fuel,
                        options = ClassifiedOptions.fuels.map { it to fuelLabel(it) },
                        onPick = { fuel = it },
                    )
                } else {
                    ChoiceField(
                        label = stringResource(R.string.classifieds_listing_kind),
                        value = listingKind,
                        options = ClassifiedOptions.listingKinds.map { it to listingKindLabel(it) },
                        onPick = { listingKind = it },
                    )
                    ChoiceField(
                        label = stringResource(R.string.classifieds_property_type),
                        value = propertyType,
                        options = ClassifiedOptions.propertyTypes.map { it to propertyLabel(it) },
                        onPick = { propertyType = it },
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                        Box(Modifier.weight(1f)) {
                            AzmnField(value = areaSqmMin, onValueChange = { areaSqmMin = it.filter(Char::isDigit) }, label = stringResource(R.string.classifieds_area_sqm))
                        }
                        Box(Modifier.weight(1f)) {
                            AzmnField(value = areaSqmMax, onValueChange = { areaSqmMax = it.filter(Char::isDigit) }, label = stringResource(R.string.classifieds_area_sqm))
                        }
                    }
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    AzmnField(value = rooms, onValueChange = { rooms = it.filter(Char::isDigit) }, label = stringResource(R.string.classifieds_rooms_min))
                    Spacer(Modifier.height(AzmnSpacing.sm))
                    ChoiceField(
                        label = stringResource(R.string.classifieds_finishing),
                        value = finishing,
                        options = ClassifiedOptions.finishings.map { it to finishingLabel(it) },
                        onPick = { finishing = it },
                    )
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                onApply(
                    draft.copy(
                        governorateId = governorate.toIntOrNull(),
                        area = area.trim().ifEmpty { null },
                        priceMin = ClassifiedMoney.parseEgp(priceFrom),
                        priceMax = ClassifiedMoney.parseEgp(priceTo),
                        brand = brand,
                        model = model.trim().ifEmpty { null },
                        yearFrom = yearFrom.toIntOrNull(),
                        yearTo = yearTo.toIntOrNull(),
                        mileageMax = mileage.toIntOrNull(),
                        transmission = transmission,
                        fuel = fuel,
                        listingKind = listingKind,
                        propertyType = propertyType,
                        areaSqmMin = areaSqmMin.toIntOrNull(),
                        areaSqmMax = areaSqmMax.toIntOrNull(),
                        roomsMin = rooms.toIntOrNull(),
                        finishing = finishing,
                    ),
                )
            }) { Text(stringResource(R.string.classifieds_filters_apply)) }
        },
        dismissButton = {
            TextButton(onClick = { onApply(draft.cleared()) }) { Text(stringResource(R.string.classifieds_filters_clear)) }
        },
    )
}
