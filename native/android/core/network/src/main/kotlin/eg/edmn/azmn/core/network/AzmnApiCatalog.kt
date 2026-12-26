package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.CatalogApi
import eg.edmn.azmn.core.network.api.models.ListCategories200Response
import eg.edmn.azmn.core.network.api.models.ListProductReviews200Response
import eg.edmn.azmn.core.network.api.models.ProductDetail
import eg.edmn.azmn.core.network.api.models.ProductQuestionsPage
import eg.edmn.azmn.core.network.api.models.RecentlyViewed
import eg.edmn.azmn.core.network.api.models.SearchProducts200Response
import eg.edmn.azmn.core.network.api.models.Store
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID
import eg.edmn.azmn.core.network.api.infrastructure.ApiResponse
import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success

/** Catalog reads. Browsing works signed out, so none of these needs a session; the interceptor adds one when it exists. */
internal fun <T> unwrapCatalog(response: ApiResponse<*>): T = when (response) {
    is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
    is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
    is Success<*> -> response.data as? T ?: throw AuthFailure("invalid_response", "empty body")
    else -> throw AuthFailure("unexpected_response")
}

/** The filters the Flutter search screen sends. Null means "not sent". */
data class ProductQuery(
    val q: String? = null,
    val categoryId: UUID? = null,
    val storeSlug: String? = null,
    val minPrice: Int? = null,
    val maxPrice: Int? = null,
    val minRating: Int? = null,
    val governorateId: Int? = null,
    val page: Int? = null,
    val pageSize: Int? = null,
    val cursor: String? = null,
    val sort: CatalogApi.SortSearchProducts? = null,
    val condition: CatalogApi.ConditionSearchProducts? = null,
)

suspend fun AzmnApi.categories(installationId: String?): ListCategories200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(catalog.listCategoriesWithHttpInfo(installationId))
}

suspend fun AzmnApi.searchProducts(query: ProductQuery, installationId: String?): SearchProducts200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(
            catalog.searchProductsWithHttpInfo(
                q = query.q, categoryId = query.categoryId, brandIds = null, condition = query.condition,
                storeSlug = query.storeSlug, minPrice = query.minPrice, maxPrice = query.maxPrice,
                minRating = query.minRating, inStock = null, verifiedOnly = null, dealsOnly = null,
                governorateId = query.governorateId, sort = query.sort, page = query.page, pageSize = query.pageSize,
                cursor = query.cursor, xEDMNInstallation = installationId,
            ),
        )
    }

suspend fun AzmnApi.product(slug: String, installationId: String?): ProductDetail = withContext(Dispatchers.IO) {
    unwrapCatalog(catalog.getProductWithHttpInfo(slug, installationId))
}

suspend fun AzmnApi.productReviews(slug: String, limit: Int?, installationId: String?): ListProductReviews200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(catalog.listProductReviewsWithHttpInfo(slug, limit, installationId))
    }

suspend fun AzmnApi.store(slug: String, installationId: String?): Store = withContext(Dispatchers.IO) {
    unwrapCatalog(catalog.getStoreWithHttpInfo(slug, installationId))
}

suspend fun AzmnApi.productQuestions(productId: UUID, page: Int?): ProductQuestionsPage = withContext(Dispatchers.IO) {
    unwrapCatalog(qa.listProductQuestionsWithHttpInfo(productId, page, null, null))
}

suspend fun AzmnApi.recentlyViewedItems(): RecentlyViewed = withContext(Dispatchers.IO) {
    unwrapCatalog(recentlyViewed.getRecentlyViewedWithHttpInfo())
}

suspend fun AzmnApi.recordRecentlyViewed(productId: UUID, idempotencyKey: String): RecentlyViewed =
    withContext(Dispatchers.IO) {
        unwrapCatalog(recentlyViewed.recordRecentlyViewedWithHttpInfo(productId, idempotencyKey))
    }

suspend fun AzmnApi.clearRecentlyViewed(idempotencyKey: String): RecentlyViewed = withContext(Dispatchers.IO) {
    unwrapCatalog(recentlyViewed.clearRecentlyViewedWithHttpInfo(idempotencyKey))
}

/** The anonymous view ping the Flutter product page sends. The answer is not used, and a failure is never shown. */
suspend fun AzmnApi.pingProductView(productId: UUID, installationId: String): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(
        qa.recordProductViewWithHttpInfo(
            productId,
            eg.edmn.azmn.core.network.api.models.RecordProductViewRequest(installationKey = installationId),
            installationId,
        ),
    )
    Unit
}
