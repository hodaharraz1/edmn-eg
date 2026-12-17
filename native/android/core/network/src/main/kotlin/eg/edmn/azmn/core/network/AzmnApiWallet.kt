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
import eg.edmn.azmn.core.design.AzmnReceivingInput
import eg.edmn.azmn.core.design.azmnLatinDigits
import kotlinx.coroutines.Dispatchers
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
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
 * Every write takes its idempotency key from the caller: a key minted here would make a retry a new request, and a payout
 * that already reached the ledger would be requested again.
 */
suspend fun AzmnApi.walletActivityEntry(activityId: UUID): GetWalletActivity200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.getWalletActivityWithHttpInfo(activityId))
}

suspend fun AzmnApi.walletTopups(): ListWalletTopups200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.listWalletTopupsWithHttpInfo())
}

suspend fun AzmnApi.cancelWalletTopup(topupId: UUID, idempotencyKey: String): CreateWalletTopup201ResponseTopup =
    withContext(Dispatchers.IO) {
        unwrapCatalog(wallet.cancelWalletTopupWithHttpInfo(topupId, idempotencyKey))
    }

suspend fun AzmnApi.receivingAccounts(): ListReceivingAccounts200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.listReceivingAccountsWithHttpInfo())
}

/**
 * Adds a receiving account. The body is written by hand rather than through the generated client because the endpoint takes
 * a `oneOf` of three shapes (`BANK_ACCOUNT`, `INSTAPAY`, `MOBILE_WALLET`) with no discriminator in the schema, and the
 * generated Kotlin model collapses the three into one class with every field required: sending that would give a bank
 * account an empty `walletNumber`. The shape of the request follows `submitDealOffer` in `AzmnApiDeals.kt`, which writes
 * its body the same way and for the same reason.
 *
 * `POST /api/v1/wallet/receiving-accounts` (openapi/mobile.v1.json): body `{account, replacesId?}`, `Idempotency-Key`
 * required, and the server refuses a sixth account with its own message (`receiving.ts:104`).
 */
suspend fun AzmnApi.addReceivingAccount(input: AzmnReceivingInput, idempotencyKey: String): Unit =
    withContext(Dispatchers.IO) {
        val json = buildJsonObject {
            putJsonObject("account") {
                put("type", input.type)
                put("holderName", input.holderName.trim())
                when (input.type) {
                    "BANK_ACCOUNT" -> {
                        put("bankName", input.bankName.trim())
                        val iban = azmnLatinDigits(input.iban).replace(" ", "").uppercase()
                        val number = azmnLatinDigits(input.accountNumber).replace(" ", "")
                        // The server refuses a bank account with neither, and takes either one on its own.
                        if (iban.isNotEmpty()) put("iban", iban)
                        if (number.isNotEmpty()) put("accountNumber", number)
                    }
                    "INSTAPAY" -> put(
                        "instapayAddress",
                        azmnLatinDigits(input.instapayAddress).trim().lowercase(),
                    )
                    "MOBILE_WALLET" -> {
                        put("walletProvider", input.walletProvider.trim())
                        put("walletNumber", azmnLatinDigits(input.walletNumber).replace(" ", ""))
                    }
                }
            }
        }
        val request = Request.Builder()
            .url("$baseUrl/api/v1/wallet/receiving-accounts")
            .header("Idempotency-Key", idempotencyKey)
            .post(json.toString().toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(request).execute().use { response ->
            val body = response.body?.string().orEmpty()
            if (!response.isSuccessful) throw AuthFailure(AzmnApi.codeFor(response.code), body.take(200))
        }
        Unit
    }

suspend fun AzmnApi.addReceivingAccount(
    request: AddReceivingAccountRequest,
    idempotencyKey: String,
): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(wallet.addReceivingAccountWithHttpInfo(idempotencyKey, request))
    Unit
}

suspend fun AzmnApi.archiveReceivingAccount(accountId: UUID, idempotencyKey: String): Unit =
    withContext(Dispatchers.IO) {
        unwrapCatalog<Any>(wallet.archiveReceivingAccountWithHttpInfo(accountId, idempotencyKey))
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

suspend fun AzmnApi.requestPayout(
    amountPiastres: Int,
    destination: String,
    idempotencyKey: String,
): CreateAccountPayoutRequest200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(
            // POST /wallet/payout-requests takes no Idempotency-Key header: the key travels in clientKey only, the
            // same value on every retry of the same intent.
            wallet.createAccountPayoutRequestWithHttpInfo(
                CreateAccountPayoutRequestRequest(
                    amountPiastres = amountPiastres,
                    destination = destination,
                    clientKey = idempotencyKey,
                ),
            ),
        )
    }

suspend fun AzmnApi.cancelPayout(requestId: UUID, idempotencyKey: String): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(wallet.cancelAccountPayoutRequestWithHttpInfo(requestId, idempotencyKey))
    Unit
}
