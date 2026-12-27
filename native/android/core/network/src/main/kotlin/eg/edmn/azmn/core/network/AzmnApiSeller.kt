package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.SellerApi
import eg.edmn.azmn.core.network.api.apis.SellerDashboardApi
import eg.edmn.azmn.core.network.api.apis.SellerSetupApi
import eg.edmn.azmn.core.network.api.models.CreateSellerProductRequest
import eg.edmn.azmn.core.network.api.models.GetMySellerMembership200Response
import eg.edmn.azmn.core.network.api.models.GetSellerHome200Response
import eg.edmn.azmn.core.network.api.models.GetSellerShippingRates200Response
import eg.edmn.azmn.core.network.api.models.IdentityStatus
import eg.edmn.azmn.core.network.api.models.ListSellerOrders200Response
import eg.edmn.azmn.core.network.api.models.ListSellerProducts200Response
import eg.edmn.azmn.core.network.api.models.RequestCarrierPickup200Response
import eg.edmn.azmn.core.network.api.models.RequestCarrierPickupRequest
import eg.edmn.azmn.core.network.api.models.RunSellerOrderStepRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerApplicationBusinessRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerApplicationIdentityRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerProductDetailsRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerProductLogisticsRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerProductVariantsRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerShippingRatesRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerStoreSettingsRequest
import eg.edmn.azmn.core.network.api.models.SellerApplication
import eg.edmn.azmn.core.network.api.models.SellerDashboard
import eg.edmn.azmn.core.network.api.models.SellerOrder
import eg.edmn.azmn.core.network.api.models.SellerProductEditor
import eg.edmn.azmn.core.network.api.models.SellerStoreSettings
import eg.edmn.azmn.core.network.api.models.SetSellerProductVisibilityRequest
import eg.edmn.azmn.core.network.api.models.SetSellerVariantStock200Response
import eg.edmn.azmn.core.network.api.models.SetSellerVariantStockRequest
import eg.edmn.azmn.core.network.api.models.StartSellerApplicationRequest
import eg.edmn.azmn.core.network.api.models.SubmitSellerApplicationRequest
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

/**
 * The store side of the same account: the membership, the store home, the orders that come in, the catalogue, the
 * application that opens a store, the store settings and the shipping rates.
 *
 * Every rule here is the server's: which order step is allowed next (`allowedActions`), whether a product may be
 * submitted, what a shipping rate may be. The screens draw those answers and never a rule of their own.
 *
 * Every write carries a fresh idempotency key, so a retry after a lost response is the same logical step.
 */
// MARK: the membership and the home

/** Null membership means this account has no store; the seller centre says so instead of guessing from a role. */
suspend fun AzmnApi.sellerMembership(): GetMySellerMembership200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getMySellerMembershipWithHttpInfo())
}

suspend fun AzmnApi.sellerHome(): GetSellerHome200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getSellerHomeWithHttpInfo())
}

suspend fun AzmnApi.sellerDashboard(period: SellerDashboardApi.PeriodGetSellerDashboard? = null): SellerDashboard =
    withContext(Dispatchers.IO) {
        unwrapCatalog(sellerDashboard.getSellerDashboardWithHttpInfo(period, null, null))
    }

// MARK: the orders that come in

suspend fun AzmnApi.sellerOrders(status: String? = null, page: Int? = null): ListSellerOrders200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(seller.listSellerOrdersWithHttpInfo(status, page))
    }

suspend fun AzmnApi.sellerOrder(sellerOrderId: UUID): SellerOrder = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getSellerOrderWithHttpInfo(sellerOrderId))
}

/** The step the seller runs next: accept, pack, hand to the carrier. The server refuses one that is not offered. */
suspend fun AzmnApi.runSellerOrderStep(
    sellerOrderId: UUID,
    request: RunSellerOrderStepRequest,
    idempotencyKey: String,
): SellerOrder = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.runSellerOrderStepWithHttpInfo(sellerOrderId, idempotencyKey, request))
}

/**
 * The shipment: the carrier and the day it went out, and the tracking number when the carrier gave one. The waybill file
 * is left null - the document picker is not in this package, and a shipment without a waybill is a complete shipment.
 */
suspend fun AzmnApi.saveSellerShipment(
    sellerOrderId: UUID,
    carrierName: String,
    shippedAt: String,
    trackingNumber: String? = null,
    expectedDeliveryAt: String? = null,
    note: String? = null,
    idempotencyKey: String,
): SellerOrder = withContext(Dispatchers.IO) {
    unwrapCatalog(
        seller.saveSellerShipmentWithHttpInfo(
            sellerOrderId,
            idempotencyKey,
            carrierName,
            shippedAt,
            trackingNumber,
            expectedDeliveryAt,
            note,
            null,
        ),
    )
}

suspend fun AzmnApi.requestCarrierPickup(
    sellerOrderId: UUID,
    request: RequestCarrierPickupRequest,
    idempotencyKey: String,
): RequestCarrierPickup200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.requestCarrierPickupWithHttpInfo(sellerOrderId, idempotencyKey, request))
}

// MARK: the catalogue

suspend fun AzmnApi.sellerProducts(
    status: SellerApi.StatusListSellerProducts? = null,
    page: Int? = null,
): ListSellerProducts200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.listSellerProductsWithHttpInfo(status, page))
}

suspend fun AzmnApi.sellerProduct(productId: UUID): SellerProductEditor = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.getSellerProductWithHttpInfo(productId))
}

suspend fun AzmnApi.createSellerProduct(
    request: CreateSellerProductRequest,
    idempotencyKey: String,
): SellerProductEditor = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.createSellerProductWithHttpInfo(idempotencyKey, request))
}

suspend fun AzmnApi.saveSellerProductDetails(
    productId: UUID,
    request: SaveSellerProductDetailsRequest,
): SellerProductEditor = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.saveSellerProductDetailsWithHttpInfo(productId, request))
}

suspend fun AzmnApi.saveSellerProductVariants(
    productId: UUID,
    request: SaveSellerProductVariantsRequest,
): SellerProductEditor = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.saveSellerProductVariantsWithHttpInfo(productId, request))
}

suspend fun AzmnApi.saveSellerProductLogistics(
    productId: UUID,
    request: SaveSellerProductLogisticsRequest,
): SellerProductEditor = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.saveSellerProductLogisticsWithHttpInfo(productId, request))
}

suspend fun AzmnApi.setSellerVariantStock(
    variantId: UUID,
    request: SetSellerVariantStockRequest,
): SetSellerVariantStock200Response = withContext(Dispatchers.IO) {
    // The operation lives on SellerApi, not on the seller-setup client: the name is the generated one.
    unwrapCatalog(seller.setSellerVariantStockWithHttpInfo(variantId, request))
}

suspend fun AzmnApi.setSellerProductVisibility(
    productId: UUID,
    request: SetSellerProductVisibilityRequest,
    idempotencyKey: String,
): SellerProductEditor = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.setSellerProductVisibilityWithHttpInfo(productId, idempotencyKey, request))
}

suspend fun AzmnApi.submitSellerProduct(productId: UUID, idempotencyKey: String): SellerProductEditor =
    withContext(Dispatchers.IO) {
        unwrapCatalog(sellerSetup.submitSellerProductWithHttpInfo(productId, idempotencyKey))
    }

suspend fun AzmnApi.markSellerProductOutOfStock(productId: UUID, idempotencyKey: String): SellerProductEditor =
    withContext(Dispatchers.IO) {
        unwrapCatalog(sellerSetup.markSellerProductOutOfStockWithHttpInfo(productId, idempotencyKey))
    }

suspend fun AzmnApi.archiveSellerProduct(productId: UUID, idempotencyKey: String): SellerProductEditor =
    withContext(Dispatchers.IO) {
        unwrapCatalog(sellerSetup.archiveSellerProductWithHttpInfo(productId, idempotencyKey))
    }

// MARK: opening a store

suspend fun AzmnApi.myIdentity(): IdentityStatus = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.getMyIdentityWithHttpInfo())
}

/**
 * The National ID for staff review (Flutter's `submitIdentity`): the legal name, the 14-digit number and both photos.
 * Every buyer needs it approved before an order, a payment receipt or a withdrawal. The generated client sends `File`s,
 * so the photos go to temporary files that are deleted in the same call.
 */
suspend fun AzmnApi.submitIdentity(
    legalName: String,
    nationalId: String,
    front: ByteArray?,
    back: ByteArray?,
    idempotencyKey: String,
): IdentityStatus = withContext(Dispatchers.IO) {
    val frontFile = front?.let { bytes -> File.createTempFile("identity-front-", ".jpg").also { it.writeBytes(bytes) } }
    val backFile = back?.let { bytes -> File.createTempFile("identity-back-", ".jpg").also { it.writeBytes(bytes) } }
    try {
        unwrapCatalog(
            sellerSetup.submitMyIdentityWithHttpInfo(
                idempotencyKey = idempotencyKey,
                legalName = legalName,
                nationalId = nationalId,
                front = frontFile,
                back = backFile,
            ),
        )
    } finally {
        frontFile?.delete()
        backFile?.delete()
    }
}

suspend fun AzmnApi.sellerApplication(): SellerApplication = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.getSellerApplicationWithHttpInfo())
}

suspend fun AzmnApi.startSellerApplication(request: StartSellerApplicationRequest): SellerApplication =
    withContext(Dispatchers.IO) {
        unwrapCatalog(sellerSetup.startSellerApplicationWithHttpInfo(request))
    }

suspend fun AzmnApi.saveSellerApplicationIdentity(
    request: SaveSellerApplicationIdentityRequest,
): SellerApplication = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.saveSellerApplicationIdentityWithHttpInfo(request))
}

suspend fun AzmnApi.saveSellerApplicationBusiness(
    request: SaveSellerApplicationBusinessRequest,
): SellerApplication = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.saveSellerApplicationBusinessWithHttpInfo(request))
}

/** The store step's logo file is left null: the picker is not in this package, and the logo is optional. */
suspend fun AzmnApi.saveSellerApplicationStore(
    name: String,
    returnAddress: String,
    returnGovernorateId: Int,
    description: String? = null,
    supportPhone: String? = null,
    idempotencyKey: String,
): SellerApplication = withContext(Dispatchers.IO) {
    unwrapCatalog(
        sellerSetup.saveSellerApplicationStoreWithHttpInfo(
            idempotencyKey,
            name,
            returnAddress,
            returnGovernorateId,
            description,
            supportPhone,
            null,
        ),
    )
}

suspend fun AzmnApi.submitSellerApplication(
    request: SubmitSellerApplicationRequest,
    idempotencyKey: String,
): SellerApplication = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.submitSellerApplicationWithHttpInfo(idempotencyKey, request))
}

// MARK: the store itself

suspend fun AzmnApi.storeSettings(): SellerStoreSettings = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.getSellerStoreSettingsWithHttpInfo())
}

suspend fun AzmnApi.saveStoreSettings(request: SaveSellerStoreSettingsRequest): SellerStoreSettings =
    withContext(Dispatchers.IO) {
        unwrapCatalog(sellerSetup.saveSellerStoreSettingsWithHttpInfo(request))
    }

suspend fun AzmnApi.shippingRates(): GetSellerShippingRates200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.getSellerShippingRatesWithHttpInfo())
}

suspend fun AzmnApi.saveShippingRates(request: SaveSellerShippingRatesRequest): GetSellerShippingRates200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(sellerSetup.saveSellerShippingRatesWithHttpInfo(request))
    }
