package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.models.ListFlashDealsResponse
import eg.edmn.azmn.core.network.api.models.ListPublicCouponsResponse
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * The public promotion reads the home screen draws (`catalog_home_screen.dart:697-747`). Browsing works signed out, so
 * neither needs a session; the interceptor adds one when it exists.
 */
suspend fun AzmnApi.publicCoupons(installationId: String?): ListPublicCouponsResponse = withContext(Dispatchers.IO) {
    unwrapCatalog(catalog.listPublicCouponsWithHttpInfo(installationId))
}

suspend fun AzmnApi.flashDeals(installationId: String?): ListFlashDealsResponse = withContext(Dispatchers.IO) {
    unwrapCatalog(catalog.listFlashDealsWithHttpInfo(installationId))
}
