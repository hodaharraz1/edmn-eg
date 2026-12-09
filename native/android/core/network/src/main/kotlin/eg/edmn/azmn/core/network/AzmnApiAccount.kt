package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.AccountApi
import eg.edmn.azmn.core.network.api.apis.AddressesApi
import eg.edmn.azmn.core.network.api.apis.PriceAlertsApi
import eg.edmn.azmn.core.network.api.apis.SafetyApi
import eg.edmn.azmn.core.network.api.apis.WishlistApi
import eg.edmn.azmn.core.network.api.models.AddBlockRequest
import eg.edmn.azmn.core.network.api.models.CancelAccountDeletionRequest200Response
import eg.edmn.azmn.core.network.api.models.CreateAddressRequest
import eg.edmn.azmn.core.network.api.models.CreateReport200Response
import eg.edmn.azmn.core.network.api.models.CreateReportRequest
import eg.edmn.azmn.core.network.api.models.GetAccountDeletionRequest200Response
import eg.edmn.azmn.core.network.api.models.ListAddresses200Response
import eg.edmn.azmn.core.network.api.models.ListReportReasons200Response
import eg.edmn.azmn.core.network.api.models.ListReportReasons200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.ListMySessions200Response
import eg.edmn.azmn.core.network.api.models.MyBlocks
import eg.edmn.azmn.core.network.api.models.Ok
import eg.edmn.azmn.core.network.api.models.PriceAlerts
import eg.edmn.azmn.core.network.api.models.Profile
import eg.edmn.azmn.core.network.api.models.RequestAccountDeletion200Response
import eg.edmn.azmn.core.network.api.models.RevokeMyOtherSessions200Response
import eg.edmn.azmn.core.network.api.models.UpdateMeRequest
import eg.edmn.azmn.core.network.api.models.Wishlist
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

/**
 * The account itself: the profile, the address book, the wishlist, the price alerts, the blocked stores and people, the
 * signed-in devices, and the deletion request.
 *
 * Two of these are not ordinary writes. Revoking a device signs a session out on the server, and a deletion request
 * starts a clock that the server owns; both answer with the state they landed in, and the screen shows that state rather
 * than a promise.
 */
suspend fun AzmnApi.updateMe(fullName: String, marketingOptIn: Boolean? = null): Profile = withContext(Dispatchers.IO) {
    unwrapCatalog(account.updateMeWithHttpInfo(UpdateMeRequest(fullName, marketingOptIn)))
}

// MARK: the address book

suspend fun AzmnApi.addresses(): ListAddresses200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(addresses.listAddressesWithHttpInfo())
}

suspend fun AzmnApi.updateAddress(addressId: UUID, request: CreateAddressRequest) = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(addresses.updateAddressWithHttpInfo(addressId, request))
}

suspend fun AzmnApi.deleteAddress(addressId: UUID, idempotencyKey: String): Ok =
    withContext(Dispatchers.IO) {
        unwrapCatalog(addresses.deleteAddressWithHttpInfo(addressId, idempotencyKey))
    }

// MARK: the wishlist

suspend fun AzmnApi.wishlist(): Wishlist = withContext(Dispatchers.IO) {
    unwrapCatalog(wishlist.getWishlistWithHttpInfo())
}

suspend fun AzmnApi.addWishlistItem(productId: UUID, idempotencyKey: String): Wishlist =
    withContext(Dispatchers.IO) {
        unwrapCatalog(wishlist.addWishlistItemWithHttpInfo(productId, idempotencyKey))
    }

suspend fun AzmnApi.removeWishlistItem(productId: UUID, idempotencyKey: String): Wishlist =
    withContext(Dispatchers.IO) {
        unwrapCatalog(wishlist.removeWishlistItemWithHttpInfo(productId, idempotencyKey))
    }

// MARK: the price alerts

suspend fun AzmnApi.priceAlerts(productId: UUID? = null): PriceAlerts = withContext(Dispatchers.IO) {
    unwrapCatalog(priceAlerts.listPriceAlertsWithHttpInfo(productId))
}

suspend fun AzmnApi.setPriceAlert(
    productId: UUID,
    kind: PriceAlertsApi.KindSetPriceAlert,
    idempotencyKey: String,
): PriceAlerts = withContext(Dispatchers.IO) {
    unwrapCatalog(priceAlerts.setPriceAlertWithHttpInfo(productId, kind, idempotencyKey))
}

suspend fun AzmnApi.cancelPriceAlert(
    productId: UUID,
    kind: PriceAlertsApi.KindCancelPriceAlert,
    idempotencyKey: String,
): PriceAlerts = withContext(Dispatchers.IO) {
    unwrapCatalog(priceAlerts.cancelPriceAlertWithHttpInfo(productId, kind, idempotencyKey))
}

// MARK: blocked stores and people

suspend fun AzmnApi.blocks(): MyBlocks = withContext(Dispatchers.IO) {
    unwrapCatalog(safety.getMyBlocksWithHttpInfo())
}

suspend fun AzmnApi.addBlock(request: AddBlockRequest, idempotencyKey: String): MyBlocks =
    withContext(Dispatchers.IO) {
        unwrapCatalog(safety.addBlockWithHttpInfo(idempotencyKey, request))
    }

suspend fun AzmnApi.removeBlock(
    targetType: SafetyApi.TargetTypeRemoveBlock,
    targetId: UUID,
    idempotencyKey: String,
): MyBlocks = withContext(Dispatchers.IO) {
    unwrapCatalog(safety.removeBlockWithHttpInfo(targetType, targetId, idempotencyKey))
}

// MARK: reporting a listing, a store or a person

/**
 * The reasons the server accepts, each with its own label. The code is what travels in a report; the label is only what
 * the screen shows, so a reworded label can never make a report fail.
 */
suspend fun AzmnApi.reportReasons(installation: String?): List<ListReportReasons200ResponseItemsInner> =
    withContext(Dispatchers.IO) {
        unwrapCatalog<ListReportReasons200Response>(safety.listReportReasonsWithHttpInfo(installation)).items
    }

suspend fun AzmnApi.createReport(
    request: CreateReportRequest,
    idempotencyKey: String,
): CreateReport200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(safety.createReportWithHttpInfo(idempotencyKey, request))
}

// MARK: the signed-in devices

suspend fun AzmnApi.sessions(): ListMySessions200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(account.listMySessionsWithHttpInfo())
}

suspend fun AzmnApi.revokeSession(sessionId: String, idempotencyKey: String): Ok =
    withContext(Dispatchers.IO) {
        unwrapCatalog(account.revokeMySessionWithHttpInfo(sessionId, idempotencyKey))
    }

suspend fun AzmnApi.revokeOtherSessions(idempotencyKey: String): RevokeMyOtherSessions200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(account.revokeMyOtherSessionsWithHttpInfo(idempotencyKey))
    }

// MARK: the deletion request

suspend fun AzmnApi.deletionRequest(): GetAccountDeletionRequest200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(account.getAccountDeletionRequestWithHttpInfo())
}

suspend fun AzmnApi.requestDeletion(
    reason: String? = null,
    idempotencyKey: String,
): RequestAccountDeletion200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(
        account.requestAccountDeletionWithHttpInfo(
            idempotencyKey,
            eg.edmn.azmn.core.network.api.models.RequestAccountDeletionRequest(reason),
        ),
    )
}

suspend fun AzmnApi.cancelDeletion(idempotencyKey: String): CancelAccountDeletionRequest200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(account.cancelAccountDeletionRequestWithHttpInfo(idempotencyKey))
    }
