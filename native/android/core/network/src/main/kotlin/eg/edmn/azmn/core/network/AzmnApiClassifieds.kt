package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.CatalogApi
import eg.edmn.azmn.core.network.api.apis.ClassifiedsApi
import eg.edmn.azmn.core.network.api.infrastructure.ApiResponse
import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success
import eg.edmn.azmn.core.network.api.models.BrowseClassifieds200Response
import eg.edmn.azmn.core.network.api.models.CreateClassifiedListing200Response
import eg.edmn.azmn.core.network.api.models.DecideClassifiedPhoneRequestRequest
import eg.edmn.azmn.core.network.api.models.FavoriteClassifiedListingRequest
import eg.edmn.azmn.core.network.api.models.GetClassifiedListing200Response
import eg.edmn.azmn.core.network.api.models.GetClassifiedTaxonomy200Response
import eg.edmn.azmn.core.network.api.models.ListGovernorates200Response
import eg.edmn.azmn.core.network.api.models.MessageClassifiedAdvertiser200Response
import eg.edmn.azmn.core.network.api.models.MyClassifiedFavorites200Response
import eg.edmn.azmn.core.network.api.models.MyClassifiedListings200Response
import eg.edmn.azmn.core.network.api.models.MyClassifiedPhoneRequests200Response
import eg.edmn.azmn.core.network.api.models.PublishClassifiedListing200Response
import eg.edmn.azmn.core.network.api.models.RenewClassifiedListing200Response
import eg.edmn.azmn.core.network.api.models.ReportClassifiedListingRequest
import eg.edmn.azmn.core.network.api.models.RequestClassifiedPhone200Response
import eg.edmn.azmn.core.network.api.models.SetClassifiedListingStatus200Response
import eg.edmn.azmn.core.network.api.models.SetClassifiedListingStatusRequest
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Collections
import java.util.UUID
import java.util.WeakHashMap

/**
 * Classifieds (ads): the two sections, their filters, one listing, my ads, my saved ads, the phone-number requests and
 * the five listing actions. Ads are not products: nothing here touches a cart, a checkout or a payment.
 *
 * The generated client is built once per [AzmnApi] and kept in a weak map, so the feature module never builds a second
 * OkHttp client: pinning, timeouts and the bearer header stay the ones [AzmnApi.create] installed. That needs
 * [AzmnApi.baseUrl] and [AzmnApi.http], which this package assumes are public properties of the class (see the meta).
 */
private val classifiedsApis: MutableMap<AzmnApi, ClassifiedsApi> =
    Collections.synchronizedMap(WeakHashMap<AzmnApi, ClassifiedsApi>())

private fun AzmnApi.classifiedsApi(): ClassifiedsApi = synchronized(classifiedsApis) {
    classifiedsApis.getOrPut(this) { ClassifiedsApi(basePath = baseUrl, client = http) }
}

private val catalogApis: MutableMap<AzmnApi, CatalogApi> =
    Collections.synchronizedMap(WeakHashMap<AzmnApi, CatalogApi>())

private fun AzmnApi.catalogApi(): CatalogApi = synchronized(catalogApis) {
    catalogApis.getOrPut(this) { CatalogApi(basePath = baseUrl, client = http) }
}

/** One answer or one refusal: the generated response shape, with the server's problem code kept as the failure code. */
private fun <T> unwrapClassifieds(response: ApiResponse<*>): T = when (response) {
    is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
    is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
    is Success<*> -> response.data as? T ?: throw AuthFailure("invalid_response", "empty body")
    else -> throw AuthFailure("unexpected_response")
}

/**
 * The browse filters, exactly the ones the Flutter screen sends. Null means "not sent", which is what the server reads
 * as "no filter": sending an empty string instead would filter on the empty string.
 *
 * Prices are piastres (the same unit as the listing), so a screen that shows pounds converts once, on the way in.
 */
data class ClassifiedQuery(
    val section: String? = null,
    val category: String? = null,
    val governorateId: Int? = null,
    val area: String? = null,
    val priceMin: Int? = null,
    val priceMax: Int? = null,
    val brand: String? = null,
    val model: String? = null,
    val yearFrom: Int? = null,
    val yearTo: Int? = null,
    val mileageMax: Int? = null,
    val transmission: String? = null,
    val fuel: String? = null,
    val listingKind: String? = null,
    val propertyType: String? = null,
    val areaSqmMin: Int? = null,
    val areaSqmMax: Int? = null,
    val roomsMin: Int? = null,
    val finishing: String? = null,
    val sort: String = "newest",
    val page: Int = 1,
)

/** The two sections, as the server spells them. */
private fun sectionOf(slug: String?): ClassifiedsApi.SectionBrowseClassifieds? = when (slug) {
    "vehicles" -> ClassifiedsApi.SectionBrowseClassifieds.vehicles
    "real-estate" -> ClassifiedsApi.SectionBrowseClassifieds.realMinusEstate
    else -> null
}

private fun sortOf(sort: String): ClassifiedsApi.SortBrowseClassifieds = when (sort) {
    "cheapest" -> ClassifiedsApi.SortBrowseClassifieds.cheapest
    "priciest" -> ClassifiedsApi.SortBrowseClassifieds.priciest
    else -> ClassifiedsApi.SortBrowseClassifieds.newest
}

private fun listingKindOf(kind: String?): ClassifiedsApi.ListingKindBrowseClassifieds? = when (kind) {
    "SALE" -> ClassifiedsApi.ListingKindBrowseClassifieds.SALE
    "RENT" -> ClassifiedsApi.ListingKindBrowseClassifieds.RENT
    else -> null
}

suspend fun AzmnApi.classifiedTaxonomy(installationId: String?): GetClassifiedTaxonomy200Response =
    withContext(Dispatchers.IO) {
        unwrapClassifieds(classifiedsApi().getClassifiedTaxonomyWithHttpInfo(installationId))
    }

/**
 * The 27 governorates the ad form and the browse filters pick from. The catalog owns the list, so the ad form reads it
 * rather than shipping a second copy of the names that would drift.
 */
suspend fun AzmnApi.classifiedGovernorates(installationId: String?): ListGovernorates200Response =
    withContext(Dispatchers.IO) {
        unwrapClassifieds(catalogApi().listGovernoratesWithHttpInfo(installationId))
    }

suspend fun AzmnApi.browseClassifieds(query: ClassifiedQuery, installationId: String?): BrowseClassifieds200Response =
    withContext(Dispatchers.IO) {
        unwrapClassifieds(
            classifiedsApi().browseClassifiedsWithHttpInfo(
                section = sectionOf(query.section),
                category = query.category,
                governorateId = query.governorateId,
                area = query.area,
                priceMin = query.priceMin,
                priceMax = query.priceMax,
                brand = query.brand,
                model = query.model,
                yearFrom = query.yearFrom,
                yearTo = query.yearTo,
                mileageMax = query.mileageMax,
                transmission = query.transmission,
                fuel = query.fuel,
                listingKind = listingKindOf(query.listingKind),
                propertyType = query.propertyType,
                areaSqmMin = query.areaSqmMin,
                areaSqmMax = query.areaSqmMax,
                roomsMin = query.roomsMin,
                finishing = query.finishing,
                sort = sortOf(query.sort),
                page = query.page,
                xEDMNInstallation = installationId,
            ),
        )
    }

suspend fun AzmnApi.classifiedListing(listingId: UUID, installationId: String?): GetClassifiedListing200Response =
    withContext(Dispatchers.IO) {
        unwrapClassifieds(classifiedsApi().getClassifiedListingWithHttpInfo(listingId, installationId))
    }

suspend fun AzmnApi.myClassifiedListings(): MyClassifiedListings200Response = withContext(Dispatchers.IO) {
    unwrapClassifieds(classifiedsApi().myClassifiedListingsWithHttpInfo())
}

suspend fun AzmnApi.myClassifiedFavorites(): MyClassifiedFavorites200Response = withContext(Dispatchers.IO) {
    unwrapClassifieds(classifiedsApi().myClassifiedFavoritesWithHttpInfo())
}

suspend fun AzmnApi.myClassifiedPhoneRequests(): MyClassifiedPhoneRequests200Response = withContext(Dispatchers.IO) {
    unwrapClassifieds(classifiedsApi().myClassifiedPhoneRequestsWithHttpInfo())
}

/**
 * Create the draft. [photos] are files on disk because the generated client streams them; the caller writes the picked
 * bytes to its cache, calls this, and deletes them in a `finally`.
 */
suspend fun AzmnApi.createClassifiedListing(
    section: String,
    category: String,
    title: String,
    description: String,
    pricePiasters: Int,
    governorateId: Int,
    area: String,
    specsJson: String,
    negotiable: Boolean,
    photos: List<File>,
    idempotencyKey: String,
): CreateClassifiedListing200Response = withContext(Dispatchers.IO) {
    val sectionEnum = when (section) {
        "vehicles" -> ClassifiedsApi.SectionCreateClassifiedListing.vehicles
        "real-estate" -> ClassifiedsApi.SectionCreateClassifiedListing.realMinusEstate
        else -> throw AuthFailure("validation", "unknown section")
    }
    unwrapClassifieds(
        classifiedsApi().createClassifiedListingWithHttpInfo(
            idempotencyKey = idempotencyKey,
            section = sectionEnum,
            category = category,
            title = title,
            description = description,
            pricePiasters = pricePiasters,
            governorateId = governorateId,
            area = area,
            specs = specsJson,
            // z.coerce.boolean() on the server reads any non-empty string as true, so the flag is only ever sent when set.
            negotiable = if (negotiable) true else null,
            lat = null,
            lng = null,
            photos = photos,
        ),
    )
}

suspend fun AzmnApi.publishClassifiedListing(listingId: UUID, idempotencyKey: String): PublishClassifiedListing200Response =
    withContext(Dispatchers.IO) {
        unwrapClassifieds(classifiedsApi().publishClassifiedListingWithHttpInfo(listingId, idempotencyKey))
    }

suspend fun AzmnApi.renewClassifiedListing(listingId: UUID, idempotencyKey: String): RenewClassifiedListing200Response =
    withContext(Dispatchers.IO) {
        unwrapClassifieds(classifiedsApi().renewClassifiedListingWithHttpInfo(listingId, idempotencyKey))
    }

/** SOLD, RENTED or REMOVED: the three states the owner may set on his own ad. */
suspend fun AzmnApi.setClassifiedListingStatus(
    listingId: UUID,
    status: SetClassifiedListingStatusRequest.Status,
    idempotencyKey: String,
): SetClassifiedListingStatus200Response = withContext(Dispatchers.IO) {
    unwrapClassifieds(
        classifiedsApi().setClassifiedListingStatusWithHttpInfo(
            listingId = listingId,
            idempotencyKey = idempotencyKey,
            setClassifiedListingStatusRequest = SetClassifiedListingStatusRequest(status = status),
        ),
    )
}

suspend fun AzmnApi.favoriteClassifiedListing(listingId: UUID, saved: Boolean, idempotencyKey: String) {
    withContext(Dispatchers.IO) {
        unwrapClassifieds<Any>(
            classifiedsApi().favoriteClassifiedListingWithHttpInfo(
                listingId = listingId,
                idempotencyKey = idempotencyKey,
                favoriteClassifiedListingRequest = FavoriteClassifiedListingRequest(saved = saved),
            ),
        )
    }
}

suspend fun AzmnApi.requestClassifiedPhone(listingId: UUID, idempotencyKey: String): RequestClassifiedPhone200Response =
    withContext(Dispatchers.IO) {
        unwrapClassifieds(classifiedsApi().requestClassifiedPhoneWithHttpInfo(listingId, idempotencyKey))
    }

suspend fun AzmnApi.decideClassifiedPhoneRequest(
    revealId: UUID,
    decision: DecideClassifiedPhoneRequestRequest.Decision,
    idempotencyKey: String,
) {
    withContext(Dispatchers.IO) {
        unwrapClassifieds<Any>(
            classifiedsApi().decideClassifiedPhoneRequestWithHttpInfo(
                revealId = revealId,
                idempotencyKey = idempotencyKey,
                decideClassifiedPhoneRequestRequest = DecideClassifiedPhoneRequestRequest(decision = decision),
            ),
        )
    }
}

/** Opens (or reopens) the one conversation with this ad's advertiser and returns its id. */
suspend fun AzmnApi.messageClassifiedAdvertiser(
    listingId: UUID,
    idempotencyKey: String,
): MessageClassifiedAdvertiser200Response = withContext(Dispatchers.IO) {
    unwrapClassifieds(classifiedsApi().messageClassifiedAdvertiserWithHttpInfo(listingId, idempotencyKey))
}

suspend fun AzmnApi.reportClassifiedListing(listingId: UUID, reason: String, note: String?, idempotencyKey: String) {
    withContext(Dispatchers.IO) {
        unwrapClassifieds<Any>(
            classifiedsApi().reportClassifiedListingWithHttpInfo(
                listingId = listingId,
                idempotencyKey = idempotencyKey,
                reportClassifiedListingRequest = ReportClassifiedListingRequest(
                    reason = reason,
                    note = note?.takeIf { it.isNotEmpty() },
                ),
            ),
        )
    }
}
