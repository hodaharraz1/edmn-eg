package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.models.AddReceivingAccountRequest
import eg.edmn.azmn.core.network.api.models.CreateAccountPayoutRequest200Response
import eg.edmn.azmn.core.network.api.models.CreateAccountPayoutRequestRequest
import eg.edmn.azmn.core.network.api.models.CreateWalletTopup201ResponseTopup
import eg.edmn.azmn.core.network.api.models.GetWalletActivity200Response
import eg.edmn.azmn.core.network.api.models.ListAccountPayoutRequests200Response
import eg.edmn.azmn.core.network.api.models.ListReceivingAccounts200Response
import eg.edmn.azmn.core.network.api.models.ListWalletTopups200Response
import eg.edmn.azmn.core.network.api.models.PreviewAccountPayoutRequest200Response
import eg.edmn.azmn.core.network.api.models.PreviewAccountPayoutRequestRequest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

/**
 * The wallet actions that are not reads of the summary: one activity entry, the deposits list, the payout requests and
 * the receiving accounts.
 *
 * Money never moves from here: a payout is a REQUEST that EDMN approves (two people), reserves and transfers in the admin
 * console, and a deposit is credited only after staff verify the receipt. The app sends the amount the buyer typed and
 * shows what the server answered.
 *
 * Every write carries a fresh idempotency key, so a retry after a lost response is the same logical request.
 */
private fun walletIntent(): String = UUID.randomUUID().toString()

suspend fun AzmnApi.walletActivityEntry(activityId: UUID): GetWalletActivity200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.getWalletActivityWithHttpInfo(activityId))
}

suspend fun AzmnApi.walletTopups(): ListWalletTopups200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.listWalletTopupsWithHttpInfo())
}

suspend fun AzmnApi.cancelWalletTopup(topupId: UUID): CreateWalletTopup201ResponseTopup = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.cancelWalletTopupWithHttpInfo(topupId, walletIntent()))
}

suspend fun AzmnApi.receivingAccounts(): ListReceivingAccounts200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.listReceivingAccountsWithHttpInfo())
}

suspend fun AzmnApi.addReceivingAccount(request: AddReceivingAccountRequest): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(wallet.addReceivingAccountWithHttpInfo(walletIntent(), request))
    Unit
}

suspend fun AzmnApi.archiveReceivingAccount(accountId: UUID): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(wallet.archiveReceivingAccountWithHttpInfo(accountId, walletIntent()))
    Unit
}

suspend fun AzmnApi.payoutRequests(): ListAccountPayoutRequests200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.listAccountPayoutRequestsWithHttpInfo())
}

/** What the request would cost and whether it fits, before anything is created. */
suspend fun AzmnApi.previewPayout(amountPiastres: Int, destination: String): PreviewAccountPayoutRequest200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(
            wallet.previewAccountPayoutRequestWithHttpInfo(
                PreviewAccountPayoutRequestRequest(amountPiastres = amountPiastres, destination = destination),
            ),
        )
    }

suspend fun AzmnApi.requestPayout(amountPiastres: Int, destination: String): CreateAccountPayoutRequest200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(
            wallet.createAccountPayoutRequestWithHttpInfo(
                CreateAccountPayoutRequestRequest(
                    amountPiastres = amountPiastres,
                    destination = destination,
                    clientKey = walletIntent(),
                ),
            ),
        )
    }

suspend fun AzmnApi.cancelPayout(requestId: UUID): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(wallet.cancelAccountPayoutRequestWithHttpInfo(requestId, walletIntent()))
    Unit
}
